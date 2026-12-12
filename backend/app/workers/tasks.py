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
    ConditionPrediction,
    ImageHeatmap,
    AssessmentStatusEnum,
    AuditLog,
)
from app.storage.image_storage import get_image_storage
from app.services.inference_client import get_inference_client
from app.services.fcm_service import send_push_to_clinician

logger = logging.getLogger(__name__)


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


@celery_app.task(name="app.workers.tasks.run_ai_screening_task", bind=True, max_retries=2)
def run_ai_screening_task(self, assessment_id_str: str):
    """Background worker job: decrypts 5 surface images, calls ViT inference, saves encrypted results & heatmaps."""
    assessment_id = UUID(assessment_id_str)
    db = SessionLocal()
    storage = get_image_storage()
    client = get_inference_client()

    try:
        assessment = db.query(Assessment).filter(Assessment.assessment_id == assessment_id).first()
        if not assessment:
            logger.warning(f"Assessment {assessment_id} not found in worker.")
            return {"status": "not_found"}

        surfaces_payload = {}
        surface_map = {}
        for img in assessment.surface_images:
            raw_bytes = storage.load_decrypted(img.storage_key)
            surfaces_payload[img.surface_type.value] = raw_bytes
            surface_map[img.surface_type.value] = img

        output = client.run_screening(surfaces_payload)

        if assessment.ai_result:
            db.delete(assessment.ai_result)
            db.flush()

        ai_res = AIScreeningResult(
            assessment_id=assessment.assessment_id,
            model_version=output["model_version"],
            risk_level=encrypt_field(str(output["risk_level"])),
            uncertainty=encrypt_field(str(output["uncertainty"])),
            needs_referral=encrypt_field("true" if output["needs_referral"] else "false"),
        )
        db.add(ai_res)
        db.flush()

        for pred in output["predictions"]:
            db.add(ConditionPrediction(
                result_id=ai_res.result_id,
                condition_code=pred["condition_code"],
                risk_score=encrypt_field(str(pred["risk_score"])),
                confidence=encrypt_field(str(pred["confidence"])),
            ))

        for s_name, s_data in output["surfaces"].items():
            img_row = surface_map.get(s_name)
            if not img_row:
                continue
            img_row.uncertainty = encrypt_field(str(s_data["surface_uncertainty"]))
            hm_key = f"heatmaps/{assessment.assessment_id}/{s_name}_{uuid.uuid4().hex}.enc"
            storage.save_encrypted(hm_key, s_data["heatmap_png"])

            db.add(ImageHeatmap(
                result_id=ai_res.result_id,
                image_id=img_row.image_id,
                heatmap_storage_key=hm_key,
                surface_contribution=s_data["surface_contribution"],
            ))

        assessment.status = AssessmentStatusEnum.completed
        db.add(AuditLog(
            clinician_id=assessment.clinician_id,
            action="AI_ANALYSIS_COMPLETED",
            entity_type="assessments",
            entity_id=str(assessment.assessment_id),
        ))
        db.commit()
        if assessment.clinician:
            send_push_to_clinician(
                db=db,
                clinician=assessment.clinician,
                title="GLANCE Screening Complete",
                body=f"AI screening results are ready for session {assessment.session_code}.",
                data={
                    "type": "assessment_completed",
                    "assessment_id": str(assessment.assessment_id),
                    "session_code": assessment.session_code,
                    "risk_level": str(output["risk_level"]),
                },
            )
        logger.info(f"Completed AI screening job for assessment {assessment_id}")
        return {"status": "completed", "assessment_id": assessment_id_str}

    except Exception as exc:
        db.rollback()
        logger.exception(f"AI screening job failed for {assessment_id}: {exc}")
        failed_a = db.query(Assessment).filter(Assessment.assessment_id == assessment_id).first()
        if failed_a:
            failed_a.status = AssessmentStatusEnum.failed
            db.commit()
        raise
    finally:
        db.close()


@celery_app.task(name="app.workers.tasks.purge_expired_deactivated_accounts")
def purge_expired_deactivated_accounts():
    """Architecture Diagram task: permanently deletes accounts deactivated >= 30 days ago."""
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
