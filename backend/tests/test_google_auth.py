"""Continue with Google (FR-1.1, FR-1.3, FR-1.4)."""
import httpx
import pytest

from app.core.config import settings
from tests.conftest import STRONG_PW, auth_headers, signup_and_verify

WEB_ID = "web-client.apps.googleusercontent.com"


class _Resp:
    def __init__(self, status_code, data):
        self.status_code = status_code
        self._data = data

    def json(self):
        return self._data


@pytest.fixture()
def google(monkeypatch):
    """Fake Google tokeninfo. Tokens look like 'tok:<sub>:<email>[:flags]'."""
    from app.api.v1 import auth

    def fake_get(url, params=None, timeout=None):
        tok = params["id_token"]
        if tok == "network-down-token":
            raise httpx.ConnectError("boom")
        if not tok.startswith("tok:"):
            return _Resp(400, {"error": "invalid_token"})
        _, sub, email, *flags = tok.split(":")
        return _Resp(200, {
            "iss": "https://accounts.google.com",
            "aud": "other-app" if "wrongaud" in flags else WEB_ID,
            "sub": sub,
            "email": email,
            "email_verified": "false" if "unverified" in flags else "true",
            "name": "Dr Google",
        })

    monkeypatch.setattr(auth.httpx, "get", fake_get)


def _google(client, token):
    return client.post("/v1/auth/google", json={"id_token": token})


def test_new_google_user_is_created_and_logged_in(client, google):
    r = _google(client, "tok:sub-1:new@example.com")
    assert r.status_code == 200, r.text
    me = client.get("/v1/me", headers=auth_headers(r.json())).json()
    assert me["email"] == "new@example.com" and me["full_name"] == "Dr Google"
    assert me["has_password"] is False


def test_google_links_existing_email_account(client, mailer, google):
    signup_and_verify(client, mailer, email="doc@example.com")
    r = _google(client, "tok:sub-2:doc@example.com")
    assert r.status_code == 200
    # password login keeps working for the same account
    assert client.post("/v1/auth/login", json={"email": "doc@example.com", "password": STRONG_PW}).status_code == 200


def test_email_linked_to_other_google_account_conflicts(client, google):
    _google(client, "tok:sub-a:x@example.com")
    assert _google(client, "tok:sub-b:x@example.com").status_code == 409


@pytest.mark.parametrize("token,code", [
    ("garbage-token-xyz", 401),
    ("tok:s:u@example.com:unverified", 401),
    ("tok:s:u@example.com:wrongaud", 401),
    ("network-down-token", 503),
])
def test_bad_google_tokens(client, google, token, code):
    assert _google(client, token).status_code == code


def test_extra_client_ids_accepted(client, google, monkeypatch):
    monkeypatch.setattr(settings, "GOOGLE_CLIENT_ID", "android-only")
    monkeypatch.setattr(settings, "GOOGLE_CLIENT_IDS", f"ios-id, {WEB_ID}")
    assert _google(client, "tok:s:u@example.com").status_code == 200


def test_google_reactivates_deactivated_account(client, google):
    tokens = _google(client, "tok:s:u@example.com").json()
    assert client.delete("/v1/me", headers=auth_headers(tokens)).status_code == 200
    r = _google(client, "tok:s:u@example.com")
    assert r.status_code == 200
    assert client.get("/v1/me", headers=auth_headers(r.json())).json()["status"] == "active"


# ------------------------------------------------ optional e-mail code step (FR-1.4)
@pytest.fixture()
def code_required(monkeypatch):
    monkeypatch.setattr(settings, "GOOGLE_LOGIN_REQUIRES_EMAIL_CODE", True)


def test_google_with_email_code(client, mailer, google, code_required, db_session_factory):
    r = _google(client, "tok:s:u@example.com")
    assert r.status_code == 202
    assert r.json() == {"status": "verification_required", "email": "u@example.com",
                        "message": "A 6-digit code was sent to your e-mail."}
    code = mailer.last_code("u@example.com", "google_login")

    assert client.post("/v1/auth/google/verify", json={"email": "u@example.com", "code": "999999" if code != "999999" else "000000"}).status_code == 400
    r = client.post("/v1/auth/google/verify", json={"email": "u@example.com", "code": code})
    assert r.status_code == 200 and r.json()["access_token"]
    # single use
    assert client.post("/v1/auth/google/verify", json={"email": "u@example.com", "code": code}).status_code == 400


def test_google_resend(client, mailer, google, code_required, db_session_factory):
    from tests.conftest import age_codes
    assert client.post("/v1/auth/google/resend", json={"email": "u@example.com"}).status_code == 404
    _google(client, "tok:s:u@example.com")
    assert client.post("/v1/auth/google/resend", json={"email": "u@example.com"}).status_code == 429
    age_codes(db_session_factory, 61)
    assert client.post("/v1/auth/google/resend", json={"email": "u@example.com"}).status_code == 200
    code = mailer.last_code("u@example.com", "google_login")
    assert client.post("/v1/auth/google/verify", json={"email": "u@example.com", "code": code}).status_code == 200


def test_unverified_google_user_cannot_use_password_login(client, google, code_required):
    _google(client, "tok:s:u@example.com")
    assert client.post("/v1/auth/login", json={"email": "u@example.com", "password": STRONG_PW}).status_code == 401
