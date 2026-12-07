from unittest.mock import patch

import psycopg
from fastapi.testclient import TestClient

from config import settings
from main import app

client = TestClient(app)


def test_root():
    response = client.get("/")
    assert response.status_code == 200
    assert response.json() == {"message": settings.greeting}


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "alive"}


def test_ready_and_db_check():
    with patch("main.psycopg.connect") as connect:
        for path in ("/ready", "/db-check"):
            response = client.get(path)
            assert response.status_code == 200
            assert response.json() == {"status": "ready"}
        assert connect.return_value.__enter__.return_value.execute.call_count == 2


def test_database_outage_does_not_change_liveness():
    with patch("main.psycopg.connect", side_effect=psycopg.OperationalError):
        assert client.get("/ready").status_code == 503
        assert client.get("/health").status_code == 200


def test_version_and_metrics():
    response = client.get("/version")
    assert response.status_code == 200
    assert response.json() == {"version": app.version}
    assert "http_requests_total" in client.get("/metrics").text
