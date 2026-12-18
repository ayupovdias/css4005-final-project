from urllib.parse import parse_qs, urlparse

import pytest
from fastapi.testclient import TestClient

from app.config import load_settings
from app.main import create_app, trace_root
from app.storage import S3Storage, safe_filename

GOOD_KEY = "y" * 40


@pytest.fixture
def client(tmp_path, monkeypatch):
    monkeypatch.setenv("SECRET_KEY", GOOD_KEY)
    monkeypatch.setenv("DB_URL", "sqlite://")
    monkeypatch.setenv("STORAGE_BACKEND", "local")
    monkeypatch.setenv("BUCKET", str(tmp_path / "uploads"))
    monkeypatch.setenv("STORAGE_PREFIX", "attachments/")
    monkeypatch.setenv("APP_NAME", "thesis-topics")
    monkeypatch.setenv("APP_OWNER", "Dias Aiupov (S23069825)")
    monkeypatch.setenv("PASSWORD_MIN_LENGTH", "14")
    monkeypatch.setenv("PASSWORD_REQUIRE_SYMBOL", "false")
    with TestClient(create_app()) as c:
        yield c


def test_trace_root_parsing():
    assert trace_root("Root=1-67891233-abcdef012345678912345678") == "1-67891233-abcdef012345678912345678"
    assert trace_root("Self=1-1-1;Root=1-2-3;Sampled=1") == "1-2-3"
    assert trace_root(None) is None
    assert trace_root("Sampled=1") is None


def test_request_id_comes_from_alb_trace_header(client):
    r = client.get("/healthz", headers={"x-amzn-trace-id": "Root=1-6767aaaa-0123456789abcdef01234567"})
    assert r.headers["x-request-id"] == "1-6767aaaa-0123456789abcdef01234567"


def test_explicit_request_id_wins(client):
    r = client.get("/healthz", headers={"x-request-id": "abc123", "x-amzn-trace-id": "Root=1-2-3"})
    assert r.headers["x-request-id"] == "abc123"


def test_variant_password_policy_endpoint(client):
    ok = client.post("/api/admin/check-password", json={"password": "ThesisTopics2026Strong"}).json()
    assert ok["ok"] is True
    assert ok["min_length"] == 14
    assert ok["require_symbol"] is False
    short = client.post("/api/admin/check-password", json={"password": "Thesis2026Ab"}).json()
    assert short["ok"] is False
    assert short["rules"]["min_length"] is False


def test_local_storage_uses_prefix_and_has_no_presigned_url(client, tmp_path):
    item_id = client.post("/api/items", json={"title": "Cloud cost models"}).json()["id"]
    client.post(f"/api/items/{item_id}/attachment", files={"file": ("plan.txt", b"draft", "text/plain")})
    assert list((tmp_path / "uploads" / "attachments" / "items").glob("*/*"))
    assert client.get(f"/api/items/{item_id}/attachment").content == b"draft"
    assert client.get(f"/api/items/{item_id}/attachment/url").status_code == 404


def test_settings_defaults(monkeypatch):
    monkeypatch.setenv("SECRET_KEY", GOOD_KEY)
    monkeypatch.setenv("DB_URL", "sqlite://")
    monkeypatch.delenv("PASSWORD_REQUIRE_SYMBOL", raising=False)
    monkeypatch.delenv("PRESIGN_EXPIRES", raising=False)
    settings = load_settings()
    assert settings.password_require_symbol is True
    assert settings.presign_expires == 300


def test_s3_presigned_url_is_short_lived(monkeypatch):
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    monkeypatch.setenv("AWS_DEFAULT_REGION", "us-east-1")
    monkeypatch.setenv("AWS_EC2_METADATA_DISABLED", "true")
    storage = S3Storage("ci-dias-ayupov-0097-data-000000000000", "attachments/")
    url = storage.url("items/7/abc", 300, filename="my plan.pdf", content_type="application/pdf")
    parsed = urlparse(url)
    query = parse_qs(parsed.query)
    assert parsed.path.endswith("/attachments/items/7/abc")
    assert query["X-Amz-Expires"] == ["300"]
    assert query["X-Amz-Algorithm"] == ["AWS4-HMAC-SHA256"]
    assert "my_plan.pdf" in query["response-content-disposition"][0]


def test_safe_filename():
    assert safe_filename('a"b c/d.txt') == "a_b_c_d.txt"
    assert safe_filename(None) == "file"
