"""Gmail SMTP sender for codes from glance.health@gmail.com."""
import smtplib

import pytest

from app.core.config import settings
from app.services import email_sender as es


class FakeSMTP:
    instances = []

    def __init__(self, host, port, timeout=None, context=None):
        self.host, self.port, self.calls, self.sent = host, port, [], []
        FakeSMTP.instances.append(self)

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False

    def ehlo(self):
        self.calls.append("ehlo")

    def starttls(self, context=None):
        self.calls.append("starttls")

    def login(self, user, pw):
        if pw == "bad":
            raise smtplib.SMTPAuthenticationError(535, b"bad credentials")
        self.calls.append(("login", user))

    def send_message(self, msg):
        self.sent.append(msg)


@pytest.fixture()
def smtp(monkeypatch):
    FakeSMTP.instances = []
    monkeypatch.setattr(es.smtplib, "SMTP", FakeSMTP)
    monkeypatch.setattr(es.smtplib, "SMTP_SSL", FakeSMTP)
    monkeypatch.setattr(settings, "SMTP_PASSWORD", "app-password")
    return FakeSMTP


def test_sends_from_glance_address_with_starttls(smtp):
    es.SmtpEmailSender().send_verification_code("doc@example.com", "123456", "password_reset")
    s = smtp.instances[0]
    assert (s.host, s.port) == ("smtp.gmail.com", 587)
    assert "starttls" in s.calls and ("login", "glance.health@gmail.com") in s.calls
    msg = s.sent[0]
    assert "glance.health@gmail.com" in msg["From"] and msg["To"] == "doc@example.com"
    assert "reset" in msg["Subject"].lower()
    assert "123456" in msg.get_body(("plain",)).get_content()
    assert "10 minutes" in msg.get_body(("plain",)).get_content()


def test_auth_failure_becomes_delivery_error(smtp, monkeypatch):
    monkeypatch.setattr(settings, "SMTP_PASSWORD", "bad")
    with pytest.raises(es.EmailDeliveryError):
        es.SmtpEmailSender().send_verification_code("doc@example.com", "123456", "signup")


def test_missing_password_is_a_delivery_error(monkeypatch):
    monkeypatch.setattr(settings, "SMTP_PASSWORD", None)
    with pytest.raises(es.EmailDeliveryError):
        es.SmtpEmailSender().send_verification_code("doc@example.com", "123456", "signup")


@pytest.mark.parametrize("backend,password,expected", [
    ("auto", None, es.ConsoleEmailSender),
    ("auto", "pw", es.SmtpEmailSender),
    ("console", "pw", es.ConsoleEmailSender),
    ("smtp", None, es.SmtpEmailSender),
])
def test_backend_selection(monkeypatch, backend, password, expected):
    monkeypatch.setattr(settings, "EMAIL_BACKEND", backend)
    monkeypatch.setattr(settings, "SMTP_PASSWORD", password)
    assert isinstance(es.get_email_sender(), expected)


@pytest.mark.parametrize("purpose", ["signup", "google_login", "password_reset"])
def test_every_purpose_has_copy(purpose):
    subject, text, html = es.render_code_email(purpose, "654321")
    assert "GLANCE" in subject and "654321" in text and "654321" in html
