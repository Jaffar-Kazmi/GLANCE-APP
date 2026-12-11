"""Patients, consent, capture validation, photo upload/delete, analysis, history, verdict, PDF
(FR-1.21 to FR-1.29, FR-1.39 to FR-1.51, FR-1.57)."""
import pytest

from app.core.security import encrypt_field
from tests.conftest import JPEG

PNG = b"\x89PNG\r\n\x1a\n" + b"fake-png" * 10


@pytest.fixture()
def patient(client, user):
    r = client.post("/v1/patients", headers=user["headers"], json={"full_name": "Ali Khan", "age": 40, "sex": "Male"})
    assert r.status_code == 201, r.text
    return r.json()


@pytest.fixture()
def assessment(client, user, patient):
    r = client.post("/v1/assessments", headers=user["headers"], json={"patient_id": patient["patient_id"], "consent_given": True})
    assert r.status_code == 201, r.text
    return r.json()


def _upload(client, h, aid, surface, data=JPEG, **form):
    fields = {"surface_type": surface, **{k: str(v).lower() if isinstance(v, bool) else str(v) for k, v in form.items()}}
    return client.post(f"/v1/assessments/{aid}/images", headers=h, data=fields, files={"file": ("p.jpg", data, "image/jpeg")})


def test_patient_code_format(patient):
    code = patient["patient_code"]
    assert len(code) == 6 and not set(code) & set("01OIL")


def test_consent_required(client, user, patient):
    r = client.post("/v1/assessments", headers=user["headers"], json={"patient_id": patient["patient_id"], "consent_given": False})
    assert r.status_code == 400


def test_session_code_format(assessment):
    import re
    assert re.fullmatch(r"PAT-\d{8}-\d{3}", assessment["session_code"])
    assert assessment["status"] == "draft"


# ---------------------------------------------------------------- validate-surface (Option A)
@pytest.mark.parametrize("surface", ["oral_cavity", "fingernails", "conjunctiva", "tongue", "palm"])
def test_validate_surface_accepts_matching_photo(client, user, surface):
    r = client.post("/v1/assessments/validate-surface", headers=user["headers"],
                    data={"surface_type": surface}, files={"file": ("p.jpg", JPEG, "image/jpeg")})
    assert r.status_code == 200 and r.json()["is_valid"] is True


def test_validate_surface_wrong_body_part(client, user, validator):
    validator.detected["palm"] = "fingernails"
    r = client.post("/v1/assessments/validate-surface", headers=user["headers"],
                    data={"surface_type": "palm"}, files={"file": ("p.jpg", JPEG, "image/jpeg")})
    body = r.json()
    assert r.status_code == 200 and body["is_valid"] is False and body["reason"]
    assert body["expected_surface"] == "palm" and body["detected_surface"] == "fingernails"


def test_validate_surface_rejects_unknown_surface_and_empty_or_bad_file(client, user):
    h = user["headers"]
    assert client.post("/v1/assessments/validate-surface", headers=h, data={"surface_type": "eye"},
                       files={"file": ("p.jpg", JPEG, "image/jpeg")}).status_code == 422
    assert client.post("/v1/assessments/validate-surface", headers=h, data={"surface_type": "palm"},
                       files={"file": ("p.jpg", b"", "image/jpeg")}).status_code == 400
    assert client.post("/v1/assessments/validate-surface", headers=h, data={"surface_type": "palm"},
                       files={"file": ("p.txt", b"not-an-image", "text/plain")}).status_code == 400


def test_validate_surface_needs_auth(client):
    r = client.post("/v1/assessments/validate-surface", data={"surface_type": "palm"},
                    files={"file": ("p.jpg", JPEG, "image/jpeg")})
    assert r.status_code in (401, 403)


# ---------------------------------------------------------------- upload (Option B)
def test_upload_runs_validation_and_stores_encrypted(client, user, assessment, validator, storage):
    r = _upload(client, user["headers"], assessment["assessment_id"], "fingernails", lighting_score=0.8, blur_score=120.5)
    assert r.status_code == 200, r.text
    assert validator.calls == 1 and r.json()["validator_confidence"] == pytest.approx(0.95)
    stored = list(storage.base_path.rglob("*.enc"))
    assert len(stored) == 1 and JPEG not in stored[0].read_bytes()  # encrypted at rest
    assert "Ali" not in str(stored[0])  # no patient name in the path


@pytest.mark.parametrize("detected,conf", [("fingernails", 0.95), ("other", 0.99), ("palm", 0.60)])
def test_upload_422_on_wrong_surface_other_or_low_confidence(client, user, assessment, validator, detected, conf):
    validator.detected["palm"] = detected
    validator.confidence = conf
    r = _upload(client, user["headers"], assessment["assessment_id"], "palm")
    assert r.status_code == 422
    d = r.json()["detail"]
    assert d["message"] and d["expected_surface"] == "palm" and d["detected_surface"] == detected
    assert d["confidence"] == pytest.approx(conf) and d["threshold"] == pytest.approx(0.75)
    detail = client.get(f"/v1/assessments/{assessment['assessment_id']}", headers=user["headers"]).json()
    assert detail["uploaded_surfaces"] == []


def test_skip_validation_true_skips_model(client, user, assessment, validator):
    validator.detected["palm"] = "other"
    r = _upload(client, user["headers"], assessment["assessment_id"], "palm", skip_validation=True)
    assert r.status_code == 200 and validator.calls == 0 and r.json()["validator_confidence"] is None


def test_retake_replaces_same_surface(client, user, assessment, storage):
    aid = assessment["assessment_id"]
    _upload(client, user["headers"], aid, "conjunctiva")
    _upload(client, user["headers"], aid, "conjunctiva", data=PNG)
    detail = client.get(f"/v1/assessments/{aid}", headers=user["headers"]).json()
    assert [s["surface_type"] for s in detail["uploaded_surfaces"]] == ["conjunctiva"]
    assert len(list(storage.base_path.rglob("*.enc"))) == 1


def test_get_original_image_returns_decrypted_bytes_for_owner_only(client, mailer, user, assessment):
    from tests.conftest import auth_headers, login, signup_and_verify
    aid = assessment["assessment_id"]
    _upload(client, user["headers"], aid, "oral_cavity", data=PNG)
    detail = client.get(f"/v1/assessments/{aid}", headers=user["headers"]).json()
    url = detail["uploaded_surfaces"][0]["image_url"]
    r = client.get(url, headers=user["headers"])
    assert r.status_code == 200 and r.content == PNG and r.headers["content-type"] == "image/png"

    signup_and_verify(client, mailer, email="other@example.com")
    other = auth_headers(login(client, "other@example.com"))
    assert client.get(url, headers=other).status_code == 404
    assert client.get(f"/v1/assessments/{aid}", headers=other).status_code == 404


def test_delete_photo_before_submission(client, user, assessment, storage):
    aid, h = assessment["assessment_id"], user["headers"]
    _upload(client, h, aid, "fingernails")
    assert client.delete(f"/v1/assessments/{aid}/images/palm", headers=h).status_code == 404
    r = client.delete(f"/v1/assessments/{aid}/images/fingernails", headers=h)
    assert r.status_code == 200 and r.json()["remaining_images"] == 0
    assert list(storage.base_path.rglob("*.enc")) == []
    assert client.get(f"/v1/assessments/{aid}", headers=h).json()["status"] == "draft"


def test_cannot_delete_photo_after_submission(client, user, assessment):
    aid, h = assessment["assessment_id"], user["headers"]
    _upload(client, h, aid, "fingernails")
    assert client.post(f"/v1/assessments/{aid}/analyze", headers=h).status_code == 202
    assert client.delete(f"/v1/assessments/{aid}/images/fingernails", headers=h).status_code == 409


# ---------------------------------------------------------------- analysis, history, verdict
def test_analyze_needs_at_least_one_photo(client, user, assessment):
    aid, h = assessment["assessment_id"], user["headers"]
    assert client.post(f"/v1/assessments/{aid}/analyze", headers=h).status_code == 400
    _upload(client, h, aid, "fingernails")
    r = client.post(f"/v1/assessments/{aid}/analyze", headers=h)
    assert r.status_code == 202 and r.json()["status"] == "analyzing"
    assert client.dispatched == [aid]


def _complete(db_session_factory, aid, risk="High"):
    """Stores an AI result as the worker would."""
    import uuid
    from app.db.models import AIScreeningResult, Assessment, AssessmentStatusEnum, ConditionPrediction
    db = db_session_factory()
    a = db.query(Assessment).filter(Assessment.assessment_id == uuid.UUID(aid)).first()
    res = AIScreeningResult(assessment_id=a.assessment_id, model_version="vit-1.0", risk_level=encrypt_field(risk),
                            uncertainty=encrypt_field("0.12"), needs_referral=encrypt_field("true"))
    db.add(res)
    db.flush()
    db.add(ConditionPrediction(result_id=res.result_id, condition_code="anemia",
                               risk_score=encrypt_field("0.81"), confidence=encrypt_field("0.9")))
    a.status = AssessmentStatusEnum.completed
    db.commit()
    db.close()


def test_verdict_rules(client, user, assessment, db_session_factory):
    aid, h = assessment["assessment_id"], user["headers"]
    assert client.post(f"/v1/assessments/{aid}/verdict", headers=h, json={"verdict_status": "Confirm"}).status_code == 400
    _upload(client, h, aid, "fingernails")
    _complete(db_session_factory, aid)
    assert client.post(f"/v1/assessments/{aid}/verdict", headers=h, json={"verdict_status": "Reject", "comment": "too short"}).status_code == 400
    r = client.post(f"/v1/assessments/{aid}/verdict", headers=h, json={"verdict_status": "Reject", "comment": "Pallor not visible."})
    assert r.status_code == 200
    assert client.post(f"/v1/assessments/{aid}/verdict", headers=h, json={"verdict_status": "Confirm"}).status_code == 200
    detail = client.get(f"/v1/assessments/{aid}", headers=h).json()
    assert detail["verdict"]["verdict_status"] == "Confirm"
    assert detail["ai_result"]["risk_level"] == "High" and detail["ai_result"]["predictions"][0]["condition_code"] == "anemia"


def test_history_newest_first_and_search(client, user, patient):
    h = user["headers"]
    ids = [client.post("/v1/assessments", headers=h, json={"patient_id": patient["patient_id"], "consent_given": True}).json()
           for _ in range(3)]
    rows = client.get("/v1/assessments", headers=h).json()
    assert [r["created_at"] for r in rows] == sorted((r["created_at"] for r in rows), reverse=True)
    assert len(client.get("/v1/assessments", headers=h, params={"search": patient["patient_code"].lower()}).json()) == 3
    assert len(client.get("/v1/assessments", headers=h, params={"search": ids[1]["session_code"]}).json()) == 1
    assert client.get("/v1/assessments", headers=h, params={"search": "zzz-nothing"}).json() == []


def test_delete_draft_is_permanent_and_completed_is_hidden(client, user, patient, db_session_factory):
    h = user["headers"]
    draft = client.post("/v1/assessments", headers=h, json={"patient_id": patient["patient_id"], "consent_given": True}).json()
    done = client.post("/v1/assessments", headers=h, json={"patient_id": patient["patient_id"], "consent_given": True}).json()
    _upload(client, h, done["assessment_id"], "fingernails")
    _complete(db_session_factory, done["assessment_id"])

    assert "permanently" in client.delete(f"/v1/assessments/{draft['assessment_id']}", headers=h).json()["message"]
    assert "removed" in client.delete(f"/v1/assessments/{done['assessment_id']}", headers=h).json()["message"]
    assert client.get("/v1/assessments", headers=h).json() == []
    from app.db.models import Assessment
    db = db_session_factory()
    assert db.query(Assessment).count() == 1  # completed row is kept (hidden), draft is gone
    db.close()


def test_pdf_report(client, user, assessment, db_session_factory):
    aid, h = assessment["assessment_id"], user["headers"]
    assert client.get(f"/v1/assessments/{aid}/report.pdf", headers=h).status_code == 400
    _upload(client, h, aid, "fingernails")
    _complete(db_session_factory, aid)
    client.post(f"/v1/assessments/{aid}/verdict", headers=h, json={"verdict_status": "Reject", "comment": "Clinically – not anaemic; résumé"})
    r = client.get(f"/v1/assessments/{aid}/report.pdf", headers=h)
    assert r.status_code == 200 and r.content.startswith(b"%PDF")
    assert assessment["session_code"] in r.headers["content-disposition"]
