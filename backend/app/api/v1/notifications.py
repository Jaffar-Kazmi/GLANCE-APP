from datetime import datetime, timezone
from typing import Literal
from uuid import UUID
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.core.deps import get_current_clinician
from app.db.models import Clinician, DeviceToken
from app.db.session import get_db
from app.services.fcm_service import send_push_to_clinician

router = APIRouter(prefix="/v1/notifications", tags=["Notifications & FCM"])


class DeviceTokenRegisterRequest(BaseModel):
    push_token: str = Field(..., min_length=10, max_length=512)
    platform: Literal["android", "ios"]


class DeviceTokenOut(BaseModel):
    device_id: UUID
    platform: str
    updated_at: datetime


class DeviceTokenDeleteRequest(BaseModel):
    push_token: str = Field(..., min_length=10, max_length=512)


@router.post("/device-token", response_model=DeviceTokenOut, status_code=status.HTTP_200_OK)
def register_device_token(
    payload: DeviceTokenRegisterRequest,
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    existing = (
        db.query(DeviceToken)
        .filter(
            DeviceToken.clinician_id == current_clinician.clinician_id,
            DeviceToken.push_token == payload.push_token,
        )
        .first()
    )
    if existing:
        existing.platform = payload.platform
        existing.updated_at = datetime.now(timezone.utc)
        db.commit()
        db.refresh(existing)
        return existing

    token_row = DeviceToken(
        clinician_id=current_clinician.clinician_id,
        push_token=payload.push_token,
        platform=payload.platform,
    )
    db.add(token_row)
    db.commit()
    db.refresh(token_row)
    return token_row


@router.delete("/device-token", status_code=status.HTTP_204_NO_CONTENT)
def unregister_device_token(
    payload: DeviceTokenDeleteRequest,
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    token_row = (
        db.query(DeviceToken)
        .filter(
            DeviceToken.clinician_id == current_clinician.clinician_id,
            DeviceToken.push_token == payload.push_token,
        )
        .first()
    )
    if not token_row:
        raise HTTPException(status_code=404, detail="Device token not found.")

    db.delete(token_row)
    db.commit()


@router.post("/test")
def send_test_push_notification(
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    result = send_push_to_clinician(
        db=db,
        clinician=current_clinician,
        title="GLANCE Push Test",
        body="Push notifications are active for your GLANCE clinician account.",
        data={"type": "test_notification"},
    )
    return {"status": "ok", **result}
