"""EXAMPLE ONLY. I have not seen the real backend, so adapt names to your code.

Shows the two endpoints that change. Everything else (login, patients, create assessment, upload image with the
surface validator, verdict, history, PDF image route) stays as it is.
"""
import os

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Response

from .analysis_job import run_analysis
from .inference_client import InferenceClient

router = APIRouter()
client = InferenceClient(os.environ["INFERENCE_URLS"], os.environ["INFERENCE_API_KEY"])  # built once at start-up


@router.post("/assessments/{assessment_id}/analyze", status_code=202)
def analyze(assessment_id: str, background: BackgroundTasks, user=Depends(...), store=Depends(...)):
    # ... your existing checks: the assessment belongs to this clinician, consent given ...
    if not store.has_images(assessment_id):                       # HTTP 400 when no surface image was uploaded
        raise HTTPException(400, "Upload at least one surface image first.")
    store.set_status(assessment_id, "analyzing")
    background.add_task(run_analysis, assessment_id, store, client, notify=send_push_when_done)  # <- replaces the old inference call
    return {"assessment_id": assessment_id, "status": "analyzing"}


@router.get("/heatmaps/{heatmap_id}")
def heatmap(heatmap_id: str, user=Depends(...), store=Depends(...)):
    # heatmap_id is now a STRING such as nail_disease_<image_id> (it was a UUID): check your column type.
    png = store.load_heatmap(heatmap_id, user)                    # 404 if it is not this clinician's
    return Response(png, media_type="image/png")


def send_push_when_done(assessment_id: str, ok: bool):
    ...  # your existing push code (FR-1.18)
