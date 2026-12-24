"""Database image storage (free hosts without a persistent disk)."""
import pytest

from app.db.models import StoredBlob
from app.storage.image_storage import DatabaseEncryptedImageStorage


def test_roundtrip_encrypted_in_db(db_session_factory):
    st = DatabaseEncryptedImageStorage(session_factory=db_session_factory)
    st.save_encrypted("images/a/x.enc", b"\xff\xd8\xffphoto")
    db = db_session_factory()
    row = db.get(StoredBlob, "images/a/x.enc")
    assert row is not None and b"photo" not in bytes(row.data)  # encrypted at rest
    db.close()
    assert st.load_decrypted("images/a/x.enc") == b"\xff\xd8\xffphoto"
    st.save_encrypted("images/a/x.enc", b"retake")  # same key overwrites
    assert st.load_decrypted("images/a/x.enc") == b"retake"
    st.delete_file("images/a/x.enc")
    with pytest.raises(FileNotFoundError):
        st.load_decrypted("images/a/x.enc")
    st.delete_file("missing")  # no error


def test_full_upload_with_database_storage(client, user, db_session_factory):
    from app.main import app
    from app.storage.image_storage import get_image_storage
    from tests.conftest import JPEG
    app.dependency_overrides[get_image_storage] = lambda: DatabaseEncryptedImageStorage(db_session_factory)
    h = user["headers"]
    p = client.post("/v1/patients", headers=h, json={"full_name": "Ali Khan", "age": 40, "sex": "Male"}).json()
    a = client.post("/v1/assessments", headers=h, json={"patient_id": p["patient_id"], "consent_given": True}).json()
    r = client.post(f"/v1/assessments/{a['assessment_id']}/images", headers=h,
                    data={"surface_type": "fingernails"}, files={"file": ("n.jpg", JPEG, "image/jpeg")})
    assert r.status_code == 200
    img = client.get(f"/v1/images/{r.json()['image_id']}", headers=h)
    assert img.status_code == 200 and img.content == JPEG
