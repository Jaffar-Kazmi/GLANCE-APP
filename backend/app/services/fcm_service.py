import logging
import os
from typing import Dict, List, Optional
from sqlalchemy.orm import Session

from app.core.config import settings
from app.db.models import Clinician, DeviceToken

logger = logging.getLogger(__name__)

_firebase_initialized = False


def _init_firebase() -> bool:
    global _firebase_initialized
    if _firebase_initialized:
        return True

    cred_path = settings.FIREBASE_CREDENTIALS_PATH
    if not cred_path or not os.path.exists(cred_path):
        return False

    try:
        import firebase_admin
        from firebase_admin import credentials

        if not firebase_admin._apps:
            cred = credentials.Certificate(cred_path)
            firebase_admin.initialize_app(cred)
        _firebase_initialized = True
        return True
    except Exception as exc:
        logger.error(f"Failed to initialize Firebase Admin SDK: {exc}")
        return False


def send_push_to_clinician(
    db: Session,
    clinician: Clinician,
    title: str,
    body: str,
    data: Optional[Dict[str, str]] = None,
) -> Dict[str, int]:
    """Sends FCM push notification to all registered devices of a clinician if push_enabled is True."""
    if not clinician.push_enabled:
        logger.info(f"Push disabled for clinician {clinician.clinician_id}; skipping notification.")
        return {"sent": 0, "failed": 0}

    tokens: List[DeviceToken] = (
        db.query(DeviceToken)
        .filter(DeviceToken.clinician_id == clinician.clinician_id)
        .all()
    )
    if not tokens:
        logger.info(f"No registered device tokens for clinician {clinician.clinician_id}.")
        return {"sent": 0, "failed": 0}

    payload_data = {k: str(v) for k, v in (data or {}).items()}
    firebase_ready = _init_firebase()

    if not firebase_ready:
        for dt in tokens:
            print(
                f"\n==========================================\n"
                f"[GLANCE FCM PUSH - DEV MODE]\n"
                f"To Clinician: {clinician.email} ({dt.platform})\n"
                f"Token: {dt.push_token[:24]}...\n"
                f"Title: {title}\n"
                f"Body: {body}\n"
                f"Data: {payload_data}\n"
                f"==========================================\n",
                flush=True,
            )
        return {"sent": len(tokens), "failed": 0}

    from firebase_admin import messaging

    sent_count = 0
    failed_count = 0
    for dt in tokens:
        msg = messaging.Message(
            notification=messaging.Notification(title=title, body=body),
            data=payload_data,
            token=dt.push_token,
        )
        try:
            messaging.send(msg)
            sent_count += 1
        except messaging.UnregisteredError:
            logger.warning(f"Removing unregistered FCM token {dt.device_id}")
            db.delete(dt)
            failed_count += 1
        except Exception as exc:
            logger.error(f"FCM send failed for device {dt.device_id}: {exc}")
            failed_count += 1

    if failed_count:
        db.commit()

    return {"sent": sent_count, "failed": failed_count}
