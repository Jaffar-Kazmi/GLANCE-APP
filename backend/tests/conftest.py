"""Shared fixtures: an in-process API on SQLite with fake e-mail, storage, validator and Google.

Environment variables are set before any `app.*` import because app.core.config
reads them at import time.
"""
import base64
import os
import sys
import tempfile
from pathlib import Path

_TMP = Path(tempfile.mkdtemp(prefix="glance-tests-"))
os.environ.setdefault("DATABASE_URL", f"sqlite:///{_TMP / 'test.db'}")
os.environ.setdefault("JWT_SECRET_KEY", "test-secret-key-not-for-production")
os.environ.setdefault("AES_ENCRYPTION_KEY", base64.b64encode(b"k" * 32).decode())
os.environ.setdefault("LOCAL_STORAGE_PATH", str(_TMP / "storage"))
os.environ.setdefault("EMAIL_BACKEND", "console")
os.environ.setdefault("GOOGLE_CLIENT_ID", "web-client.apps.googleusercontent.com")
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from dataclasses import dataclass, field  # noqa: E402
from typing import Dict, List, Optional  # noqa: E402

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
from sqlalchemy import create_engine  # noqa: E402
from sqlalchemy.orm import sessionmaker  # noqa: E402

from app.core.config import settings  # noqa: E402
from app.db.session import Base, get_db  # noqa: E402
from app.main import app  # noqa: E402
from app.services.email_sender import EmailSender, EmailDeliveryError, get_email_sender  # noqa: E402
from app.services.input_validator import ValidationResult, get_input_validator  # noqa: E402
from app.storage.image_storage import LocalEncryptedImageStorage, get_image_storage  # noqa: E402

STRONG_PW = "Str0ng!Pass"
JPEG = b"\xff\xd8\xff\xe0" + b"fake-jpeg-bytes" * 10


class CapturingEmailSender(EmailSender):
    def __init__(self):
        self.sent: List[dict] = []
        self.notices: List[dict] = []
        self.fail = False

    def send_verification_code(self, to_email, code, purpose):
        if self.fail:
            raise EmailDeliveryError("smtp down")
        self.sent.append({"to": to_email, "code": code, "purpose": purpose})

    def send_notice(self, to_email, kind, name=None):
        if self.fail:
            raise EmailDeliveryError("smtp down")
        self.notices.append({"to": to_email, "kind": kind, "name": name})

    def last_code(self, to_email: Optional[str] = None, purpose: Optional[str] = None) -> str:
        for m in reversed(self.sent):
            if (to_email is None or m["to"] == to_email) and (purpose is None or m["purpose"] == purpose):
                return m["code"]
        raise AssertionError("no e-mail sent")


@dataclass
class FakeValidator:
    """Answers like the ONNX validator. `detected` maps expected surface -> model class it 'sees'."""
    detected: Dict[str, str] = field(default_factory=dict)
    confidence: float = 0.95
    threshold: float = 0.75
    calls: int = 0

    def validate(self, raw_bytes: bytes, expected_surface: str) -> ValidationResult:
        self.calls += 1
        if raw_bytes.startswith(b"not-an-image"):
            raise ValueError("Uploaded file is not a valid image.")
        detected = self.detected.get(expected_surface, expected_surface)
        conf = self.confidence
        if detected == "other":
            ok, reason = False, "This photo does not look like a clinical surface. Please retake it."
        elif detected != expected_surface:
            ok, reason = False, f"Expected {expected_surface} but detected {detected}. Please recapture."
        elif conf < self.threshold:
            ok, reason = False, f"Low confidence ({conf:.2f} < {self.threshold:.2f}). Please recapture."
        else:
            ok, reason = True, "Image accepted."
        return ValidationResult(
            is_valid=ok, expected_surface=expected_surface, detected_surface=detected,
            detected_model_class=detected, confidence=conf, threshold=self.threshold,
            probabilities={detected: conf}, reason=reason,
        )


@pytest.fixture()
def db_session_factory():
    engine = create_engine(settings.DATABASE_URL.replace("test.db", f"test-{os.getpid()}.db"),
                           connect_args={"check_same_thread": False})
    Base.metadata.drop_all(engine)
    Base.metadata.create_all(engine)
    factory = sessionmaker(bind=engine, autoflush=False, autocommit=False)
    yield factory
    Base.metadata.drop_all(engine)
    engine.dispose()


@pytest.fixture()
def mailer():
    return CapturingEmailSender()


@pytest.fixture()
def validator():
    return FakeValidator()


@pytest.fixture()
def storage(tmp_path):
    return LocalEncryptedImageStorage(base_dir=str(tmp_path / "enc"))


@pytest.fixture()
def client(db_session_factory, mailer, validator, storage, monkeypatch):
    def _db():
        db = db_session_factory()
        try:
            yield db
        finally:
            db.close()

    app.dependency_overrides[get_db] = _db
    app.dependency_overrides[get_email_sender] = lambda: mailer
    app.dependency_overrides[get_input_validator] = lambda: validator
    app.dependency_overrides[get_image_storage] = lambda: storage

    # The AI job runs on Celery in production; tests only check that it is dispatched.
    from app.api.v1 import screening

    class _Job:
        id = "job-test"

    dispatched = []
    monkeypatch.setattr(screening.run_ai_screening_task, "delay", lambda aid: dispatched.append(aid) or _Job())
    with TestClient(app) as c:
        c.dispatched = dispatched
        yield c
    app.dependency_overrides.clear()


# ---------------------------------------------------------------- helpers
def signup_and_verify(client, mailer, email="doc@example.com", password=STRONG_PW, name="Dr Test"):
    r = client.post("/v1/auth/signup", json={"full_name": name, "email": email, "password": password})
    assert r.status_code == 201, r.text
    code = mailer.last_code(email.lower(), "signup")
    r = client.post("/v1/auth/verify-email", json={"email": email, "code": code})
    assert r.status_code == 200, r.text


def login(client, email="doc@example.com", password=STRONG_PW) -> dict:
    r = client.post("/v1/auth/login", json={"email": email, "password": password})
    assert r.status_code == 200, r.text
    return r.json()


def auth_headers(tokens: dict) -> dict:
    return {"Authorization": f"Bearer {tokens['access_token']}"}


@pytest.fixture()
def user(client, mailer):
    signup_and_verify(client, mailer)
    tokens = login(client)
    return {"email": "doc@example.com", "tokens": tokens, "headers": auth_headers(tokens)}


def age_codes(db_session_factory, seconds: int):
    """Moves every verification code `seconds` into the past (to test cooldowns / expiry)."""
    from datetime import timedelta
    from app.db.models import VerificationCode
    db = db_session_factory()
    for vc in db.query(VerificationCode).all():
        vc.expires_at = vc.expires_at - timedelta(seconds=seconds)
    db.commit()
    db.close()
