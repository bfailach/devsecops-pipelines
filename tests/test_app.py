import os
import tempfile

os.environ["NOTES_DB_PATH"] = os.path.join(tempfile.mkdtemp(), "test.db")

from fastapi.testclient import TestClient  # noqa: E402

from app.main import app  # noqa: E402

client = TestClient(app)


def test_health():
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


def test_security_headers_present():
    r = client.get("/health")
    assert r.headers["X-Content-Type-Options"] == "nosniff"
    assert r.headers["X-Frame-Options"] == "DENY"


def test_create_get_delete_note():
    r = client.post("/notes", json={"title": "hello", "body": "world"})
    assert r.status_code == 201
    note_id = r.json()["id"]

    assert client.get(f"/notes/{note_id}").json()["title"] == "hello"
    assert client.delete(f"/notes/{note_id}").status_code == 204
    assert client.get(f"/notes/{note_id}").status_code == 404


def test_search_treats_sql_as_data():
    """A classic injection payload must be searched for literally, not executed."""
    client.post("/notes", json={"title": "safe note"})
    r = client.get("/notes", params={"q": "' OR '1'='1"})
    assert r.status_code == 200
    assert r.json() == []


def test_input_validation_rejects_oversized_title():
    r = client.post("/notes", json={"title": "x" * 500})
    assert r.status_code == 422
