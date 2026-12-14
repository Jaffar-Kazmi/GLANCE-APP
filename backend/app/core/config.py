from typing import Optional
from pydantic_settings import BaseSettings, SettingsConfigDict

class Settings(BaseSettings):
    ENV: str = "dev"
    PROJECT_NAME: str = "GLANCE API"
    DATABASE_URL: str
    REDIS_URL: str = "redis://redis:6379/0"
    JWT_SECRET_KEY: str
    JWT_ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 15
    REFRESH_TOKEN_EXPIRE_DAYS: int = 7
    AES_ENCRYPTION_KEY: str
    GOOGLE_CLIENT_ID: Optional[str] = None
    FIREBASE_CREDENTIALS_PATH: Optional[str] = None
    VALIDATOR_MODEL_DIR: Optional[str] = None
    VALIDATOR_CONFIDENCE_THRESHOLD: Optional[float] = None
    GPU_INFERENCE_URL: Optional[str] = None
    CPU_INFERENCE_URL: Optional[str] = None
    INFERENCE_TIMEOUT_SECONDS: float = 5.0
    SMTP_HOST: str = "smtp.gmail.com"
    SMTP_PORT: int = 587
    SMTP_USER: Optional[str] = None
    SMTP_PASSWORD: Optional[str] = None
    SMTP_FROM: Optional[str] = None
    STORAGE_BACKEND: str = "local"
    LOCAL_STORAGE_PATH: str = "/app/local_storage"

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

settings = Settings()
