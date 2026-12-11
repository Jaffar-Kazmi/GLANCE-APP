import logging
import smtplib
from abc import ABC, abstractmethod
from email.message import EmailMessage

from app.core.config import settings

logger = logging.getLogger(__name__)


class EmailSender(ABC):
    @abstractmethod
    def send_verification_code(self, to_email: str, code: str, purpose: str) -> None:
        pass


class ConsoleEmailSender(EmailSender):
    """Logs 6-digit codes to backend console during local dev/testing."""
    def send_verification_code(self, to_email: str, code: str, purpose: str) -> None:
        print(f"\n==========================================", flush=True)
        print(f"[GLANCE EMAIL - CONSOLE] To: {to_email}", flush=True)
        print(f"[GLANCE EMAIL - CONSOLE] Purpose: {purpose}", flush=True)
        print(f"[GLANCE EMAIL - CONSOLE] 6-Digit Code: {code} (Valid for 10 mins)", flush=True)
        print(f"==========================================\n", flush=True)


class SmtpEmailSender(EmailSender):
    """Sends 6-digit OTP verification & password-reset emails via Gmail SMTP."""
    def send_verification_code(self, to_email: str, code: str, purpose: str) -> None:
        subject_map = {
            "signup": "GLANCE — Verify Your Clinician Account",
            "password_reset": "GLANCE — Password Reset Verification Code",
            "google_login": "GLANCE — Account Verification Code",
        }
        subject = subject_map.get(purpose, "GLANCE — Verification Code")

        msg = EmailMessage()
        msg["Subject"] = subject
        msg["From"] = settings.SMTP_FROM or settings.SMTP_USER
        msg["To"] = to_email
        msg.set_content(
            f"Hello,\n\n"
            f"Your 6-digit GLANCE verification code ({purpose.replace('_', ' ')}) is:\n\n"
            f"    {code}\n\n"
            f"This code will expire in 10 minutes. If you did not request this code, please ignore this email.\n\n"
            f"— GLANCE Clinical Screening Platform"
        )

        with smtplib.SMTP(settings.SMTP_HOST, settings.SMTP_PORT, timeout=15) as server:
            server.starttls()
            server.login(settings.SMTP_USER, settings.SMTP_PASSWORD)
            server.send_message(msg)

        logger.info(f"Sent {purpose} OTP email via SMTP to {to_email}")


def get_email_sender() -> EmailSender:
    if settings.SMTP_USER and settings.SMTP_PASSWORD:
        return SmtpEmailSender()
    return ConsoleEmailSender()
