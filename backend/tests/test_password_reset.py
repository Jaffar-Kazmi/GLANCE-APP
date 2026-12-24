"""Forgot / reset password by e-mailed 6-digit code (FR-1.9 to FR-1.14)."""
import pytest

from tests.conftest import STRONG_PW, age_codes, login, signup_and_verify

NEW_PW = "N3w!Password"


@pytest.fixture()
def account(client, mailer):
    signup_and_verify(client, mailer)
    mailer.sent.clear()


def _forgot(client, email="doc@example.com"):
    return client.post("/v1/auth/forgot-password", json={"email": email})


def test_reset_code_is_emailed_and_resets_password(client, mailer, account):
    tokens = login(client)
    assert _forgot(client).status_code == 200
    mail = mailer.sent[-1]
    assert mail["purpose"] == "password_reset" and mail["to"] == "doc@example.com"

    r = client.post("/v1/auth/reset-password", json={"email": "doc@example.com", "code": mail["code"], "new_password": NEW_PW})
    assert r.status_code == 200
    # old password no longer works, new one does, old sessions are revoked
    assert client.post("/v1/auth/login", json={"email": "doc@example.com", "password": STRONG_PW}).status_code == 401
    login(client, password=NEW_PW)
    assert client.post("/v1/auth/refresh", json={"refresh_token": tokens["refresh_token"]}).status_code == 401


def test_unknown_email_gets_same_answer_and_no_mail(client, mailer, account):
    a = _forgot(client, "nobody@example.com")
    b = _forgot(client)
    assert a.status_code == b.status_code == 200 and a.json() == b.json()
    assert [m["to"] for m in mailer.sent] == ["doc@example.com"]


def test_code_is_single_use(client, mailer, account):
    _forgot(client)
    code = mailer.last_code()
    assert client.post("/v1/auth/reset-password", json={"email": "doc@example.com", "code": code, "new_password": NEW_PW}).status_code == 200
    r = client.post("/v1/auth/reset-password", json={"email": "doc@example.com", "code": code, "new_password": "An0ther!Pass"})
    assert r.status_code == 400


def test_expired_code_rejected(client, mailer, account, db_session_factory):
    _forgot(client)
    code = mailer.last_code()
    age_codes(db_session_factory, 11 * 60)
    r = client.post("/v1/auth/reset-password", json={"email": "doc@example.com", "code": code, "new_password": NEW_PW})
    assert r.status_code == 400 and "expired" in r.json()["detail"].lower()


def test_resend_after_60_seconds_only(client, mailer, account, db_session_factory):
    _forgot(client)
    assert _forgot(client).status_code == 429
    age_codes(db_session_factory, 61)
    assert _forgot(client).status_code == 200
    assert len(mailer.sent) == 2


def test_same_as_old_password_is_rejected_and_code_stays_valid(client, mailer, account):
    _forgot(client)
    code = mailer.last_code()
    r = client.post("/v1/auth/reset-password", json={"email": "doc@example.com", "code": code, "new_password": STRONG_PW})
    assert r.status_code == 400
    assert r.json()["detail"]["code"] == "same_password"
    r = client.post("/v1/auth/reset-password", json={"email": "doc@example.com", "code": code, "new_password": NEW_PW})
    assert r.status_code == 200


@pytest.mark.parametrize("pw", ["weak", "nouppercase1!", "NOLOWER1!", "NoDigit!!x", "NoSpecial1x"])
def test_weak_new_password_rejected(client, mailer, account, pw):
    _forgot(client)
    r = client.post("/v1/auth/reset-password", json={"email": "doc@example.com", "code": mailer.last_code(), "new_password": pw})
    assert r.status_code == 422


def test_five_wrong_codes_burn_the_code(client, mailer, account):
    _forgot(client)
    good = mailer.last_code()
    wrong = "000000" if good != "000000" else "111111"
    for _ in range(5):
        assert client.post("/v1/auth/reset-password", json={"email": "doc@example.com", "code": wrong, "new_password": NEW_PW}).status_code == 400
    r = client.post("/v1/auth/reset-password", json={"email": "doc@example.com", "code": good, "new_password": NEW_PW})
    assert r.status_code == 429


def test_reset_unlocks_a_locked_account(client, mailer, account):
    for _ in range(3):
        client.post("/v1/auth/login", json={"email": "doc@example.com", "password": "Wrong!Pass1"})
    _forgot(client)
    client.post("/v1/auth/reset-password", json={"email": "doc@example.com", "code": mailer.last_code(), "new_password": NEW_PW})
    login(client, password=NEW_PW)


def test_mail_failure_returns_503(client, mailer, account):
    mailer.fail = True
    assert _forgot(client).status_code == 503
