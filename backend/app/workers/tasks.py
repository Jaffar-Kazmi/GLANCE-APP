import json
import logging
import uuid
from datetime import datetime, timedelta, timezone
from uuid import UUID

from app.workers.celery_app import celery_app
from app.core.security import encrypt_field
from app.db.session import SessionLocal
from app.db.models import (
    Clinician,
    AccountStatusEnum,
    Assessment,
    AIScreeningResult,
    ImageHeatmap,
    AssessmentStatusEnum,
    AuditLog,
)
from app.storage.image_storage import get_image_storage, ImageStorage
from app.services.fcm_service import send_push_to_clinician
from backend_integration.inference_client import InferenceClient
from backend_integration.analysis_job import StoredImage, run_analysis

logger = logging.getLogger(__name__)


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


class SQLAlchemyAnalysisStore:
    """Connects backend_integration.analysis_job to PostgreSQL + AES-256-GCM storage."""

    def __init__(self, db, storage: ImageStorage):
        self.db = db
        self.storage = storage
        self._pending_heatmaps: list[dict] = []
        self._risk_level: str | None = None

    def load_images(self, assessment_id: str) -> list[StoredImage]:
        assessment = (
            self.db.query(Assessment)
            .filter(Assessment.assessment_id == UUID(assessment_id))
            .first()
        )
        if not assessment:
            return []

        result: list[StoredImage] = []
        for img in assessment.surface_images:
            raw_bytes = self.storage.load_decrypted(img.storage_key)
            result.append(
                StoredImage(
                    image_id=str(img.image_id),
                    surface_type=img.surface_type.value,
                    data=raw_bytes,
                )
            )
        return result

    def save_heatmap(self, heatmap_id: str, png: bytes, assessment_id: str, image_id: str) -> None:
        hm_key = f"heatmaps/{assessment_id}/{heatmap_id}_{uuid.uuid4().hex[:8]}.enc"
        self.storage.save_encrypted(hm_key, png)
        self._pending_heatmaps.append(
            {
                "heatmap_id": str(heatmap_id),
                "image_id": UUID(str(image_id)),
                "heatmap_storage_key": hm_key,
            }
        )

    def save_result(self, assessment_id: str, ai_result: dict, summary: dict) -> None:
        a_uuid = UUID(assessment_id)
        assessment = (
            self.db.query(Assessment)
            .filter(Assessment.assessment_id == a_uuid)
            .first()
        )
        if not assessment:
            raise RuntimeError(f"Assessment {assessment_id} not found")

        if assessment.ai_result:
            for old_hm in assessment.ai_result.heatmaps:
                self.storage.delete_file(old_hm.heatmap_storage_key)
            self.db.delete(assessment.ai_result)
            self.db.flush()

        self._risk_level = str(ai_result["risk_level"])

        ai_res = AIScreeningResult(
            assessment_id=a_uuid,
            model_version=ai_result["model_version"],
            risk_level=encrypt_field(str(ai_result["risk_level"])),
            uncertainty=encrypt_field(str(ai_result["uncertainty"])),
            needs_referral=encrypt_field("true" if ai_result["needs_referral"] else "false"),
            surfaces_json=encrypt_field(json.dumps(ai_result["surfaces"])),
            summary_json=encrypt_field(json.dumps(summary)),
        )
        self.db.add(ai_res)
        self.db.flush()

        surface_unc_map = {}
        for block in ai_result["surfaces"]:
            pid = block.get("photo_id")
            if pid:
                surface_unc_map[str(pid)] = block["disease"]["uncertainty"]

        for img in assessment.surface_images:
            unc = surface_unc_map.get(str(img.image_id))
            if unc is not None:
                img.uncertainty = encrypt_field(str(unc))

        for hm in self._pending_heatmaps:
            self.db.add(
                ImageHeatmap(
                    heatmap_id=hm["heatmap_id"],
                    result_id=ai_res.result_id,
                    image_id=hm["image_id"],
                    heatmap_storage_key=hm["heatmap_storage_key"],
                    surface_contribution=None,
                )
            )
        self._pending_heatmaps.clear()
        self.db.commit()

    def set_status(self, assessment_id: str, status: str) -> None:
        a_uuid = UUID(assessment_id)
        assessment = (
            self.db.query(Assessment)
            .filter(Assessment.assessment_id == a_uuid)
            .first()
        )
        if not assessment:
            return
        assessment.status = AssessmentStatusEnum(status)
        if status == "completed":
            self.db.add(
                AuditLog(
                    clinician_id=assessment.clinician_id,
                    action="AI_ANALYSIS_COMPLETED",
                    entity_type="assessments",
                    entity_id=str(assessment.assessment_id),
                )
            )
        self.db.commit()


@celery_app.task(name="app.workers.tasks.run_ai_screening_task", bind=True, max_retries=2)
def run_ai_screening_task(self, assessment_id_str: str):
    """Background worker job: decrypts images, calls remote inference service, saves encrypted results & heatmaps."""
    db = SessionLocal()
    storage = get_image_storage()
    client = InferenceClient()
    store = SQLAlchemyAnalysisStore(db=db, storage=storage)

    def _notify_clinician(a_id: str, ok: bool) -> None:
        if not ok:
            return
        assessment = db.query(Assessment).filter(Assessment.assessment_id == UUID(a_id)).first()
        if assessment and assessment.clinician:
            send_push_to_clinician(
                db=db,
                clinician=assessment.clinician,
                title="GLANCE Screening Complete",
                body=f"AI screening results are ready for session {assessment.session_code}.",
                data={
                    "type": "assessment_completed",
                    "assessment_id": str(assessment.assessment_id),
                    "session_code": assessment.session_code,
                    "risk_level": store._risk_level or "",
                },
            )

    try:
        ok = run_analysis(
            assessment_id=assessment_id_str,
            store=store,
            client=client,
            notify=_notify_clinician,
        )
        return {"status": "completed" if ok else "failed", "assessment_id": assessment_id_str}
    finally:
        db.close()


@celery_app.task(name="app.workers.tasks.purge_expired_deactivated_accounts")
def purge_expired_deactivated_accounts():
    """Permanently deletes accounts deactivated >= 30 days ago."""
    db = SessionLocal()
    cutoff = _utcnow() - timedelta(days=30)
    try:
        expired_users = (
            db.query(Clinician)
            .filter(
                Clinician.status == AccountStatusEnum.deactivated,
                Clinician.deactivated_at.isnot(None),
                Clinician.deactivated_at <= cutoff,
            )
            .all()
        )
        storage = get_image_storage()
        deleted_count = 0
        for user in expired_users:
            # FR-1.20: delete encrypted photos + heatmaps from storage, not just DB rows.
            for assessment in db.query(Assessment).filter(Assessment.clinician_id == user.clinician_id).all():
                for img in assessment.surface_images:
                    if img.heatmap:
                        storage.delete_file(img.heatmap.heatmap_storage_key)
                    storage.delete_file(img.storage_key)
                db.delete(assessment)
            for report in user.feedback_reports:
                if report.screenshot_key:
                    storage.delete_file(report.screenshot_key)
            # Keep audit rows but strip the clinician identity (anonymized trail).
            db.query(AuditLog).filter(AuditLog.clinician_id == user.clinician_id).update(
                {"clinician_id": None}, synchronize_session=False
            )
            db.flush()
            db.delete(user)
            deleted_count += 1

        db.commit()
        logger.info(f"30-day account retention cleanup: purged {deleted_count} accounts.")
        return {"purged_accounts": deleted_count}
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()


@celery_app.task(name="app.workers.tasks.send_draft_reminders_task")
def send_draft_reminders_task():
    """Hourly: push a reminder to clinicians with drafts older than a day (once per day)."""
    from app.services.draft_reminders import send_draft_reminders

    db = SessionLocal()
    try:
        return send_draft_reminders(db)
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()
