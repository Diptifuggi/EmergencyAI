from __future__ import annotations

from datetime import datetime, timezone
from types import SimpleNamespace
from unittest.mock import AsyncMock, MagicMock
import uuid

import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient

from app.core.database import get_db
from app.core.rate_limit import sos_rate_limiter
from app.main import app
from app.models.user_data import UserDevice
from app.services.auth_service import AuthService


def _valid_payload(**overrides):
    base = {
        "username": "priya_sharma",
        "email": "priya@example.com",
        "password": "StrongPassword1",
        "confirm_password": "StrongPassword1",
        "full_name": "Priya Sharma",
        "phone": "9876543210",
        "alternate_phone": "9876543211",
        "guardian_phone": "9876543212",
        "guardian_relation": "Mother",
        "address": "42 MG Road, Indiranagar, Bengaluru",
        "age": 26,
        "blood_group": "B+",
        "allergies": "None",
        "medical_history": "None",
        "medical_consent": True,
        "terms_accepted": True,
        "terms_version": "2026-12-v1",
    }
    base.update(overrides)
    return base


def _mock_db():
    db = AsyncMock()
    res = MagicMock()
    res.scalar_one_or_none.return_value = None
    db.execute = AsyncMock(return_value=res)
    db.add = MagicMock()
    db.add_all = MagicMock()
    db.commit = AsyncMock()
    db.refresh = AsyncMock()
    db.rollback = AsyncMock()
    return db


@pytest_asyncio.fixture
async def client_with_db():
    sos_rate_limiter._requests.clear()
    db = _mock_db()

    async def _override_db():
        yield db

    app.dependency_overrides[get_db] = _override_db
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        yield client, db
    app.dependency_overrides.clear()


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "missing_field",
    [
        "full_name",
        "phone",
        "guardian_phone",
        "guardian_relation",
        "address",
        "email",
        "password",
        "confirm_password",
        "age",
        "blood_group",
    ],
)
async def test_register_422_for_missing_required_field(client_with_db, missing_field):
    client, _ = client_with_db
    payload = _valid_payload()
    payload.pop(missing_field)
    resp = await client.post("/api/v1/auth/register", json=payload)
    assert resp.status_code == 422
    body = resp.json()
    assert body["code"] == "validation_error"
    assert body["message"]
    assert body["fields"]
    assert missing_field in {item["field"] for item in body["fields"]}


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "bad_overrides",
    [
        {"full_name": "A"},
        {"phone": "12345"},
        {"alternate_phone": "9876543210"},  # same as phone
        {"guardian_phone": "9876543210"},  # same as phone
        {"address": "Short"},
        {"age": 0},
        {"age": 121},
        {"blood_group": "X+"},
        {"confirm_password": "DifferentPassword1"},
    ],
)
async def test_register_422_for_invalid_field_values(client_with_db, bad_overrides):
    client, _ = client_with_db
    payload = _valid_payload(**bad_overrides)
    resp = await client.post("/api/v1/auth/register", json=payload)
    assert resp.status_code == 422
    assert resp.json()["code"] == "validation_error"
    assert all("field" in item and "message" in item for item in resp.json()["fields"])


@pytest.mark.asyncio
async def test_register_valid_payload_succeeds(client_with_db, monkeypatch):
    client, db = client_with_db
    monkeypatch.setattr(AuthService, "get_user_by_email", AsyncMock(return_value=None))
    monkeypatch.setattr(AuthService, "get_user_by_username", AsyncMock(return_value=None))

    async def _create_user(_db, username, email, password, role_name="User"):
        return SimpleNamespace(
            id=uuid.uuid4(),
            username=username,
            email=email,
            role_name=role_name,
            is_active=True,
            created_at=datetime.now(timezone.utc),
        )

    monkeypatch.setattr(AuthService, "create_user", _create_user)

    resp = await client.post("/api/v1/auth/register", json=_valid_payload())
    assert resp.status_code == 201
    assert resp.json()["role_name"] == "User"
    assert db.add_all.call_count == 1
    db.commit.assert_awaited_once()


@pytest.mark.asyncio
async def test_register_without_alternate_phone_and_medical_consent(client_with_db, monkeypatch):
    client, db = client_with_db
    monkeypatch.setattr(AuthService, "get_user_by_email", AsyncMock(return_value=None))
    monkeypatch.setattr(AuthService, "get_user_by_username", AsyncMock(return_value=None))

    async def _create_user(_db, username, email, password, role_name="User"):
        return SimpleNamespace(
            id=uuid.uuid4(),
            username=username,
            email=email,
            role_name=role_name,
            is_active=True,
            created_at=datetime.now(timezone.utc),
        )

    monkeypatch.setattr(AuthService, "create_user", _create_user)
    payload = _valid_payload(
        alternate_phone=None,
        medical_consent=False,
        allergies=None,
        medical_history=None,
    )

    resp = await client.post("/api/v1/auth/register", json=payload)

    assert resp.status_code == 201
    profile, settings_row, medical_consent, location_consent = db.add_all.call_args.args[0]
    assert profile.alternate_phone is None
    assert settings_row.live_location_during_sos is False
    assert medical_consent.accepted is False
    assert location_consent.accepted is False
    assert not any(isinstance(row, UserDevice) for row in db.add_all.call_args.args[0])
    db.commit.assert_awaited_once()


@pytest.mark.asyncio
async def test_register_requires_explicit_current_terms(client_with_db):
    client, _ = client_with_db
    payload = _valid_payload()
    payload.pop("terms_accepted")
    payload.pop("terms_version")

    response = await client.post("/api/v1/auth/register", json=payload)

    assert response.status_code == 400
    assert response.json()["detail"]["code"] == "terms_consent_required"


@pytest.mark.asyncio
async def test_register_rejects_duplicate_phone_and_email(client_with_db, monkeypatch):
    client, db = client_with_db

    # Duplicate email -> 409
    monkeypatch.setattr(
        AuthService,
        "get_user_by_email",
        AsyncMock(return_value=SimpleNamespace(id=uuid.uuid4())),
    )
    r_email = await client.post("/api/v1/auth/register", json=_valid_payload())
    assert r_email.status_code == 409
    assert r_email.json()["detail"]["code"] == "duplicate_email"
    assert r_email.json()["detail"]["fields"][0]["field"] == "email"

    # Duplicate phone -> 409
    monkeypatch.setattr(AuthService, "get_user_by_email", AsyncMock(return_value=None))
    monkeypatch.setattr(AuthService, "get_user_by_username", AsyncMock(return_value=None))
    dup_phone_res = MagicMock()
    dup_phone_res.scalar_one_or_none.return_value = uuid.uuid4()
    db.execute = AsyncMock(return_value=dup_phone_res)

    r_phone = await client.post("/api/v1/auth/register", json=_valid_payload())
    assert r_phone.status_code == 409
    assert r_phone.json()["detail"]["code"] == "duplicate_phone"
    assert r_phone.json()["detail"]["fields"][0]["field"] == "phone"
