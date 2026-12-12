"""Delivery of 6-digit e-mail codes (sign-up verification, Google sign-in, password reset)
and confirmation e-mails (welcome, password changed, account deactivated).

Production sends through Gmail SMTP from glance.health@gmail.com. Gmail needs an
App Password (Google Account > Security > 2-Step Verification > App passwords)
in SMTP_PASSWORD. Local development without a password prints codes to the console.
"""
import logging
import smtplib
import ssl
from abc import ABC, abstractmethod
from email.message import EmailMessage
from email.utils import formataddr

from app.core.config import settings

logger = logging.getLogger(__name__)

CODE_TTL_MINUTES = 10

# purpose (CodePurposeEnum value) -> (subject, what the code is for)
_PURPOSE_COPY = {
    "signup": ("Your GLANCE verification code", "verify your GLANCE e-mail address"),
    "google_login": ("Your GLANCE sign-in code", "finish signing in to GLANCE with Google"),
    "password_reset": ("Your GLANCE password reset code", "reset your GLANCE password"),
}


class EmailDeliveryError(RuntimeError):
    """The mail server refused the message or could not be reached."""


def render_code_email(purpose: str, code: str) -> tuple[str, str, str]:
    """Returns (subject, plain text, html) for a 6-digit code e-mail."""
    subject, action = _PURPOSE_COPY.get(purpose, ("Your GLANCE code", "continue in GLANCE"))
    text = (
        f"Your code to {action} is: {code}\n\n"
        f"It expires in {CODE_TTL_MINUTES} minutes. If you did not request it, ignore this e-mail; "
        "your account is unchanged.\n\n- GLANCE"
    )
    html = f"""<div style="font-family:Arial,sans-serif;max-width:480px;margin:auto">
  <h2 style="color:#0F4C81">GLANCE</h2>
  <p>Use this code to {action}:</p>
  <p style="font-size:32px;font-weight:bold;letter-spacing:8px">{code}</p>
  <p>It expires in <b>{CODE_TTL_MINUTES} minutes</b>.</p>
  <p style="color:#666;font-size:12px">If you did not request this, ignore this e-mail; your account is unchanged.</p>
</div>"""
    return subject, text, html


# kind -> (subject, headline, body paragraph)
_NOTICE_COPY = {
    "account_confirmed": (
        "Welcome to GLANCE - your account is confirmed",
        "Your account is ready",
        "Your e-mail address is confirmed and your GLANCE account is active. You can now sign in and start screening.",
    ),
    "password_changed": (
        "Your GLANCE password was changed",
        "Password changed",
        "The password for your GLANCE account was just changed, and you were signed out on your other devices. "
        "If this wasn't you, reset your password right away from the GLANCE sign-in screen.",
    ),
    "account_deactivated": (
        "Your GLANCE account was deactivated",
        "Account deactivated",
        "Your GLANCE account has been deactivated. If you sign in again within 30 days it will be restored. "
        "After 30 days your account and its screenings are permanently deleted.",
    ),
}


def render_notice_email(kind: str, name: str | None = None) -> tuple[str, str, str]:
    """Returns (subject, plain text, html) for a confirmation e-mail (no code)."""
    subject, headline, body = _NOTICE_COPY[kind]
    greeting = f"Hi {name}," if name else "Hi,"
    text = f"{greeting}\n\n{body}\n\n- GLANCE"
    html = f"""<div style="font-family:Arial,sans-serif;max-width:480px;margin:auto">
  <h2 style="color:#0F4C81">GLANCE</h2>
  <h3>{headline}</h3>
  <p>{greeting}</p>
  <p>{body}</p>
  <p style="color:#666;font-size:12px">This is an automatic message from GLANCE.</p>
</div>"""
    return subject, text, html


class EmailSender(ABC):
    @abstractmethod
    def send_verification_code(self, to_email: str, code: str, purpose: str) -> None:
        """Raises EmailDeliveryError when the code could not be delivered."""

    def send_notice(self, to_email: str, kind: str, name: str | None = None) -> None:
        """Confirmation e-mail (welcome, password changed, ...). Raises EmailDeliveryError."""
        subject, text, html = render_notice_email(kind, name)
        self.deliver(to_email, subject, text, html)

    def deliver(self, to_email: str, subject: str, text: str, html: str) -> None:
        raise EmailDeliveryError(f"{type(self).__name__} cannot send notices.")


def send_notice_safely(sender: EmailSender, to_email: str, kind: str, name: str | None = None) -> bool:
    """Best effort: a confirmation e-mail must never fail the request that triggered it."""
    try:
        sender.send_notice(to_email, kind, name)
        return True
    except Exception:
        logger.exception("Sending the %s e-mail failed", kind)
        return False


class ConsoleEmailSender(EmailSender):
    """Logs 6-digit codes to backend console during local dev/testing."""
    def send_verification_code(self, to_email: str, code: str, purpose: str) -> None:
        print(f"\n==========================================")
        print(f"[GLANCE EMAIL] To: {to_email}")
        print(f"[GLANCE EMAIL] Purpose: {purpose}")
        print(f"[GLANCE EMAIL] 6-Digit Code: {code} (Valid for {CODE_TTL_MINUTES} mins)")
        print(f"==========================================\n", flush=True)

    def deliver(self, to_email: str, subject: str, text: str, html: str) -> None:
        print(f"\n[GLANCE EMAIL] To: {to_email}\n[GLANCE EMAIL] Subject: {subject}\n{text}\n", flush=True)


class SmtpEmailSender(EmailSender):
    """Sends from glance.health@gmail.com through Gmail SMTP (STARTTLS on 587, SSL on 465)."""

    def __init__(self, cfg=settings):
        self.cfg = cfg

    def build_message(self, to_email: str, code: str, purpose: str) -> EmailMessage:
        subject, text, html = render_code_email(purpose, code)
        return self._message(to_email, subject, text, html)

    def _message(self, to_email: str, subject: str, text: str, html: str) -> EmailMessage:
        msg = EmailMessage()
        msg["From"] = formataddr((self.cfg.SMTP_FROM_NAME, self.cfg.SMTP_FROM_EMAIL))
        msg["To"] = to_email
        msg["Subject"] = subject
        msg.set_content(text)
        msg.add_alternative(html, subtype="html")
        return msg

    def send_verification_code(self, to_email: str, code: str, purpose: str) -> None:
        self._send(self.build_message(to_email, code, purpose), purpose)

    def deliver(self, to_email: str, subject: str, text: str, html: str) -> None:
        self._send(self._message(to_email, subject, text, html), "notice")

    def _send(self, msg: EmailMessage, purpose: str) -> None:
        if not self.cfg.SMTP_PASSWORD:
            raise EmailDeliveryError("SMTP_PASSWORD is not set (Gmail App Password for glance.health@gmail.com).")
        ctx = ssl.create_default_context()
        try:
            if self.cfg.SMTP_PORT == 465:
                with smtplib.SMTP_SSL(self.cfg.SMTP_HOST, self.cfg.SMTP_PORT, context=ctx,
                                      timeout=self.cfg.SMTP_TIMEOUT_SECONDS) as smtp:
                    smtp.login(self.cfg.SMTP_USERNAME, self.cfg.SMTP_PASSWORD)
                    smtp.send_message(msg)
            else:
                with smtplib.SMTP(self.cfg.SMTP_HOST, self.cfg.SMTP_PORT,
                                  timeout=self.cfg.SMTP_TIMEOUT_SECONDS) as smtp:
                    smtp.ehlo()
                    smtp.starttls(context=ctx)
                    smtp.ehlo()
                    smtp.login(self.cfg.SMTP_USERNAME, self.cfg.SMTP_PASSWORD)
                    smtp.send_message(msg)
        except (smtplib.SMTPException, OSError) as exc:
            # Never leak SMTP details to API clients; keep them in the server log.
            logger.exception("Sending %s code e-mail failed", purpose)
            raise EmailDeliveryError("Could not send the e-mail.") from exc


class BrevoEmailSender(EmailSender):
    """HTTPS e-mail through Brevo's transactional API (free plan: 300 e-mails/day).

    Used where outbound SMTP is blocked. The sender address must be verified in
    Brevo > Senders, domains & dedicated IPs > Senders.
    """

    API_URL = "https://api.brevo.com/v3/smtp/email"

    def __init__(self, cfg=settings):
        self.cfg = cfg

    def payload(self, to_email: str, code: str, purpose: str) -> dict:
        subject, text, html = render_code_email(purpose, code)
        return self._payload(to_email, subject, text, html)

    def _payload(self, to_email: str, subject: str, text: str, html: str) -> dict:
        return {
            "sender": {"name": self.cfg.SMTP_FROM_NAME, "email": self.cfg.SMTP_FROM_EMAIL},
            "to": [{"email": to_email}],
            "subject": subject,
            "textContent": text,
            "htmlContent": html,
        }

    def send_verification_code(self, to_email: str, code: str, purpose: str) -> None:
        self._post(self.payload(to_email, code, purpose), purpose)

    def deliver(self, to_email: str, subject: str, text: str, html: str) -> None:
        self._post(self._payload(to_email, subject, text, html), "notice")

    def _post(self, body: dict, purpose: str) -> None:
        if not self.cfg.BREVO_API_KEY:
            raise EmailDeliveryError("BREVO_API_KEY is not set.")
        import httpx

        try:
            resp = httpx.post(
                self.API_URL,
                json=body,
                headers={"api-key": self.cfg.BREVO_API_KEY, "accept": "application/json"},
                timeout=self.cfg.SMTP_TIMEOUT_SECONDS,
            )
        except httpx.HTTPError as exc:
            logger.exception("Brevo request for %s code failed", purpose)
            raise EmailDeliveryError("Could not send the e-mail.") from exc
        if resp.status_code >= 300:
            logger.error("Brevo refused the %s e-mail: HTTP %s %s", purpose, resp.status_code, resp.text[:300])
            raise EmailDeliveryError("Could not send the e-mail.")


def get_email_sender() -> EmailSender:
    backend = (settings.EMAIL_BACKEND or "auto").lower()
    if backend == "brevo" or (backend == "auto" and settings.BREVO_API_KEY):
        return BrevoEmailSender()
    if backend == "smtp" or (backend == "auto" and settings.SMTP_PASSWORD):
        return SmtpEmailSender()
    return ConsoleEmailSender()
