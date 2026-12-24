import secrets
import uuid
from datetime import datetime, timedelta, timezone
from typing import Optional
import httpx
from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile, status
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.security import (
    hash_password,
    verify_password,
    hash_token_or_code,
    create_access_token,
)
from app.core.deps import get_current_clinician
from app.db.session import get_db
from app.db.models import (
    Clinician,
    VerificationCode,
    RefreshToken,
    FeedbackReport,
    AuditLog,
    AccountStatusEnum,
    CodePurposeEnum,
)
from app.services.email_sender import get_email_sender, EmailSender
from app.storage.image_storage import get_image_storage, ImageStorage
from app.api.v1.schemas_auth import (
    SignupRequest,
    VerifyEmailRequest,
    ResendCodeRequest,
    LoginRequest,
    GoogleAuthRequest,
    ForgotPasswordRequest,
    ResetPasswordRequest,
    ChangePasswordRequest,
    ProfileUpdateRequest,
    FeedbackResponse,
    RefreshRequest,
    LogoutRequest,
    TokenResponse,
    ClinicianProfileResponse,
)

router = APIRouter(prefix="/v1", tags=["Authentication & Profile"])

def _utcnow() -> datetime:
    return datetime.now(timezone.utc)

def _log_audit(db: Session, clinician_id, action: str, entity_type: str, entity_id: str = None):
    log = AuditLog(
        clinician_id=clinician_id,
        action=action,
        entity_type=entity_type,
        entity_id=str(entity_id) if entity_id else None,
    )
    db.add(log)

def _issue_6_digit_code(db: Session, clinician: Clinician, purpose: CodePurposeEnum, email_sender: EmailSender):
    raw_code = f"{secrets.randbelow(1000000):06d}"
    vc = VerificationCode(
        clinician_id=clinician.clinician_id,
        purpose=purpose,
        code_hash=hash_token_or_code(raw_code),
        expires_at=_utcnow() + timedelta(minutes=10),
    )
    db.add(vc)
    email_sender.send_verification_code(clinician.email, raw_code, purpose.value)

def _issue_session_tokens(db: Session, clinician: Clinician, device_name: str | None) -> TokenResponse:
    access_token = create_access_token(clinician.clinician_id)
    raw_refresh = secrets.token_urlsafe(48)
    refresh_row = RefreshToken(
        clinician_id=clinician.clinician_id,
        token_hash=hash_token_or_code(raw_refresh),
        device_name=device_name,
        expires_at=_utcnow() + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
    )
    db.add(refresh_row)
    return TokenResponse(
        access_token=access_token,
        refresh_token=raw_refresh,
        expires_in_seconds=settings.ACCESS_TOKEN_EXPIRE_MINUTES * 60,
    )

def _verify_google_id_token(id_token: str) -> dict:
    try:
        resp = httpx.get(
            "https://oauth2.googleapis.com/tokeninfo",
            params={"id_token": id_token},
            timeout=10.0,
        )
    except httpx.RequestError:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Unable to reach Google authentication service.",
        )

    if resp.status_code != 200:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired Google ID token.",
        )

    data = resp.json()
    if settings.GOOGLE_CLIENT_ID and data.get("aud") != settings.GOOGLE_CLIENT_ID:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Google token audience mismatch.",
        )

    if not data.get("email") or str(data.get("email_verified")).lower() != "true":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Google account email is missing or unverified.",
        )

    return data

@router.post("/auth/signup", status_code=status.HTTP_201_CREATED)
def signup(
    payload: SignupRequest,
    db: Session = Depends(get_db),
    email_sender: EmailSender = Depends(get_email_sender),
):
    existing = db.query(Clinician).filter(Clinician.email == payload.email.lower()).first()
    if existing:
        if existing.email_verified:
            raise HTTPException(status_code=400, detail="Email is already registered.")
        existing.full_name = payload.full_name
        existing.password_hash = hash_password(payload.password)
        _issue_6_digit_code(db, existing, CodePurposeEnum.signup, email_sender)
        db.commit()
        return {"message": "Verification code sent to email.", "email": existing.email}

    clinician = Clinician(
        full_name=payload.full_name,
        email=payload.email.lower(),
        email_verified=False,
        password_hash=hash_password(payload.password),
    )
    db.add(clinician)
    db.flush()

    _issue_6_digit_code(db, clinician, CodePurposeEnum.signup, email_sender)
    _log_audit(db, clinician.clinician_id, "CLINICIAN_SIGNUP", "clinicians", clinician.clinician_id)
    db.commit()

    return {"message": "Account created. Please enter the 6-digit verification code sent to your email.", "email": clinician.email}

@router.post("/auth/verify-email")
def verify_email(payload: VerifyEmailRequest, db: Session = Depends(get_db)):
    clinician = db.query(Clinician).filter(Clinician.email == payload.email.lower()).first()
    if not clinician:
        raise HTTPException(status_code=404, detail="Account not found.")

    vc = (
        db.query(VerificationCode)
        .filter(
            VerificationCode.clinician_id == clinician.clinician_id,
            VerificationCode.purpose == CodePurposeEnum.signup,
            VerificationCode.used_at.is_(None),
        )
        .order_by(VerificationCode.expires_at.desc())
        .first()
    )

    if not vc or vc.expires_at < _utcnow():
        raise HTTPException(status_code=400, detail="Verification code expired or invalid.")

    if vc.attempts >= 5:
        raise HTTPException(status_code=429, detail="Too many invalid attempts. Request a new code.")

    if vc.code_hash != hash_token_or_code(payload.code):
        vc.attempts += 1
        db.commit()
        raise HTTPException(status_code=400, detail="Incorrect 6-digit verification code.")

    vc.used_at = _utcnow()
    clinician.email_verified = True
    _log_audit(db, clinician.clinician_id, "EMAIL_VERIFIED", "clinicians", clinician.clinician_id)
    db.commit()

    return {"message": "Email verified successfully. You can now log in."}

@router.post("/auth/resend-code")
def resend_code(
    payload: ResendCodeRequest,
    db: Session = Depends(get_db),
    email_sender: EmailSender = Depends(get_email_sender),
):
    clinician = db.query(Clinician).filter(Clinician.email == payload.email.lower()).first()
    if not clinician:
        raise HTTPException(status_code=404, detail="Account not found.")

    latest_vc = (
        db.query(VerificationCode)
        .filter(
            VerificationCode.clinician_id == clinician.clinician_id,
            VerificationCode.purpose == CodePurposeEnum.signup,
        )
        .order_by(VerificationCode.expires_at.desc())
        .first()
    )
    if latest_vc:
        issued_at = latest_vc.expires_at - timedelta(minutes=10)
        if (_utcnow() - issued_at).total_seconds() < 60:
            raise HTTPException(status_code=429, detail="Please wait 60 seconds before requesting a new code.")

    _issue_6_digit_code(db, clinician, CodePurposeEnum.signup, email_sender)
    db.commit()
    return {"message": "A new 6-digit verification code has been sent."}

@router.post("/auth/login", response_model=TokenResponse)
def login(payload: LoginRequest, db: Session = Depends(get_db)):
    clinician = db.query(Clinician).filter(Clinician.email == payload.email.lower()).first()
    if not clinician or not clinician.password_hash:
        raise HTTPException(status_code=401, detail="Invalid email or password.")

    if clinician.locked_until and clinician.locked_until > _utcnow():
        remaining = int((clinician.locked_until - _utcnow()).total_seconds())
        raise HTTPException(
            status_code=423,
            detail=f"Account temporarily locked due to 3 failed attempts. Try again in {remaining} seconds.",
        )

    if not verify_password(payload.password, clinician.password_hash):
        clinician.failed_attempts += 1
        if clinician.failed_attempts >= 3:
            clinician.locked_until = _utcnow() + timedelta(minutes=2)
            clinician.failed_attempts = 0
        db.commit()
        raise HTTPException(status_code=401, detail="Invalid email or password.")

    if not clinician.email_verified:
        raise HTTPException(status_code=403, detail="Email not verified. Please verify your 6-digit code first.")

    clinician.failed_attempts = 0
    clinician.locked_until = None
    if clinician.status == AccountStatusEnum.deactivated:
        clinician.status = AccountStatusEnum.active
        clinician.deactivated_at = None

    tokens = _issue_session_tokens(db, clinician, payload.device_name)
    _log_audit(db, clinician.clinician_id, "CLINICIAN_LOGIN", "clinicians", clinician.clinician_id)
    db.commit()
    return tokens

@router.post("/auth/google", response_model=TokenResponse)
def google_sign_in(payload: GoogleAuthRequest, db: Session = Depends(get_db)):
    google_user = _verify_google_id_token(payload.id_token)
    google_sub = google_user["sub"]
    email = google_user["email"].lower()
    full_name = (google_user.get("name") or email.split("@")[0])[:120]

    clinician = (
        db.query(Clinician)
        .filter((Clinician.google_id == google_sub) | (Clinician.email == email))
        .first()
    )

    if clinician:
        if clinician.google_id and clinician.google_id != google_sub:
            raise HTTPException(status_code=409, detail="Email is linked to a different Google account.")
        clinician.google_id = google_sub
        clinician.email_verified = True
        clinician.failed_attempts = 0
        clinician.locked_until = None
        if clinician.status == AccountStatusEnum.deactivated:
            clinician.status = AccountStatusEnum.active
            clinician.deactivated_at = None
        audit_action = "CLINICIAN_GOOGLE_LOGIN"
    else:
        clinician = Clinician(
            full_name=full_name,
            email=email,
            email_verified=True,
            password_hash=None,
            google_id=google_sub,
        )
        db.add(clinician)
        db.flush()
        audit_action = "CLINICIAN_GOOGLE_SIGNUP"

    tokens = _issue_session_tokens(db, clinician, payload.device_name)
    _log_audit(db, clinician.clinician_id, audit_action, "clinicians", clinician.clinician_id)
    db.commit()
    return tokens

@router.post("/auth/forgot-password")
def forgot_password(
    payload: ForgotPasswordRequest,
    db: Session = Depends(get_db),
    email_sender: EmailSender = Depends(get_email_sender),
):
    clinician = db.query(Clinician).filter(Clinician.email == payload.email.lower()).first()
    if clinician:
        latest_vc = (
            db.query(VerificationCode)
            .filter(
                VerificationCode.clinician_id == clinician.clinician_id,
                VerificationCode.purpose == CodePurposeEnum.password_reset,
            )
            .order_by(VerificationCode.expires_at.desc())
            .first()
        )
        if latest_vc:
            issued_at = latest_vc.expires_at - timedelta(minutes=10)
            if (_utcnow() - issued_at).total_seconds() < 60:
                raise HTTPException(status_code=429, detail="Please wait 60 seconds before requesting a new reset code.")

        _issue_6_digit_code(db, clinician, CodePurposeEnum.password_reset, email_sender)
        _log_audit(db, clinician.clinician_id, "PASSWORD_RESET_REQUESTED", "clinicians", clinician.clinician_id)
        db.commit()

    return {"message": "If an account exists with this email, a 6-digit password reset code has been sent."}

@router.post("/auth/reset-password")
def reset_password(payload: ResetPasswordRequest, db: Session = Depends(get_db)):
    clinician = db.query(Clinician).filter(Clinician.email == payload.email.lower()).first()
    if not clinician:
        raise HTTPException(status_code=400, detail="Invalid or expired password reset code.")

    vc = (
        db.query(VerificationCode)
        .filter(
            VerificationCode.clinician_id == clinician.clinician_id,
            VerificationCode.purpose == CodePurposeEnum.password_reset,
            VerificationCode.used_at.is_(None),
        )
        .order_by(VerificationCode.expires_at.desc())
        .first()
    )

    if not vc or vc.expires_at < _utcnow():
        raise HTTPException(status_code=400, detail="Password reset code expired or invalid.")

    if vc.attempts >= 5:
        raise HTTPException(status_code=429, detail="Too many invalid attempts. Request a new reset code.")

    if vc.code_hash != hash_token_or_code(payload.code):
        vc.attempts += 1
        db.commit()
        raise HTTPException(status_code=400, detail="Incorrect 6-digit password reset code.")

    vc.used_at = _utcnow()
    clinician.password_hash = hash_password(payload.new_password)
    clinician.email_verified = True
    clinician.failed_attempts = 0
    clinician.locked_until = None

    now = _utcnow()
    db.query(RefreshToken).filter(
        RefreshToken.clinician_id == clinician.clinician_id,
        RefreshToken.revoked_at.is_(None),
    ).update({"revoked_at": now})

    _log_audit(db, clinician.clinician_id, "PASSWORD_RESET_COMPLETED", "clinicians", clinician.clinician_id)
    db.commit()

    return {"message": "Password reset successfully. Please log in with your new password."}

@router.post("/auth/change-password")
def change_password(
    payload: ChangePasswordRequest,
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    if not current_clinician.password_hash:
        raise HTTPException(
            status_code=400,
            detail="This account uses Google Sign-In and does not have a local password.",
        )

    if not verify_password(payload.current_password, current_clinician.password_hash):
        raise HTTPException(status_code=400, detail="Current password is incorrect.")

    if payload.current_password == payload.new_password:
        raise HTTPException(status_code=400, detail="New password must be different from current password.")

    current_clinician.password_hash = hash_password(payload.new_password)
    now = _utcnow()
    db.query(RefreshToken).filter(
        RefreshToken.clinician_id == current_clinician.clinician_id,
        RefreshToken.revoked_at.is_(None),
    ).update({"revoked_at": now})

    _log_audit(db, current_clinician.clinician_id, "PASSWORD_CHANGED", "clinicians", current_clinician.clinician_id)
    db.commit()

    return {"message": "Password changed successfully. Please log in again with your new password."}

@router.post("/auth/refresh", response_model=TokenResponse)
def refresh_session(payload: RefreshRequest, db: Session = Depends(get_db)):
    token_hash = hash_token_or_code(payload.refresh_token)
    rt = db.query(RefreshToken).filter(RefreshToken.token_hash == token_hash).first()

    if not rt or rt.revoked_at is not None or rt.expires_at < _utcnow():
        raise HTTPException(status_code=401, detail="Session expired, please log in again.")

    access_token = create_access_token(rt.clinician_id)
    return TokenResponse(
        access_token=access_token,
        refresh_token=payload.refresh_token,
        expires_in_seconds=settings.ACCESS_TOKEN_EXPIRE_MINUTES * 60,
    )

@router.post("/auth/logout")
def logout(payload: LogoutRequest, db: Session = Depends(get_db)):
    token_hash = hash_token_or_code(payload.refresh_token)
    rt = db.query(RefreshToken).filter(RefreshToken.token_hash == token_hash).first()
    if rt and rt.revoked_at is None:
        rt.revoked_at = _utcnow()
        _log_audit(db, rt.clinician_id, "CLINICIAN_LOGOUT", "clinicians", rt.clinician_id)
        db.commit()
    return {"message": "Logged out successfully."}

@router.get("/me", response_model=ClinicianProfileResponse)
def get_my_profile(current_clinician: Clinician = Depends(get_current_clinician)):
    return current_clinician

@router.patch("/me", response_model=ClinicianProfileResponse)
def update_my_profile(
    payload: ProfileUpdateRequest,
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    updated = False
    if payload.full_name is not None:
        current_clinician.full_name = payload.full_name.strip()
        updated = True
    if payload.push_enabled is not None:
        current_clinician.push_enabled = payload.push_enabled
        updated = True

    if updated:
        _log_audit(db, current_clinician.clinician_id, "PROFILE_UPDATED", "clinicians", current_clinician.clinician_id)
        db.commit()
        db.refresh(current_clinician)

    return current_clinician

@router.delete("/me")
def deactivate_my_account(
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    now = _utcnow()
    current_clinician.status = AccountStatusEnum.deactivated
    current_clinician.deactivated_at = now

    db.query(RefreshToken).filter(
        RefreshToken.clinician_id == current_clinician.clinician_id,
        RefreshToken.revoked_at.is_(None),
    ).update({"revoked_at": now})

    _log_audit(db, current_clinician.clinician_id, "ACCOUNT_DEACTIVATED", "clinicians", current_clinician.clinician_id)
    db.commit()

    return {"message": "Account deactivated successfully."}

@router.post("/feedback", response_model=FeedbackResponse, status_code=status.HTTP_201_CREATED)
async def submit_feedback(
    message: str = Form(..., min_length=5, max_length=2000),
    screenshot: Optional[UploadFile] = File(None),
    db: Session = Depends(get_db),
    storage: ImageStorage = Depends(get_image_storage),
    current_clinician: Clinician = Depends(get_current_clinician),
):
    screenshot_key: Optional[str] = None
    if screenshot is not None:
        raw_bytes = await screenshot.read()
        if raw_bytes:
            screenshot_key = f"feedback/{current_clinician.clinician_id}/{uuid.uuid4().hex}.enc"
            storage.save_encrypted(screenshot_key, raw_bytes)

    report = FeedbackReport(
        clinician_id=current_clinician.clinician_id,
        message=message.strip(),
        screenshot_key=screenshot_key,
    )
    db.add(report)
    db.flush()

    _log_audit(db, current_clinician.clinician_id, "FEEDBACK_SUBMITTED", "feedback_reports", report.report_id)
    db.commit()
    db.refresh(report)

    return FeedbackResponse(
        report_id=report.report_id,
        message=report.message,
        has_screenshot=bool(report.screenshot_key),
        created_at=report.created_at,
    )
