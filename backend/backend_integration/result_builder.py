"""Builds the ai_result the app reads, from the result blocks (one per surface).

Pure Python. See API_CONTRACT.md for the exact JSON.
"""
import os
import uuid

MODEL_VERSION = os.environ.get("GLANCE_MODEL_VERSION", "glance-5-models-2026-12")
LEVELS = ("Low", "Moderate", "High")


def _worst(levels):
    return max(levels, key=LEVELS.index) if levels else None


def overall_uncertainty(blocks):
    """The largest uncertainty of any part (disease or anemia) of any surface."""
    values = []
    for b in blocks:
        values.append(b["disease"]["uncertainty"])
        if b.get("anemia"):
            values.append(b["anemia"]["uncertainty"])
    return round(max(values), 4) if values else 0.0


def _healthy(label):
    l = (label or "").strip().lower()
    return l == "" or l.startswith("healthy") or l in ("normal", "non_anemic", "non-anemic", "not anemic")


def combined_labels(block):
    """result_labels of one photo, from its two models (disease model + anemia model).

    One says healthy, the other finds something  -> only that finding
    Both find something different                -> both
    Both find the same thing                     -> it once
    Both say healthy                             -> ["Healthy"]
    """
    found = []
    anemia = block.get("anemia")
    if anemia and str(anemia.get("call", "")).strip().lower() == "anemic":
        found.append("Anemia")
    disease = (block.get("disease") or {}).get("label")
    if not _healthy(disease):
        found.append(disease)
    out = []
    for lab in found:
        if lab.lower() not in [o.lower() for o in out]:
            out.append(lab)
    return out or ["Healthy"]


def build_ai_result(blocks, result_id=None, model_version=MODEL_VERSION):
    """ai_result of GET /assessments/{id}.

    risk_level      worst risk of all surfaces
    needs_referral  true when risk_level is High (change this rule here if the clinicians want another one)
    uncertainty     see overall_uncertainty
    surfaces        the blocks, untouched
    """
    if not blocks:
        raise ValueError("no result blocks")
    blocks = [dict(b, result_labels=combined_labels(b)) for b in blocks]
    risk = _worst([b["risk_level"] for b in blocks])
    return {
        "result_id": result_id or str(uuid.uuid4()),
        "model_version": model_version,
        "risk_level": risk,
        "uncertainty": overall_uncertainty(blocks),
        "needs_referral": risk == "High",
        "surfaces": list(blocks),
        "predictions": [],  # the old per-condition scores do not exist any more
    }


def summary_fields(ai_result):
    """Extra fields for a row of GET /assessments (the History list).

    top_condition   the finding behind the risk level: the disease label, "Anemia", or "Healthy"
    result_labels   all result labels of all surfaces, no duplicates ("Healthy" only when nothing else was found)
    """
    blocks = ai_result["surfaces"]
    main = max(blocks, key=lambda b: LEVELS.index(b["risk_level"]))  # first one wins a tie
    if main["risk_source"] in ("disease", "both"):
        top = main["disease"]["label"]
    elif main["risk_source"] == "anemia":
        top = "Anemia"
    else:
        top = "Healthy"
    labels = []
    for b in blocks:
        for lab in b["result_labels"]:
            if lab not in labels:
                labels.append(lab)
    if len(labels) > 1 and "Healthy" in labels:
        labels.remove("Healthy")
    return {"risk_level": ai_result["risk_level"], "top_condition": top, "result_labels": labels}
