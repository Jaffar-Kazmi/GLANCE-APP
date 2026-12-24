from typing import Optional
from pydantic_settings import BaseSettings, SettingsConfigDict

class Settings(BaseSettings):
    ENV: str = "dev"
    PROJECT_NAME: str = "GLANCE API"
    DATABASE_URL: str
    REDIS_URL: str = "redis://redis:6379/0"
    # "celery" = AI jobs go to Redis/Celery (Docker). "inline" = run them inside the
    # API process, no Redis needed (Windows / no-Docker setup).
    TASK_RUNNER: str = "celery"
    # Draft reminders: push once a day when a draft is older than this many hours.
    DRAFT_REMINDER_AFTER_HOURS: int = 24
    # TASK_RUNNER=inline has no Celery beat: run the hourly/daily jobs in the API process.
    INLINE_SCHEDULER_ENABLED: bool = True
    JWT_SECRET_KEY: str
    JWT_ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 15
    REFRESH_TOKEN_EXPIRE_DAYS: int = 7
    AES_ENCRYPTION_KEY: str
    GOOGLE_CLIENT_ID: Optional[str] = None
    # Extra accepted OAuth client IDs (comma-separated): e.g. Web + Android + iOS.
    # The ID token's "aud" must match GOOGLE_CLIENT_ID or one of these.
    GOOGLE_CLIENT_IDS: Optional[str] = None
    # FR-1.4: when true, "Continue with Google" is followed by a 6-digit e-mail
    # code (POST /v1/auth/google answers 202, then /v1/auth/google/verify).
    GOOGLE_LOGIN_REQUIRES_EMAIL_CODE: bool = False

    # E-mail delivery (verification + password reset codes).
    # EMAIL_BACKEND: "smtp" sends through Gmail; "console" prints codes (local dev);
    # "auto" uses SMTP whenever SMTP_PASSWORD is set.
    EMAIL_BACKEND: str = "auto"
    SMTP_HOST: str = "smtp.gmail.com"
    SMTP_PORT: int = 587
    SMTP_USERNAME: str = "glance.health@gmail.com"
    SMTP_PASSWORD: Optional[str] = None  # Gmail App Password, never committed
    SMTP_FROM_EMAIL: str = "glance.health@gmail.com"
    SMTP_FROM_NAME: str = "GLANCE"
    SMTP_TIMEOUT_SECONDS: float = 15.0
    # EMAIL_BACKEND=brevo: send over HTTPS with Brevo's API (for hosts that block
    # SMTP ports, e.g. Render's free tier). Sender = SMTP_FROM_EMAIL, verified in Brevo.
    BREVO_API_KEY: Optional[str] = None
    FIREBASE_CREDENTIALS_PATH: Optional[str] = None
    VALIDATOR_MODEL_DIR: Optional[str] = None
    VALIDATOR_CONFIDENCE_THRESHOLD: Optional[float] = None
    STORAGE_BACKEND: str = "local"
    LOCAL_STORAGE_PATH: str = "/app/local_storage"

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    @property
    def google_audiences(self) -> set[str]:
        ids = {self.GOOGLE_CLIENT_ID} if self.GOOGLE_CLIENT_ID else set()
        if self.GOOGLE_CLIENT_IDS:
            ids.update(x.strip() for x in self.GOOGLE_CLIENT_IDS.split(",") if x.strip())
        return ids

settings = Settings()
