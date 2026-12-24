"""Daily push reminder for unfinished screenings (drafts).

A clinician gets at most one reminder per DRAFT_REMINDER_AFTER_HOURS, only when:
  * the account is active and both "Push notifications" and "Draft reminders" are on,
  * at least one of their drafts (not hidden) is older than DRAFT_REMINDER_AFTER_HOURS.
"""
import logging
from datetime import datetime, timedelta, timezone
from typing import Callable, Optional

from sqlalchemy.orm import Session

from app.core.config import settings
from app.db.models import AccountStatusEnum, Assessment, AssessmentStatusEnum, Clinician

logger = logging.getLogger(__name__)


def _aware(dt: Optional[datetime]) -> Optional[datetime]:
    if dt is None:
        return None
    return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)


def reminder_text(count: int) -> tuple[str, str]:
    if count == 1:
        return "Unfinished screening", "You have 1 unfinished screening. Open GLANCE to finish or delete it."
    return "Unfinished screenings", f"You have {count} unfinished screenings. Open GLANCE to finish or delete them."


def send_draft_reminders(db: Session, now: Optional[datetime] = None, push: Optional[Callable] = None) -> dict:
    """Sends the reminders that are due. Returns {"reminded": n}."""
    if push is None:
        from app.services.fcm_service import send_push_to_clinician as push

    now = now or datetime.now(timezone.utc)
    gap = timedelta(hours=settings.DRAFT_REMINDER_AFTER_HOURS)
    cutoff = now - gap

    clinicians = (
        db.query(Clinician)
        .filter(
            Clinician.status == AccountStatusEnum.active,
            Clinician.draft_reminders_enabled.is_(True),
            Clinician.push_enabled.is_(True),
        )
        .all()
    )
    reminded = 0
    for c in clinicians:
        last = _aware(c.last_draft_reminder_at)
        if last is not None and last > cutoff:
            continue
        old_drafts = [
            a
            for a in db.query(Assessment)
            .filter(
                Assessment.clinician_id == c.clinician_id,
                Assessment.status == AssessmentStatusEnum.draft,
                Assessment.hidden_at.is_(None),
            )
            .all()
            if _aware(a.created_at) <= cutoff
        ]
        if not old_drafts:
            continue
        title, body = reminder_text(len(old_drafts))
        try:
            push(db, c, title, body, {"type": "draft_reminder", "count": str(len(old_drafts))})
        except Exception:
            logger.exception("Draft reminder push failed for clinician %s", c.clinician_id)
            continue
        c.last_draft_reminder_at = now
        reminded += 1
    db.commit()
    logger.info("Draft reminders sent: %s", reminded)
    return {"reminded": reminded}
