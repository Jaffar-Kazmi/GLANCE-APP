import base64
import json

import httpx
import pytest

from backend_integration.analysis_job import StoredImage, run_analysis
from backend_integration.inference_client import BadPhotoError, InferenceClient, InferenceError
from backend_integration.result_builder import build_ai_result, summary_fields


def block(surface, risk, source, labels, disease="Healthy", d_unc=0.1, anemia=None, a_unc=0.2, photo="p"):
    b = {
        "surface": surface, "risk_level": risk, "risk_source": source, "result_labels": labels,
        "disease": {"label": disease, "probabilities": {disease: 0.9}, "confidence": 0.9, "uncertainty": d_unc,
                    "heatmap": f"{surface}_disease_{photo}"},
        "quality": {"ok": True, "message": None}, "disclaimer": "AI-assisted pre-screening only, not a diagnosis",
        "photo_id": photo,
    }
    if anemia:
        b["anemia"] = {"call": anemia, "p_anemic": 0.6, "uncertainty": a_unc, "heatmap": f"{surface}_anemia_{photo}",
                       "heatmap_available": True}
    return b


NAIL_ANEMIC = block("nail", "Moderate", "anemia", ["Anemia"], "Healthy_Nail", 0.01, "Anemic", 0.44, "n1")
EYE_UVEITIS = block("eye", "High", "disease", ["Uveitis"], "Uveitis", 0.2, "Normal", 0.1, "e1")
ORAL_HEALTHY = block("oral", "Low", "none", ["Healthy"], "Healthy", 0.05, None, photo="o1")


# ---------------------------------------------------------------- result builder
def test_overall_is_the_worst_surface():
    r = build_ai_result([NAIL_ANEMIC, EYE_UVEITIS, ORAL_HEALTHY])
    assert r["risk_level"] == "High" and r["needs_referral"] is True
    assert r["uncertainty"] == 0.44          # the largest of all disease and anemia uncertainties
    assert [b["surface"] for b in r["surfaces"]] == ["nail", "eye", "oral"]
    assert r["predictions"] == [] and r["result_id"] and r["model_version"]


def test_moderate_is_not_a_referral():
    r = build_ai_result([NAIL_ANEMIC])
    assert r["risk_level"] == "Moderate" and r["needs_referral"] is False


def test_no_blocks_is_an_error():
    with pytest.raises(ValueError):
        build_ai_result([])


def test_summary_fields():
    assert summary_fields(build_ai_result([NAIL_ANEMIC])) == {"risk_level": "Moderate", "top_condition": "Anemia", "result_labels": ["Anemia"]}
    assert summary_fields(build_ai_result([EYE_UVEITIS]))["top_condition"] == "Uveitis"
    assert summary_fields(build_ai_result([ORAL_HEALTHY])) == {"risk_level": "Low", "top_condition": "Healthy", "result_labels": ["Healthy"]}
    both = block("nail", "High", "disease", ["Anemia", "ALM"], "ALM", anemia="Anemic", photo="n2")
    s = summary_fields(build_ai_result([ORAL_HEALTHY, both]))
    assert s["top_condition"] == "ALM"                  # the finding behind the risk, not just "Anemia"
    assert s["result_labels"] == ["Anemia", "ALM"]      # "Healthy" of the other surface is dropped


# ---------------------------------------------------------------- job
class FakeStore:
    def __init__(self, images):
        self.images, self.heatmaps, self.result, self.summary, self.status = images, {}, None, None, []

    def load_images(self, aid):
        return self.images

    def save_heatmap(self, hid, png, aid, image_id):
        self.heatmaps[hid] = (png, image_id)

    def save_result(self, aid, ai, summary):
        self.result, self.summary = ai, summary

    def set_status(self, aid, status):
        self.status.append(status)


class FakeClient:
    def __init__(self, blocks_by_surface, fail_on=None):
        self.blocks, self.fail_on, self.calls = blocks_by_surface, fail_on, []

    def infer(self, surface_type, data, photo_id):
        self.calls.append((surface_type, photo_id))
        if surface_type == self.fail_on:
            raise InferenceError("boom")
        b = self.blocks[surface_type]
        hm = {b["disease"]["heatmap"]: b"PNG1"}
        if b.get("anemia"):
            hm[b["anemia"]["heatmap"]] = b"PNG2"
        return {"block": b, "heatmaps": hm, "log": {"nail_margin_g_dl": -0.9} if surface_type == "fingernails" else {}}


def test_job_success_saves_everything_and_completes():
    store = FakeStore([StoredImage("n1", "fingernails", b"x"), StoredImage("e1", "conjunctiva", b"y"), StoredImage("t1", "tongue", b"z")])
    client = FakeClient({"fingernails": NAIL_ANEMIC, "conjunctiva": EYE_UVEITIS})
    done = []
    assert run_analysis("a1", store, client, notify=lambda a, ok: done.append((a, ok))) is True
    assert store.status == ["completed"] and done == [("a1", True)]
    assert [c[0] for c in client.calls] == ["fingernails", "conjunctiva"]       # tongue has no model: skipped
    assert set(store.heatmaps) == {"nail_disease_n1", "nail_anemia_n1", "eye_disease_e1", "eye_anemia_e1"}
    assert store.heatmaps["nail_anemia_n1"][1] == "n1"
    assert store.result["risk_level"] == "High" and store.summary["top_condition"] == "Uveitis"


def test_the_hb_margin_never_reaches_the_saved_result():
    store = FakeStore([StoredImage("n1", "fingernails", b"x")])
    run_analysis("a1", store, FakeClient({"fingernails": NAIL_ANEMIC}))
    assert "margin" not in json.dumps(store.result)


def test_job_failure_sets_failed_and_notifies_and_does_not_raise():
    store = FakeStore([StoredImage("n1", "fingernails", b"x")])
    done = []
    assert run_analysis("a1", store, FakeClient({}, fail_on="fingernails"), notify=lambda a, ok: done.append(ok)) is False
    assert store.status == ["failed"] and store.result is None and done == [False]


def test_job_with_only_unsupported_surfaces_fails():
    store = FakeStore([StoredImage("p1", "palm", b"x")])
    assert run_analysis("a1", store, FakeClient({})) is False
    assert store.status == ["failed"]


# ---------------------------------------------------------------- client
def service(routes):
    def handler(request: httpx.Request):
        return routes[str(request.url.host)](request)
    return httpx.MockTransport(handler)


def ok_response(request):
    assert request.headers["x-inference-key"] == "k"
    body = request.content.decode("latin-1")
    assert 'name="surface"' in body and 'name="photo_id"' in body
    assert any(f'name="surface"\r\n\r\n{s}\r\n' in body for s in ("oral", "nail", "eye"))   # the model name, not the app name
    assert "patient" not in body.lower()           # no patient data is ever sent
    return httpx.Response(200, json={"block": NAIL_ANEMIC, "heatmaps": {"nail_disease_n1": base64.b64encode(b"PNG").decode()},
                                     "log": {"nail_margin_g_dl": -1.0}})


def test_client_success_decodes_heatmaps():
    c = InferenceClient(["http://modal.test"], "k", transport=service({"modal.test": ok_response}))
    out = c.infer("fingernails", b"photo", "n1")
    assert out["block"]["surface"] == "nail" and out["heatmaps"] == {"nail_disease_n1": b"PNG"}


def test_client_falls_back_to_the_laptop_when_modal_is_down():
    def down(request):
        raise httpx.ConnectError("no route")
    c = InferenceClient("http://modal.test, http://laptop.test:9000", "k",
                        transport=service({"modal.test": down, "laptop.test": ok_response}))
    assert c.infer("fingernails", b"photo", "n1")["block"]["surface"] == "nail"


def test_client_falls_back_on_5xx_but_not_on_4xx():
    five = lambda r: httpx.Response(503)
    four = lambda r: httpx.Response(422, json={"detail": "could not read the photo"})
    c = InferenceClient(["http://modal.test", "http://laptop.test"], "k", transport=service({"modal.test": five, "laptop.test": ok_response}))
    assert c.infer("conjunctiva", b"p", "e1")["block"]
    calls = []
    def spy(r):
        calls.append(1)
        return ok_response(r)
    c2 = InferenceClient(["http://modal.test", "http://laptop.test"], "k", transport=service({"modal.test": four, "laptop.test": spy}))
    with pytest.raises(BadPhotoError):
        c2.infer("conjunctiva", b"p", "e1")
    assert calls == []                              # a bad photo is not retried on the second service


def test_client_all_down_and_unknown_surface():
    down = lambda r: httpx.Response(502)
    c = InferenceClient(["http://a.test", "http://b.test"], "k", transport=service({"a.test": down, "b.test": down}))
    with pytest.raises(InferenceError):
        c.infer("fingernails", b"p", "n1")
    with pytest.raises(InferenceError):
        c.infer("palm", b"p", "x")
    with pytest.raises(RuntimeError):
        InferenceClient("", "k")


# ---------------------------------------------------------------- two models combined
def test_combined_labels():
    from backend_integration.result_builder import combined_labels
    assert combined_labels(block("nail", "Moderate", "anemia", [], "Healthy_Nail", anemia="Anemic")) == ["Anemia"]
    assert combined_labels(block("nail", "Moderate", "disease", [], "Pitting", anemia="Normal")) == ["Pitting"]
    assert combined_labels(block("nail", "High", "both", [], "ALM", anemia="Anemic")) == ["Anemia", "ALM"]
    assert combined_labels(block("nail", "Low", "none", [], "Healthy_Nail", anemia="Normal")) == ["Healthy"]
    assert combined_labels(block("oral", "Low", "none", [], "Healthy")) == ["Healthy"]
    # build_ai_result rewrites the labels even when the service sent something else
    r = build_ai_result([block("nail", "Moderate", "anemia", ["Healthy", "Anemia"], "Healthy_Nail", anemia="Anemic")])
    assert r["surfaces"][0]["result_labels"] == ["Anemia"]
