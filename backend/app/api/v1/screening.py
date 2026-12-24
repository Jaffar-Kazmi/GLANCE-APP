import json
import uuid
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional
from uuid import UUID
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query, Response, status
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.deps import get_current_clinician
from app.core.security import encrypt_field, decrypt_field
from app.db.session import get_db, SessionLocal
from app.db.models import (
    Clinician,
    Assessment,
    AIScreeningResult,
    ConditionPrediction,
    ImageHeatmap,
    ClinicianVerdict,
    SurfaceImage,
    AssessmentStatusEnum,
    VerdictStatusEnum,
    AuditLog,
)
from app.storage.image_storage import get_image_storage, ImageStorage
from app.workers.tasks import run_ai_screening_task
from app.services.pdf_report import generate_assessment_pdf

router = APIRouter(prefix="/v1", tags=["AI Screening, History & Verdicts"])

def _utcnow() -> datetime:
    return datetime.now(timezone.utc)

# --- Schemas ---
class ConditionPredictionOut(BaseModel):
    condition_code: str
    risk_score: float
    confidence: float

class SurfaceHeatmapOut(BaseModel):
    heatmap_id: str
    image_id: UUID
    surface_type: str
    surface_contribution: Optional[float]
    heatmap_url: str

class AIResultOut(BaseModel):
    result_id: UUID
    model_version: str
    risk_level: str
    uncertainty: float
    needs_referral: bool
    surfaces: List[Dict[str, Any]] = []
    predictions: List[ConditionPredictionOut] = []
    heatmaps: List[SurfaceHeatmapOut] = []

class VerdictRequest(BaseModel):
    verdict_status: VerdictStatusEnum
    comment: Optional[str] = Field(None, max_length=1000)

class VerdictOut(BaseModel):
    verdict_id: UUID
    verdict_status: VerdictStatusEnum
    comment: Optional[str]
    decided_at: datetime

class UploadedSurfaceOut(BaseModel):
    image_id: UUID
    surface_type: str
    image_url: str

class AssessmentDetailOut(BaseModel):
    assessment_id: UUID
    session_code: str
    status: AssessmentStatusEnum
    patient_id: UUID
    patient_code: str
    patient_name: str
    patient_age: int
    patient_sex: str
    created_at: datetime
    ai_result: Optional[AIResultOut] = None
    verdict: Optional[VerdictOut] = None
    # Photos stored for this session (lets the app resume a draft and build the PDF).
    uploaded_surfaces: List[UploadedSurfaceOut] = []

class AssessmentHistoryItemOut(BaseModel):
    assessment_id: UUID
    session_code: str
    status: AssessmentStatusEnum
    patient_code: str
    patient_name: str
    risk_level: Optional[str] = None
    top_condition: Optional[str] = None
    result_labels: List[str] = []
    verdict_status: Optional[VerdictStatusEnum] = None
    created_at: datetime

# --- Endpoints ---
@router.post("/assessments/{assessment_id}/analyze", status_code=status.HTTP_202_ACCEPTED)
def trigger_ai_analysis(
    assessment_id: UUID,
    background_tasks: BackgroundTasks,
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    assessment = (
        db.query(Assessment)
        .filter(
            Assessment.assessment_id == assessment_id,
            Assessment.clinician_id == current_clinician.clinician_id,
            Assessment.hidden_at.is_(None),
        )
        .first()
    )
    if not assessment:
        raise HTTPException(status_code=404, detail="Assessment not found.")

    if len(assessment.surface_images) == 0:
        raise HTTPException(status_code=400, detail="Capture at least one surface image before running AI analysis.")

    assessment.status = AssessmentStatusEnum.analyzing
    db.add(AuditLog(
        clinician_id=current_clinician.clinician_id,
        action="AI_ANALYSIS_STARTED",
        entity_type="assessments",
        entity_id=str(assessment.assessment_id),
    ))
    db.commit()

    if settings.TASK_RUNNER.lower() == "inline":
        # No Redis/Celery: run the same job in this process after the response is sent.
        background_tasks.add_task(run_ai_screening_task.apply, args=[str(assessment.assessment_id)])
        job_id = f"inline-{assessment.assessment_id}"
    else:
        job_id = run_ai_screening_task.delay(str(assessment.assessment_id)).id
    return {
        "assessment_id": str(assessment.assessment_id),
        "job_id": job_id,
        "status": "analyzing",
        "message": "AI screening job dispatched to queue. Poll GET /v1/assessments/{id} for results.",
    }

@router.get("/assessments/{assessment_id}", response_model=AssessmentDetailOut)
def get_assessment_detail(
    assessment_id: UUID,
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    a = (
        db.query(Assessment)
        .filter(
            Assessment.assessment_id == assessment_id,
            Assessment.clinician_id == current_clinician.clinician_id,
            Assessment.hidden_at.is_(None),
        )
        .first()
    )
    if not a:
        raise HTTPException(status_code=404, detail="Assessment not found.")

    ai_out = None
    if a.ai_result:
        surfaces_list = (
            json.loads(decrypt_field(a.ai_result.surfaces_json))
            if a.ai_result.surfaces_json
            else []
        )
        ai_out = AIResultOut(
            result_id=a.ai_result.result_id,
            model_version=a.ai_result.model_version,
            risk_level=decrypt_field(a.ai_result.risk_level),
            uncertainty=float(decrypt_field(a.ai_result.uncertainty)),
            needs_referral=decrypt_field(a.ai_result.needs_referral).lower() == "true",
            surfaces=surfaces_list,
            predictions=[
                ConditionPredictionOut(
                    condition_code=p.condition_code,
                    risk_score=float(decrypt_field(p.risk_score)),
                    confidence=float(decrypt_field(p.confidence)),
                )
                for p in a.ai_result.predictions
            ],
            heatmaps=[
                SurfaceHeatmapOut(
                    heatmap_id=hm.heatmap_id,
                    image_id=hm.image_id,
                    surface_type=hm.surface_image.surface_type.value,
                    surface_contribution=hm.surface_contribution,
                    heatmap_url=f"/v1/heatmaps/{hm.heatmap_id}",
                )
                for hm in a.ai_result.heatmaps
            ],
        )

    verdict_out = None
    if a.verdict:
        verdict_out = VerdictOut(
            verdict_id=a.verdict.verdict_id,
            verdict_status=a.verdict.verdict_status,
            comment=decrypt_field(a.verdict.comment) if a.verdict.comment else None,
            decided_at=a.verdict.decided_at,
        )

    return AssessmentDetailOut(
        assessment_id=a.assessment_id,
        session_code=a.session_code,
        status=a.status,
        patient_id=a.patient.patient_id,
        patient_code=a.patient.patient_code,
        patient_name=decrypt_field(a.patient.full_name),
        patient_age=a.patient.age,
        patient_sex=a.patient.sex.value,
        created_at=a.created_at,
        ai_result=ai_out,
        verdict=verdict_out,
        uploaded_surfaces=[
            UploadedSurfaceOut(
                image_id=img.image_id,
                surface_type=img.surface_type.value,
                image_url=f"/v1/images/{img.image_id}",
            )
            for img in a.surface_images
        ],
    )

@router.get("/assessments", response_model=List[AssessmentHistoryItemOut])
def list_assessment_history(
    search: Optional[str] = Query(None, description="Search by session_code, patient_code, or patient_name"),
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    rows = (
        db.query(Assessment)
        .filter(
            Assessment.clinician_id == current_clinician.clinician_id,
            Assessment.hidden_at.is_(None),
        )
        .order_by(Assessment.created_at.desc())
        .all()
    )

    items = []
    for a in rows:
        p_name = decrypt_field(a.patient.full_name)
        r_level = decrypt_field(a.ai_result.risk_level) if a.ai_result else None
        summary_data = (
            json.loads(decrypt_field(a.ai_result.summary_json))
            if (a.ai_result and a.ai_result.summary_json)
            else {}
        )
        v_status = a.verdict.verdict_status if a.verdict else None

        if search and search.strip():
            q = search.strip().lower()
            if (
                q not in a.session_code.lower()
                and q not in a.patient.patient_code.lower()
                and q not in p_name.lower()
            ):
                continue

        items.append(
            AssessmentHistoryItemOut(
                assessment_id=a.assessment_id,
                session_code=a.session_code,
                status=a.status,
                patient_code=a.patient.patient_code,
                patient_name=p_name,
                risk_level=r_level,
                top_condition=summary_data.get("top_condition"),
                result_labels=summary_data.get("result_labels", []),
                verdict_status=v_status,
                created_at=a.created_at,
            )
        )
    return items

@router.post("/assessments/{assessment_id}/verdict", response_model=VerdictOut)
def submit_clinician_verdict(
    assessment_id: UUID,
    payload: VerdictRequest,
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    assessment = (
        db.query(Assessment)
        .filter(
            Assessment.assessment_id == assessment_id,
            Assessment.clinician_id == current_clinician.clinician_id,
            Assessment.hidden_at.is_(None),
        )
        .first()
    )
    if not assessment:
        raise HTTPException(status_code=404, detail="Assessment not found.")

    if assessment.status != AssessmentStatusEnum.completed:
        raise HTTPException(status_code=400, detail="AI analysis must complete before submitting a verdict.")

    clean_comment = payload.comment.strip() if payload.comment else ""
    if payload.verdict_status == VerdictStatusEnum.Reject and len(clean_comment) < 10:
        raise HTTPException(
            status_code=400,
            detail="A clinical comment of at least 10 characters is required when rejecting AI results.",
        )

    encrypted_comment = encrypt_field(clean_comment) if clean_comment else None

    if assessment.verdict:
        assessment.verdict.verdict_status = payload.verdict_status
        assessment.verdict.comment = encrypted_comment
        assessment.verdict.decided_at = _utcnow()
        verdict = assessment.verdict
    else:
        verdict = ClinicianVerdict(
            assessment_id=assessment.assessment_id,
            clinician_id=current_clinician.clinician_id,
            verdict_status=payload.verdict_status,
            comment=encrypted_comment,
        )
        db.add(verdict)

    db.add(AuditLog(
        clinician_id=current_clinician.clinician_id,
        action=f"VERDICT_{payload.verdict_status.value.upper()}",
        entity_type="clinician_verdicts",
        entity_id=str(assessment.assessment_id),
    ))
    db.commit()
    db.refresh(verdict)

    return VerdictOut(
        verdict_id=verdict.verdict_id,
        verdict_status=verdict.verdict_status,
        comment=clean_comment if clean_comment else None,
        decided_at=verdict.decided_at,
    )

@router.get("/heatmaps/{heatmap_id}")
def get_decrypted_heatmap(
    heatmap_id: str,
    db: Session = Depends(get_db),
    storage: ImageStorage = Depends(get_image_storage),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    hm = db.query(ImageHeatmap).filter(ImageHeatmap.heatmap_id == heatmap_id).first()
    if not hm or hm.result.assessment.clinician_id != current_clinician.clinician_id:
        raise HTTPException(status_code=404, detail="Heatmap not found.")

    try:
        png_bytes = storage.load_decrypted(hm.heatmap_storage_key)
    except FileNotFoundError:
        raise HTTPException(status_code=404, detail="Heatmap image is no longer available.")
    return Response(content=png_bytes, media_type="image/png")


def _image_media_type(data: bytes) -> str:
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return "image/png"
    if data[:3] == b"\xff\xd8\xff":
        return "image/jpeg"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp"
    return "application/octet-stream"

@router.get("/images/{image_id}")
def get_decrypted_surface_image(
    image_id: UUID,
    db: Session = Depends(get_db),
    storage: ImageStorage = Depends(get_image_storage),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    """Original surface photo for the owning clinician (results screen and PDF export, FR-1.42)."""
    img = db.query(SurfaceImage).filter(SurfaceImage.image_id == image_id).first()
    if (
        not img
        or img.assessment.clinician_id != current_clinician.clinician_id
        or img.assessment.hidden_at is not None
    ):
        raise HTTPException(status_code=404, detail="Image not found.")

    try:
        data = storage.load_decrypted(img.storage_key)
    except FileNotFoundError:
        raise HTTPException(status_code=404, detail="Image not found.")
    return Response(content=data, media_type=_image_media_type(data), headers={"Cache-Control": "no-store"})

@router.get("/assessments/{assessment_id}/report.pdf")
def download_assessment_pdf_report(
    assessment_id: UUID,
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    a = (
        db.query(Assessment)
        .filter(
            Assessment.assessment_id == assessment_id,
            Assessment.clinician_id == current_clinician.clinician_id,
            Assessment.hidden_at.is_(None),
        )
        .first()
    )
    if not a:
        raise HTTPException(status_code=404, detail="Assessment not found.")

    if a.status != AssessmentStatusEnum.completed or not a.ai_result:
        raise HTTPException(
            status_code=400,
            detail="PDF report can only be generated after AI screening analysis is completed.",
        )

    ai_data = {
        "model_version": a.ai_result.model_version,
        "risk_level": decrypt_field(a.ai_result.risk_level),
        "uncertainty": float(decrypt_field(a.ai_result.uncertainty)),
        "needs_referral": decrypt_field(a.ai_result.needs_referral).lower() == "true",
        "predictions": [
            {
                "condition_code": p.condition_code,
                "risk_score": float(decrypt_field(p.risk_score)),
                "confidence": float(decrypt_field(p.confidence)),
            }
            for p in a.ai_result.predictions
        ],
        "surfaces": [
            {
                "surface_type": hm.surface_image.surface_type.value,
                "surface_contribution": hm.surface_contribution,
            }
            for hm in a.ai_result.heatmaps
        ],
    }

    verdict_data = None
    if a.verdict:
        verdict_data = {
            "verdict_status": a.verdict.verdict_status.value,
            "comment": decrypt_field(a.verdict.comment) if a.verdict.comment else None,
            "decided_at": a.verdict.decided_at,
        }

    pdf_bytes = generate_assessment_pdf(
        session_code=a.session_code,
        created_at=a.created_at,
        clinician_name=current_clinician.full_name,
        patient_code=a.patient.patient_code,
        patient_name=decrypt_field(a.patient.full_name),
        patient_age=a.patient.age,
        patient_sex=a.patient.sex.value,
        ai_data=ai_data,
        verdict_data=verdict_data,
    )

    db.add(AuditLog(
        clinician_id=current_clinician.clinician_id,
        action="PDF_REPORT_EXPORTED",
        entity_type="assessments",
        entity_id=str(a.assessment_id),
    ))
    db.commit()

    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'attachment; filename="GLANCE_{a.session_code}.pdf"'
        },
    )
