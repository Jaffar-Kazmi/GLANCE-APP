import re
from typing import Optional
from uuid import UUID
from datetime import datetime
from pydantic import BaseModel, EmailStr, Field, field_validator

def _check_strong_password(v: str) -> str:
    if not re.search(r"[A-Z]", v):
        raise ValueError("Password must contain at least one uppercase letter.")
    if not re.search(r"[a-z]", v):
        raise ValueError("Password must contain at least one lowercase letter.")
    if not re.search(r"\d", v):
        raise ValueError("Password must contain at least one number.")
    if not re.search(r"[!@#$%^&*(),.?\":{}|<>]", v):
        raise ValueError("Password must contain at least one special character.")
    return v

class SignupRequest(BaseModel):
    full_name: str = Field(..., min_length=2, max_length=120)
    email: EmailStr
    password: str = Field(..., min_length=8, max_length=128)

    @field_validator("password")
    @classmethod
    def validate_strong_password(cls, v: str) -> str:
        return _check_strong_password(v)

class VerifyEmailRequest(BaseModel):
    email: EmailStr
    code: str = Field(..., min_length=6, max_length=6, pattern=r"^\d{6}$")

class ResendCodeRequest(BaseModel):
    email: EmailStr

class LoginRequest(BaseModel):
    email: EmailStr
    password: str
    device_name: str | None = "Flutter Mobile App"

class GoogleAuthRequest(BaseModel):
    id_token: str = Field(..., min_length=10)
    device_name: str | None = "Flutter Mobile App"

class GoogleVerifyRequest(BaseModel):
    email: EmailStr
    code: str = Field(..., min_length=6, max_length=6, pattern=r"^\d{6}$")
    device_name: str | None = "Flutter Mobile App"

class GoogleResendRequest(BaseModel):
    email: EmailStr

class ForgotPasswordRequest(BaseModel):
    email: EmailStr

class ResetPasswordRequest(BaseModel):
    email: EmailStr
    code: str = Field(..., min_length=6, max_length=6, pattern=r"^\d{6}$")
    new_password: str = Field(..., min_length=8, max_length=128)

    @field_validator("new_password")
    @classmethod
    def validate_strong_password(cls, v: str) -> str:
        return _check_strong_password(v)

class ChangePasswordRequest(BaseModel):
    current_password: str
    new_password: str = Field(..., min_length=8, max_length=128)

    @field_validator("new_password")
    @classmethod
    def validate_strong_password(cls, v: str) -> str:
        return _check_strong_password(v)

class ProfileUpdateRequest(BaseModel):
    full_name: Optional[str] = Field(None, min_length=2, max_length=120)
    phone: Optional[str] = Field(None, max_length=30)
    designation: Optional[str] = Field(None, max_length=120)
    institution: Optional[str] = Field(None, max_length=160)
    push_enabled: Optional[bool] = None            # FR-1.18: assessment completion alerts
    draft_reminders_enabled: Optional[bool] = None # FR-1.18: draft reminders

class DeleteAccountRequest(BaseModel):
    password: Optional[str] = None

class FeedbackResponse(BaseModel):
    report_id: UUID
    message: str
    has_screenshot: bool
    created_at: datetime

class RefreshRequest(BaseModel):
    refresh_token: str

class LogoutRequest(BaseModel):
    refresh_token: str

class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in_seconds: int

class ClinicianProfileResponse(BaseModel):
    clinician_id: UUID
    full_name: str
    email: EmailStr
    email_verified: bool
    phone: Optional[str] = None
    designation: Optional[str] = None
    institution: Optional[str] = None
    push_enabled: bool
    draft_reminders_enabled: bool = True
    has_password: bool = True
    status: str = "active"
    created_at: datetime

    class Config:
        from_attributes = True
