"""Confirmation e-mails (welcome, password changed, deactivated) and the daily draft reminder push."""
from datetime import datetime, timedelta, timezone

from tests.conftest import STRONG_PW, signup_and_verify, login, auth_headers


def _kinds(mailer, email="doc@example.com"):
    return [n["kind"] for n in mailer.notices if n["to"] == email]


def test_welcome_email_after_verification(client, mailer):
    signup_and_verify(client, mailer)
    assert _kinds(mailer) == ["account_confirmed"]
    assert mailer.notices[0]["name"] == "Dr Test"


def test_password_changed_email_on_change_and_reset(client, user, mailer):
    r = client.post("/v1/auth/change-password", headers=user["headers"],
                    json={"current_password": STRONG_PW, "new_password": "N3w!Password"})
    assert r.status_code == 200
    assert _kinds(mailer)[-1] == "password_changed"

    client.post("/v1/auth/forgot-password", json={"email": "doc@example.com"})
    code = mailer.last_code("doc@example.com", "password_reset")
    r = client.post("/v1/auth/reset-password", json={"email": "doc@example.com", "code": code, "new_password": "An0ther!Pass"})
    assert r.status_code == 200
    assert _kinds(mailer).count("password_changed") == 2


def test_deactivation_email(client, user, mailer):
    assert client.request("DELETE", "/v1/me", headers=user["headers"], json={"password": STRONG_PW}).status_code == 200
    assert _kinds(mailer)[-1] == "account_deactivated"


def test_confirmation_email_failure_never_fails_the_request(client, mailer):
    r = client.post("/v1/auth/signup", json={"full_name": "Dr Test", "email": "doc@example.com", "password": STRONG_PW})
    code = mailer.last_code("doc@example.com", "signup")
    mailer.fail = True
    r = client.post("/v1/auth/verify-email", json={"email": "doc@example.com", "code": code})
    assert r.status_code == 200
    assert mailer.notices == []


def test_notice_rendering():
    from app.services.email_sender import render_notice_email
    subject, text, html = render_notice_email("password_changed", "Dr A")
    assert "password" in subject.lower() and "Hi Dr A," in text and "GLANCE" in html


def _draft(client, h, age_hours, db_session_factory):
    from app.db.models import Assessment
    p = client.post("/v1/patients", headers=h, json={"full_name": "Ali Khan", "age": 40, "sex": "Male"}).json()
    a = client.post("/v1/assessments", headers=h, json={"patient_id": p["patient_id"], "consent_given": True}).json()
    db = db_session_factory()
    row = db.get(Assessment, __import__("uuid").UUID(a["assessment_id"]))
    row.created_at = datetime.now(timezone.utc) - timedelta(hours=age_hours)
    db.commit()
    db.close()
    return a


def _run(db_session_factory, now=None):
    from app.services.draft_reminders import send_draft_reminders
    pushes = []
    db = db_session_factory()
    try:
        out = send_draft_reminders(db, now=now, push=lambda _db, c, t, b, d: pushes.append((c.email, t, b, d)))
    finally:
        db.close()
    return out, pushes


def test_draft_reminder_only_for_old_drafts_once_a_day(client, user, db_session_factory):
    h = user["headers"]
    _draft(client, h, age_hours=2, db_session_factory=db_session_factory)
    out, pushes = _run(db_session_factory)
    assert out == {"reminded": 0} and pushes == []

    _draft(client, h, age_hours=30, db_session_factory=db_session_factory)
    _draft(client, h, age_hours=50, db_session_factory=db_session_factory)
    out, pushes = _run(db_session_factory)
    assert out == {"reminded": 1}
    assert pushes[0][1] == "Unfinished screenings" and "2 unfinished" in pushes[0][2]
    assert pushes[0][3] == {"type": "draft_reminder", "count": "2"}

    # Not again within 24 hours, again the next day.
    assert _run(db_session_factory)[0] == {"reminded": 0}
    later = datetime.now(timezone.utc) + timedelta(hours=25)
    assert _run(db_session_factory, now=later)[0] == {"reminded": 1}


def test_draft_reminder_respects_settings(client, user, db_session_factory):
    h = user["headers"]
    _draft(client, h, age_hours=30, db_session_factory=db_session_factory)
    client.patch("/v1/me", headers=h, json={"draft_reminders_enabled": False})
    assert _run(db_session_factory)[0] == {"reminded": 0}
    client.patch("/v1/me", headers=h, json={"draft_reminders_enabled": True, "push_enabled": False})
    assert _run(db_session_factory)[0] == {"reminded": 0}
    client.patch("/v1/me", headers=h, json={"push_enabled": True})
    assert _run(db_session_factory)[0] == {"reminded": 1}


def test_inline_scheduler_runs_both_jobs(monkeypatch):
    from app.workers import inline_scheduler, tasks
    calls = []
    monkeypatch.setattr(tasks.send_draft_reminders_task, "apply", lambda: calls.append("reminders"))
    monkeypatch.setattr(tasks.purge_expired_deactivated_accounts, "apply", lambda: calls.append("purge"))
    inline_scheduler.run_jobs_once(0)
    inline_scheduler.run_jobs_once(1)
    assert calls == ["reminders", "purge", "reminders"]
