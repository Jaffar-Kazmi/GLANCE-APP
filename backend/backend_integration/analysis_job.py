"""The background job behind  POST /assessments/{id}/analyze.

It replaces the old inference step. Everything that touches YOUR database or encryption goes through the
AnalysisStore below, so the team only has to write those few methods against the existing code.

Flow (the app already polls GET /assessments/{id} until the status is completed or failed):
    1. load and decrypt the photos of the assessment
    2. for each photo, call the inference service  (photo + surface type only, no patient data)
    3. save each heatmap PNG, build the ai_result, save it, set the status to completed
    4. any error: status failed (the app then shows "Analysis failed" with a Try again button)
"""
import logging
from dataclasses import dataclass
from typing import Callable, Optional, Protocol

from .inference_client import MODEL_SURFACE, InferenceClient
from .result_builder import build_ai_result, summary_fields

log = logging.getLogger("glance.analysis")


@dataclass
class StoredImage:
    image_id: str      # the id the app later uses in GET /images/{image_id}
    surface_type: str  # oral_cavity | fingernails | conjunctiva (tongue, palm are skipped)
    data: bytes        # the DECRYPTED photo


class AnalysisStore(Protocol):
    def load_images(self, assessment_id: str) -> list:
        """Decrypted photos of the assessment, as StoredImage objects."""

    def save_heatmap(self, heatmap_id: str, png: bytes, assessment_id: str, image_id: str) -> None:
        """Keep the PNG under this string id (it holds the patient's photo: encrypt it like the photos).
        GET /heatmaps/{heatmap_id} must return it. The ids are strings such as nail_disease_<image_id>."""

    def save_result(self, assessment_id: str, ai_result: dict, summary: dict) -> None:
        """Store ai_result (JSON) and the History list fields (risk_level, top_condition, result_labels)."""

    def set_status(self, assessment_id: str, status: str) -> None:
        """analyzing | completed | failed"""


def run_analysis(assessment_id: str, store: AnalysisStore, client: InferenceClient,
                 notify: Optional[Callable[[str, bool], None]] = None) -> bool:
    """Returns True when the result was saved. Never raises (it runs in the background)."""
    try:
        images = [i for i in store.load_images(assessment_id) if i.surface_type in MODEL_SURFACE]
        if not images:
            raise RuntimeError("no photo with a supported surface")

        blocks = []
        for img in images:
            out = client.infer(img.surface_type, img.data, img.image_id)
            # The Hb margin (nail) is for this log ONLY. Never put it in the result.
            if out["log"].get("nail_margin_g_dl") is not None:
                log.info("assessment=%s image=%s nail margin_g_dl=%.3f", assessment_id, img.image_id, out["log"]["nail_margin_g_dl"])
            for heatmap_id, png in out["heatmaps"].items():
                store.save_heatmap(heatmap_id, png, assessment_id, img.image_id)
            blocks.append(out["block"])

        ai_result = build_ai_result(blocks)
        store.save_result(assessment_id, ai_result, summary_fields(ai_result))
        store.set_status(assessment_id, "completed")
        ok = True
    except Exception:
        log.exception("analysis failed for assessment=%s", assessment_id)
        try:
            store.set_status(assessment_id, "failed")
        except Exception:
            log.exception("could not set status failed for assessment=%s", assessment_id)
        ok = False

    if notify:
        try:
            notify(assessment_id, ok)  # push notification (FR-1.18)
        except Exception:
            log.exception("notification failed for assessment=%s", assessment_id)
    return ok
