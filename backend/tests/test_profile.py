"""Profile, change password, notification preferences, account deletion, feedback (FR-1.15 to FR-1.20, FR-1.54/55)."""
from datetime import datetime, timedelta, timezone

from tests.conftest import STRONG_PW, JPEG, login


def test_view_and_update_profile(client, user):
    h = user["headers"]
    me = client.get("/v1/me", headers=h).json()
    assert me["push_enabled"] is True and me["draft_reminders_enabled"] is True and me["has_password"] is True

    r = client.patch("/v1/me", headers=h, json={
        "full_name": "  Dr Updated  ", "phone": "+92 300 1234567", "designation": "GP", "institution": "Riphah",
    })
    assert r.status_code == 200
    body = r.json()
    assert body["full_name"] == "Dr Updated" and body["phone"] == "+92 300 1234567"
    assert body["designation"] == "GP" and body["institution"] == "Riphah"

    assert client.patch("/v1/me", headers=h, json={"full_name": "X"}).status_code == 422


def test_notification_preferences_persist(client, user):
    h = user["headers"]
    r = client.patch("/v1/me", headers=h, json={"push_enabled": False, "draft_reminders_enabled": False})
    assert r.status_code == 200
    me = client.get("/v1/me", headers=h).json()
    assert me["push_enabled"] is False and me["draft_reminders_enabled"] is False


def test_change_password(client, user):
    h = user["headers"]
    assert client.post("/v1/auth/change-password", headers=h, json={"current_password": "Wrong!Pass1", "new_password": "N3w!Password"}).status_code == 400
    assert client.post("/v1/auth/change-password", headers=h, json={"current_password": STRONG_PW, "new_password": STRONG_PW}).status_code == 400
    assert client.post("/v1/auth/change-password", headers=h, json={"current_password": STRONG_PW, "new_password": "weakpass"}).status_code == 422
    r = client.post("/v1/auth/change-password", headers=h, json={"current_password": STRONG_PW, "new_password": "N3w!Password"})
    assert r.status_code == 200
    assert client.post("/v1/auth/refresh", json={"refresh_token": user["tokens"]["refresh_token"]}).status_code == 401
    login(client, password="N3w!Password")


def test_delete_account_deactivates_and_login_within_30_days_restores(client, user):
    h = user["headers"]
    assert client.request("DELETE", "/v1/me", headers=h).status_code == 400
    assert client.request("DELETE", "/v1/me", headers=h, json={"password": "Wrong!Pass1"}).status_code == 400
    assert client.request("DELETE", "/v1/me", headers=h, json={"password": STRONG_PW}).status_code == 200
    assert client.get("/v1/me", headers=h).status_code == 401
    assert client.post("/v1/auth/refresh", json={"refresh_token": user["tokens"]["refresh_token"]}).status_code == 401
    tokens = login(client)
    me = client.get("/v1/me", headers={"Authorization": f"Bearer {tokens['access_token']}"}).json()
    assert me["status"] == "active"


def test_feedback_with_and_without_screenshot(client, user):
    h = user["headers"]
    r = client.post("/v1/feedback", headers=h, data={"message": "Camera button overlaps text"})
    assert r.status_code == 201 and r.json()["has_screenshot"] is False
    r = client.post("/v1/feedback", headers=h, data={"message": "Crash on results"},
                    files={"screenshot": ("s.jpg", JPEG, "image/jpeg")})
    assert r.status_code == 201 and r.json()["has_screenshot"] is True
    assert client.post("/v1/feedback", headers=h, data={"message": "hi"}).status_code == 422


def test_purge_job_deletes_accounts_after_30_days(client, user, db_session_factory, monkeypatch):
    from app.db.models import AuditLog, Clinician
    from app.workers import tasks
    client.request("DELETE", "/v1/me", headers=user["headers"], json={"password": STRONG_PW})
    db = db_session_factory()
    c = db.query(Clinician).first()
    c.deactivated_at = datetime.now(timezone.utc) - timedelta(days=31)
    db.commit()
    db.close()
    monkeypatch.setattr(tasks, "SessionLocal", db_session_factory)
    tasks.purge_expired_deactivated_accounts()
    db = db_session_factory()
    assert db.query(Clinician).count() == 0
    assert db.query(AuditLog).count() > 0
    assert all(log.clinician_id is None for log in db.query(AuditLog).all())
    db.close()
