"""Sign-up, e-mail verification, login lockout and sessions (FR-1.1 to FR-1.7, FR-1.45)."""
from datetime import timedelta

import pytest

from tests.conftest import STRONG_PW, age_codes, auth_headers, login, signup_and_verify


def test_signup_sends_6_digit_code_and_verify_enables_login(client, mailer):
    r = client.post("/v1/auth/signup", json={"full_name": "Dr A", "email": "A@Example.com", "password": STRONG_PW})
    assert r.status_code == 201
    code = mailer.last_code("a@example.com", "signup")
    assert len(code) == 6 and code.isdigit()

    # Login before verification is refused (FR-1.3)
    assert client.post("/v1/auth/login", json={"email": "a@example.com", "password": STRONG_PW}).status_code == 403

    assert client.post("/v1/auth/verify-email", json={"email": "a@example.com", "code": code}).status_code == 200
    tokens = login(client, "A@EXAMPLE.COM")  # e-mail is case-insensitive
    assert tokens["token_type"] == "bearer" and tokens["refresh_token"]


@pytest.mark.parametrize("pw", ["short1!A", "alllowercase1!", "ALLUPPER1!", "NoDigits!!", "NoSpecial11", "Ab1!"])
def test_signup_rejects_weak_passwords(client, pw):
    r = client.post("/v1/auth/signup", json={"full_name": "Dr A", "email": "a@example.com", "password": pw})
    if pw == "short1!A":  # 8 chars, has upper/lower/digit/special -> strong enough
        assert r.status_code == 201
    else:
        assert r.status_code == 422


def test_duplicate_verified_email_rejected(client, mailer):
    signup_and_verify(client, mailer)
    r = client.post("/v1/auth/signup", json={"full_name": "X Y", "email": "doc@example.com", "password": STRONG_PW})
    assert r.status_code == 400


@pytest.mark.parametrize("bad", ["12345", "1234567", "12a456", "12 456", "!@#$%^"])
def test_verify_rejects_malformed_codes(client, mailer, bad):
    client.post("/v1/auth/signup", json={"full_name": "Dr A", "email": "a@example.com", "password": STRONG_PW})
    assert client.post("/v1/auth/verify-email", json={"email": "a@example.com", "code": bad}).status_code == 422


def test_wrong_code_counts_attempts_and_burns_after_five(client, mailer):
    client.post("/v1/auth/signup", json={"full_name": "Dr A", "email": "a@example.com", "password": STRONG_PW})
    good = mailer.last_code()
    wrong = "000000" if good != "000000" else "111111"
    for _ in range(5):
        assert client.post("/v1/auth/verify-email", json={"email": "a@example.com", "code": wrong}).status_code == 400
    r = client.post("/v1/auth/verify-email", json={"email": "a@example.com", "code": good})
    assert r.status_code == 429


def test_code_expires_after_10_minutes(client, mailer, db_session_factory):
    client.post("/v1/auth/signup", json={"full_name": "Dr A", "email": "a@example.com", "password": STRONG_PW})
    code = mailer.last_code()
    age_codes(db_session_factory, 10 * 60 + 1)
    r = client.post("/v1/auth/verify-email", json={"email": "a@example.com", "code": code})
    assert r.status_code == 400 and "expired" in r.json()["detail"].lower()


def test_code_still_valid_just_before_expiry(client, mailer, db_session_factory):
    client.post("/v1/auth/signup", json={"full_name": "Dr A", "email": "a@example.com", "password": STRONG_PW})
    code = mailer.last_code()
    age_codes(db_session_factory, 9 * 60 + 50)
    assert client.post("/v1/auth/verify-email", json={"email": "a@example.com", "code": code}).status_code == 200


def test_resend_cooldown_and_old_code_dies(client, mailer, db_session_factory):
    client.post("/v1/auth/signup", json={"full_name": "Dr A", "email": "a@example.com", "password": STRONG_PW})
    first = mailer.last_code()
    r = client.post("/v1/auth/resend-code", json={"email": "a@example.com"})
    assert r.status_code == 429 and r.headers.get("retry-after")
    age_codes(db_session_factory, 61)
    assert client.post("/v1/auth/resend-code", json={"email": "a@example.com"}).status_code == 200
    second = mailer.last_code()
    if first != second:
        assert client.post("/v1/auth/verify-email", json={"email": "a@example.com", "code": first}).status_code == 400
    assert client.post("/v1/auth/verify-email", json={"email": "a@example.com", "code": second}).status_code == 200


def test_resend_for_unknown_or_verified_account(client, mailer):
    assert client.post("/v1/auth/resend-code", json={"email": "nobody@example.com"}).status_code == 404
    signup_and_verify(client, mailer)
    assert client.post("/v1/auth/resend-code", json={"email": "doc@example.com"}).status_code == 400


def test_signup_returns_503_when_email_cannot_be_sent(client, mailer):
    mailer.fail = True
    r = client.post("/v1/auth/signup", json={"full_name": "Dr A", "email": "a@example.com", "password": STRONG_PW})
    assert r.status_code == 503
    assert "smtp" not in r.json()["detail"].lower()


def test_three_wrong_passwords_lock_for_two_minutes(client, mailer, db_session_factory):
    signup_and_verify(client, mailer)
    for _ in range(3):
        assert client.post("/v1/auth/login", json={"email": "doc@example.com", "password": "Wrong!Pass1"}).status_code == 401
    r = client.post("/v1/auth/login", json={"email": "doc@example.com", "password": STRONG_PW})
    assert r.status_code == 423
    assert "seconds" in r.json()["detail"]

    from app.db.models import Clinician
    db = db_session_factory()
    c = db.query(Clinician).first()
    c.locked_until = c.locked_until - timedelta(minutes=2, seconds=1)
    db.commit()
    db.close()
    assert client.post("/v1/auth/login", json={"email": "doc@example.com", "password": STRONG_PW}).status_code == 200


def test_unknown_email_and_wrong_password_look_the_same(client, mailer):
    signup_and_verify(client, mailer)
    a = client.post("/v1/auth/login", json={"email": "nobody@example.com", "password": STRONG_PW})
    b = client.post("/v1/auth/login", json={"email": "doc@example.com", "password": "Wrong!Pass1"})
    assert a.status_code == b.status_code == 401 and a.json() == b.json()


def test_protected_routes_need_a_valid_access_token(client, user):
    assert client.get("/v1/me").status_code in (401, 403)
    assert client.get("/v1/me", headers={"Authorization": "Bearer garbage"}).status_code == 401
    # a refresh token is not an access token
    assert client.get("/v1/me", headers={"Authorization": f"Bearer {user['tokens']['refresh_token']}"}).status_code == 401
    r = client.get("/v1/me", headers=user["headers"])
    assert r.status_code == 200 and r.json()["email"] == "doc@example.com"


def test_expired_access_token_says_session_expired(client, user):
    from datetime import datetime, timezone
    from jose import jwt
    from app.core.config import settings
    me = client.get("/v1/me", headers=user["headers"]).json()
    token = jwt.encode(
        {"sub": me["clinician_id"], "type": "access", "exp": datetime.now(timezone.utc) - timedelta(seconds=5)},
        settings.JWT_SECRET_KEY, algorithm=settings.JWT_ALGORITHM,
    )
    r = client.get("/v1/me", headers={"Authorization": f"Bearer {token}"})
    assert r.status_code == 401 and r.json()["detail"] == "Session expired, please log in again."


def test_refresh_and_logout(client, user):
    rt = user["tokens"]["refresh_token"]
    r = client.post("/v1/auth/refresh", json={"refresh_token": rt})
    assert r.status_code == 200 and r.json()["access_token"]
    assert client.post("/v1/auth/logout", json={"refresh_token": rt}).status_code == 200
    assert client.post("/v1/auth/refresh", json={"refresh_token": rt}).status_code == 401
