import secrets
import uuid
from datetime import datetime, timedelta, timezone
from typing import Optional
import httpx
from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile, status
from fastapi.responses import JSONResponse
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
from app.services.email_sender import (
    get_email_sender,
    EmailSender,
    EmailDeliveryError,
    CODE_TTL_MINUTES,
    send_notice_safely,
)
from app.storage.image_storage import get_image_storage, ImageStorage
from app.api.v1.schemas_auth import (
    SignupRequest,
    VerifyEmailRequest,
    ResendCodeRequest,
    LoginRequest,
    GoogleAuthRequest,
    GoogleVerifyRequest,
    GoogleResendRequest,
    ForgotPasswordRequest,
    ResetPasswordRequest,
    ChangePasswordRequest,
    ProfileUpdateRequest,
    DeleteAccountRequest,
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

RESEND_COOLDOWN_SECONDS = 60
MAX_CODE_ATTEMPTS = 5

def _issue_6_digit_code(db: Session, clinician: Clinician, purpose: CodePurposeEnum, email_sender: EmailSender):
    """Creates a new 10-minute code (older unused codes of the same purpose stop working) and e-mails it.

    If the e-mail cannot be sent, the transaction is rolled back and the client gets 503,
    so no code exists that the clinician never received.
    """
    now = _utcnow()
    # A new code replaces the previous one (FR-1.12 resend): retire unused older codes.
    db.query(VerificationCode).filter(
        VerificationCode.clinician_id == clinician.clinician_id,
        VerificationCode.purpose == purpose,
        VerificationCode.used_at.is_(None),
    ).update({"used_at": now}, synchronize_session=False)

    raw_code = f"{secrets.randbelow(1000000):06d}"
    vc = VerificationCode(
        clinician_id=clinician.clinician_id,
        purpose=purpose,
        code_hash=hash_token_or_code(raw_code),
        expires_at=now + timedelta(minutes=CODE_TTL_MINUTES),
    )
    db.add(vc)
    db.flush()
    try:
        email_sender.send_verification_code(clinician.email, raw_code, purpose.value)
    except EmailDeliveryError:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="We could not send the e-mail right now. Please try again in a few minutes.",
        )

def _latest_code(db: Session, clinician: Clinician, purpose: CodePurposeEnum) -> Optional[VerificationCode]:
    return (
        db.query(VerificationCode)
        .filter(
            VerificationCode.clinician_id == clinician.clinician_id,
            VerificationCode.purpose == purpose,
        )
        .order_by(VerificationCode.expires_at.desc())
        .first()
    )

def _enforce_resend_cooldown(db: Session, clinician: Clinician, purpose: CodePurposeEnum, what: str = "code"):
    """FR-1.12: a new code can be requested only 60 seconds after the previous one."""
    latest_vc = _latest_code(db, clinician, purpose)
    if latest_vc:
        issued_at = _as_aware(latest_vc.expires_at) - timedelta(minutes=CODE_TTL_MINUTES)
        elapsed = (_utcnow() - issued_at).total_seconds()
        if elapsed < RESEND_COOLDOWN_SECONDS:
            remaining = int(RESEND_COOLDOWN_SECONDS - elapsed) + 1
            raise HTTPException(
                status_code=429,
                detail=f"Please wait {remaining} seconds before requesting a new {what}.",
                headers={"Retry-After": str(remaining)},
            )

def _as_aware(dt: datetime) -> datetime:
    """SQLite (tests) returns naive datetimes; PostgreSQL returns aware ones. Treat naive as UTC."""
    return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)

def _check_code(db: Session, clinician: Clinician, purpose: CodePurposeEnum, code: str, label: str) -> VerificationCode:
    """Returns the pending code row when [code] matches it, without consuming it.

    Rules (FR-1.3, FR-1.11): 10-minute expiry, single use, 5 wrong attempts burn the code.
    """
    vc = (
        db.query(VerificationCode)
        .filter(
            VerificationCode.clinician_id == clinician.clinician_id,
            VerificationCode.purpose == purpose,
            VerificationCode.used_at.is_(None),
        )
        .order_by(VerificationCode.expires_at.desc())
        .first()
    )

    if not vc or _as_aware(vc.expires_at) < _utcnow():
        raise HTTPException(status_code=400, detail=f"{label} expired or invalid. Request a new code.")

    if vc.attempts >= MAX_CODE_ATTEMPTS:
        raise HTTPException(status_code=429, detail="Too many invalid attempts. Request a new code.")

    if vc.code_hash != hash_token_or_code(code):
        vc.attempts += 1
        db.commit()
        raise HTTPException(status_code=400, detail=f"Incorrect 6-digit {label.lower()}.")

    return vc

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
    if data.get("iss") not in ("accounts.google.com", "https://accounts.google.com"):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired Google ID token.",
        )

    audiences = settings.google_audiences
    if audiences and data.get("aud") not in audiences:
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
def verify_email(
    payload: VerifyEmailRequest,
    db: Session = Depends(get_db),
    email_sender: EmailSender = Depends(get_email_sender),
):
    clinician = db.query(Clinician).filter(Clinician.email == payload.email.lower()).first()
    if not clinician:
        raise HTTPException(status_code=404, detail="Account not found.")

    vc = _check_code(db, clinician, CodePurposeEnum.signup, payload.code, "Verification code")
    vc.used_at = _utcnow()
    clinician.email_verified = True
    _log_audit(db, clinician.clinician_id, "EMAIL_VERIFIED", "clinicians", clinician.clinician_id)
    db.commit()
    send_notice_safely(email_sender, clinician.email, "account_confirmed", clinician.full_name)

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

    if clinician.email_verified:
        raise HTTPException(status_code=400, detail="Email is already verified. Please log in.")

    _enforce_resend_cooldown(db, clinician, CodePurposeEnum.signup)
    _issue_6_digit_code(db, clinician, CodePurposeEnum.signup, email_sender)
    db.commit()
    return {"message": "A new 6-digit verification code has been sent."}

@router.post("/auth/login", response_model=TokenResponse)
def login(payload: LoginRequest, db: Session = Depends(get_db)):
    clinician = db.query(Clinician).filter(Clinician.email == payload.email.lower()).first()
    if not clinician or not clinician.password_hash:
        raise HTTPException(status_code=401, detail="Invalid email or password.")

    if clinician.locked_until and _as_aware(clinician.locked_until) > _utcnow():
        remaining = int((_as_aware(clinician.locked_until) - _utcnow()).total_seconds()) + 1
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
    _reactivate_if_deactivated(clinician)

    tokens = _issue_session_tokens(db, clinician, payload.device_name)
    _log_audit(db, clinician.clinician_id, "CLINICIAN_LOGIN", "clinicians", clinician.clinician_id)
    db.commit()
    return tokens

def _reactivate_if_deactivated(clinician: Clinician):
    """FR-1.20: signing in during the 30-day window cancels the deletion request."""
    if clinician.status == AccountStatusEnum.deactivated:
        clinician.status = AccountStatusEnum.active
        clinician.deactivated_at = None

@router.post(
    "/auth/google",
    response_model=TokenResponse,
    responses={202: {"description": "6-digit code e-mailed; finish with POST /v1/auth/google/verify"}},
)
def google_sign_in(
    payload: GoogleAuthRequest,
    db: Session = Depends(get_db),
    email_sender: EmailSender = Depends(get_email_sender),
):
    """Continue with Google (FR-1.1, FR-1.4): sign-up and login in one call.

    200 + tokens: signed in. 202 {status: "verification_required", email}: only when
    GOOGLE_LOGIN_REQUIRES_EMAIL_CODE is on; a 6-digit code was e-mailed.
    """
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
        audit_action = "CLINICIAN_GOOGLE_LOGIN"
    else:
        clinician = Clinician(
            full_name=full_name,
            email=email,
            # Google already proved the address; with the e-mail code step on, the
            # account is only marked verified once the code is entered.
            email_verified=not settings.GOOGLE_LOGIN_REQUIRES_EMAIL_CODE,
            password_hash=None,
            google_id=google_sub,
        )
        db.add(clinician)
        db.flush()
        audit_action = "CLINICIAN_GOOGLE_SIGNUP"

    if settings.GOOGLE_LOGIN_REQUIRES_EMAIL_CODE:
        _issue_6_digit_code(db, clinician, CodePurposeEnum.google_login, email_sender)
        _log_audit(db, clinician.clinician_id, "GOOGLE_LOGIN_CODE_SENT", "clinicians", clinician.clinician_id)
        db.commit()
        return JSONResponse(
            status_code=status.HTTP_202_ACCEPTED,
            content={
                "status": "verification_required",
                "email": clinician.email,
                "message": "A 6-digit code was sent to your e-mail.",
            },
        )

    clinician.email_verified = True
    clinician.failed_attempts = 0
    clinician.locked_until = None
    _reactivate_if_deactivated(clinician)

    tokens = _issue_session_tokens(db, clinician, payload.device_name)
    _log_audit(db, clinician.clinician_id, audit_action, "clinicians", clinician.clinician_id)
    db.commit()
    return tokens

def _pending_google_clinician(db: Session, email: str) -> Clinician:
    clinician = (
        db.query(Clinician)
        .filter(Clinician.email == email.lower(), Clinician.google_id.isnot(None))
        .first()
    )
    if not clinician:
        raise HTTPException(status_code=404, detail="No pending Google sign-in for this e-mail. Start again with Google.")
    return clinician

@router.post("/auth/google/verify", response_model=TokenResponse)
def google_verify(payload: GoogleVerifyRequest, db: Session = Depends(get_db)):
    """Second step of Google sign-in when the e-mail code is required (FR-1.4)."""
    clinician = _pending_google_clinician(db, payload.email)
    vc = _check_code(db, clinician, CodePurposeEnum.google_login, payload.code, "Verification code")
    vc.used_at = _utcnow()
    clinician.email_verified = True
    clinician.failed_attempts = 0
    clinician.locked_until = None
    _reactivate_if_deactivated(clinician)

    tokens = _issue_session_tokens(db, clinician, payload.device_name)
    _log_audit(db, clinician.clinician_id, "CLINICIAN_GOOGLE_LOGIN", "clinicians", clinician.clinician_id)
    db.commit()
    return tokens

@router.post("/auth/google/resend")
def google_resend(
    payload: GoogleResendRequest,
    db: Session = Depends(get_db),
    email_sender: EmailSender = Depends(get_email_sender),
):
    clinician = _pending_google_clinician(db, payload.email)
    if not _latest_code(db, clinician, CodePurposeEnum.google_login):
        raise HTTPException(status_code=404, detail="No pending Google sign-in for this e-mail. Start again with Google.")
    _enforce_resend_cooldown(db, clinician, CodePurposeEnum.google_login)
    _issue_6_digit_code(db, clinician, CodePurposeEnum.google_login, email_sender)
    db.commit()
    return {"message": "A new 6-digit verification code has been sent."}

@router.post("/auth/forgot-password")
def forgot_password(
    payload: ForgotPasswordRequest,
    db: Session = Depends(get_db),
    email_sender: EmailSender = Depends(get_email_sender),
):
    clinician = db.query(Clinician).filter(Clinician.email == payload.email.lower()).first()
    if clinician:
        _enforce_resend_cooldown(db, clinician, CodePurposeEnum.password_reset, "reset code")
        _issue_6_digit_code(db, clinician, CodePurposeEnum.password_reset, email_sender)
        _log_audit(db, clinician.clinician_id, "PASSWORD_RESET_REQUESTED", "clinicians", clinician.clinician_id)
        db.commit()

    return {"message": "If an account exists with this email, a 6-digit password reset code has been sent."}

@router.post("/auth/reset-password")
def reset_password(
    payload: ResetPasswordRequest,
    db: Session = Depends(get_db),
    email_sender: EmailSender = Depends(get_email_sender),
):
    clinician = db.query(Clinician).filter(Clinician.email == payload.email.lower()).first()
    if not clinician:
        raise HTTPException(status_code=400, detail="Invalid or expired password reset code.")

    vc = _check_code(db, clinician, CodePurposeEnum.password_reset, payload.code, "Password reset code")

    # FR-1.14: the new password must differ from the old one. The code stays valid so
    # the clinician can pick another password without requesting a new code.
    if clinician.password_hash and verify_password(payload.new_password, clinician.password_hash):
        raise HTTPException(
            status_code=400,
            detail={"code": "same_password", "message": "New password must be different from your old password."},
        )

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
    send_notice_safely(email_sender, clinician.email, "password_changed", clinician.full_name)

    return {"message": "Password reset successfully. Please log in with your new password."}

@router.post("/auth/change-password")
def change_password(
    payload: ChangePasswordRequest,
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
    email_sender: EmailSender = Depends(get_email_sender),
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
    send_notice_safely(email_sender, current_clinician.email, "password_changed", current_clinician.full_name)

    return {"message": "Password changed successfully. Please log in again with your new password."}

@router.post("/auth/refresh", response_model=TokenResponse)
def refresh_session(payload: RefreshRequest, db: Session = Depends(get_db)):
    token_hash = hash_token_or_code(payload.refresh_token)
    rt = db.query(RefreshToken).filter(RefreshToken.token_hash == token_hash).first()
    if rt and rt.clinician.status != AccountStatusEnum.active:
        rt = None

    if not rt or rt.revoked_at is not None or _as_aware(rt.expires_at) < _utcnow():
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
    for field in ("phone", "designation", "institution"):
        value = getattr(payload, field)
        if value is not None:
            setattr(current_clinician, field, value.strip() or None)
            updated = True
    if payload.push_enabled is not None:
        current_clinician.push_enabled = payload.push_enabled
        updated = True
    if payload.draft_reminders_enabled is not None:
        current_clinician.draft_reminders_enabled = payload.draft_reminders_enabled
        updated = True

    if updated:
        _log_audit(db, current_clinician.clinician_id, "PROFILE_UPDATED", "clinicians", current_clinician.clinician_id)
        db.commit()
        db.refresh(current_clinician)

    return current_clinician

@router.delete("/me")
def deactivate_my_account(
    payload: Optional[DeleteAccountRequest] = None,
    db: Session = Depends(get_db),
    current_clinician: Clinician = Depends(get_current_clinician),
    email_sender: EmailSender = Depends(get_email_sender),
):
    """FR-1.19/1.20: deactivate now; the worker purges after 30 days without a login.

    Accounts with a password must confirm it (body {"password": "..."}); Google-only
    accounts have none to confirm.
    """
    if current_clinician.password_hash:
        if not payload or not payload.password or not verify_password(payload.password, current_clinician.password_hash):
            raise HTTPException(status_code=400, detail="Incorrect password.")

    now = _utcnow()
    current_clinician.status = AccountStatusEnum.deactivated
    current_clinician.deactivated_at = now

    db.query(RefreshToken).filter(
        RefreshToken.clinician_id == current_clinician.clinician_id,
        RefreshToken.revoked_at.is_(None),
    ).update({"revoked_at": now})

    _log_audit(db, current_clinician.clinician_id, "ACCOUNT_DEACTIVATED", "clinicians", current_clinician.clinician_id)
    db.commit()
    send_notice_safely(email_sender, current_clinician.email, "account_deactivated", current_clinician.full_name)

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
