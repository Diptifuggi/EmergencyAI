from __future__ import annotations

from datetime import UTC, datetime
from types import SimpleNamespace
from unittest.mock import AsyncMock, MagicMock
from uuid import uuid4

import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.v1.auth import AuthService
from app.core.database import get_db
from app.main import app
from app.models.user_data import UserDevice


@pytest_asyncio.fixture
async def async_client():
    db = AsyncMock(spec=AsyncSession)
    mock_res = MagicMock()
    mock_res.scalar_one_or_none.return_value = None
    db.execute = AsyncMock(return_value=mock_res)

    async def override_get_db():
        yield db

    app.dependency_overrides[get_db] = override_get_db
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://testserver") as client:
        yield client, db
    app.dependency_overrides.pop(get_db, None)


def make_user(**overrides):
    values = {
        "id": uuid4(),
        "username": "dispatcher01",
        "email": "dispatcher@example.com",
        "role_name": "Operator",
        "is_active": True,
        "created_at": datetime.now(UTC),
    }
    values.update(overrides)
    return SimpleNamespace(**values)


@pytest.mark.asyncio
async def test_register_creates_postgres_user_and_returns_public_user(async_client, monkeypatch):
    client, db = async_client
    user = make_user()
    monkeypatch.setattr(AuthService, "get_user_by_email", AsyncMock(return_value=None))
    monkeypatch.setattr(AuthService, "get_user_by_username", AsyncMock(return_value=None))
    monkeypatch.setattr(AuthService, "create_user", AsyncMock(return_value=user))

    response = await client.post(
        "/api/v1/auth/register",
        json={
            "username": user.username,
            "email": user.email,
            "password": "StrongPass1",
            "confirm_password": "StrongPass1",
            "full_name": "Test Dispatcher",
            "phone": "9876543210",
            "alternate_phone": "9876543211",
            "guardian_phone": "9876543212",
            "guardian_relation": "Parent",
            "address": "123 Residency Road, Bengaluru",
            "age": 30,
            "blood_group": "O+",
            "allergies": "None",
            "medical_history": "None",
            "medical_consent": True,
            "terms_accepted": True,
            "terms_version": "2026-12-v1",
        },
    )

    assert response.status_code == 201
    assert response.json() == {
        "id": str(user.id),
        "username": user.username,
        "email": user.email,
        "role_name": user.role_name,
        "is_active": True,
        "created_at": user.created_at.isoformat().replace("+00:00", "Z"),
    }
    assert "password" not in response.json()
    db.commit.assert_awaited_once()
    db.refresh.assert_awaited_once_with(user)


@pytest.mark.asyncio
async def test_register_rejects_duplicate_email(async_client, monkeypatch):
    client, db = async_client
    monkeypatch.setattr(AuthService, "get_user_by_email", AsyncMock(return_value=make_user()))

    response = await client.post(
        "/api/v1/auth/register",
        json={
            "username": "anotherdispatcher",
            "email": "dispatcher@example.com",
            "password": "StrongPass1",
            "confirm_password": "StrongPass1",
            "full_name": "Another Dispatcher",
            "phone": "9876543210",
            "alternate_phone": "9876543211",
            "guardian_phone": "9876543212",
            "guardian_relation": "Parent",
            "address": "123 Residency Road, Bengaluru",
            "age": 30,
            "blood_group": "O+",
            "allergies": "None",
            "medical_history": "None",
            "medical_consent": True,
            "terms_accepted": True,
            "terms_version": "2026-12-v1",
        },
    )

    assert response.status_code == 409
    assert response.json()["detail"]["code"] == "duplicate_email"
    assert response.json()["detail"]["fields"][0]["field"] == "email"
    db.commit.assert_not_awaited()


@pytest.mark.asyncio
async def test_register_returns_safe_error_when_profile_lookup_fails(async_client, monkeypatch):
    client, db = async_client
    log_exception = MagicMock()
    monkeypatch.setattr(AuthService, "get_user_by_email", AsyncMock(return_value=None))
    monkeypatch.setattr(AuthService, "get_user_by_username", AsyncMock(return_value=None))
    monkeypatch.setattr("app.api.v1.auth.logger.exception", log_exception)
    db.execute.side_effect = SQLAlchemyError("private database detail")

    response = await client.post(
        "/api/v1/auth/register",
        json={
            "username": "dispatcher01",
            "email": "dispatcher@example.com",
            "password": "StrongPass1",
            "confirm_password": "StrongPass1",
            "full_name": "Test Dispatcher",
            "phone": "9876543210",
            "alternate_phone": "9876543211",
            "guardian_phone": "9876543212",
            "guardian_relation": "Parent",
            "address": "123 Residency Road, Bengaluru",
            "age": 30,
            "blood_group": "O+",
            "allergies": "None",
            "medical_history": "None",
            "medical_consent": True,
            "terms_accepted": True,
            "terms_version": "2026-12-v1",
        },
    )

    assert response.status_code == 503
    assert response.json() == {
        "detail": "User registration is temporarily unavailable",
    }
    assert "private database detail" not in response.text
    log_exception.assert_called_once_with("Registration database lookup failed")
    db.rollback.assert_awaited_once()


@pytest.mark.asyncio
async def test_register_rolls_back_all_rows_when_commit_fails(async_client, monkeypatch):
    client, db = async_client
    user = make_user(role_name="User")
    monkeypatch.setattr(AuthService, "get_user_by_email", AsyncMock(return_value=None))
    monkeypatch.setattr(AuthService, "get_user_by_username", AsyncMock(return_value=None))
    monkeypatch.setattr(AuthService, "create_user", AsyncMock(return_value=user))
    db.commit.side_effect = SQLAlchemyError("private database detail")

    response = await client.post(
        "/api/v1/auth/register",
        json={
            "username": user.username,
            "email": user.email,
            "password": "StrongPass1",
            "confirm_password": "StrongPass1",
            "full_name": "Test Dispatcher",
            "phone": "9876543210",
            "alternate_phone": None,
            "guardian_phone": "9876543212",
            "guardian_relation": "Parent",
            "address": "123 Residency Road, Bengaluru",
            "age": 30,
            "blood_group": "O+",
            "allergies": None,
            "medical_history": None,
            "medical_consent": False,
            "terms_accepted": True,
            "terms_version": "2026-12-v1",
        },
    )

    assert response.status_code == 503
    assert "private database detail" not in response.text
    db.rollback.assert_awaited_once()


@pytest.mark.asyncio
async def test_register_persists_supplied_device_in_same_commit(async_client, monkeypatch):
    client, db = async_client
    user = make_user(role_name="User")
    monkeypatch.setattr(AuthService, "get_user_by_email", AsyncMock(return_value=None))
    monkeypatch.setattr(AuthService, "get_user_by_username", AsyncMock(return_value=None))
    monkeypatch.setattr(AuthService, "create_user", AsyncMock(return_value=user))

    response = await client.post(
        "/api/v1/auth/register",
        json={
            "username": user.username,
            "email": user.email,
            "password": "StrongPass1",
            "confirm_password": "StrongPass1",
            "full_name": "Test Dispatcher",
            "phone": "9876543210",
            "alternate_phone": None,
            "guardian_phone": "9876543212",
            "guardian_relation": "Parent",
            "address": "123 Residency Road, Bengaluru",
            "age": 30,
            "blood_group": "O+",
            "allergies": None,
            "medical_history": None,
            "medical_consent": False,
            "location_consent": False,
            "terms_accepted": True,
            "terms_version": "2026-12-v1",
            "device_metadata": {
                "device_id": str(uuid4()),
                "platform": "android",
                "os_version": "test-os",
                "app_version": "1.0.0",
                "device_model": "test-device",
            },
        },
    )

    assert response.status_code == 201
    assert any(
        isinstance(call.args[0], UserDevice)
        for call in db.add.call_args_list
    )
    db.commit.assert_awaited_once()


@pytest.mark.asyncio
async def test_login_accepts_a_persisted_user(async_client, monkeypatch):
    client, _ = async_client
    user = make_user()
    monkeypatch.setattr(AuthService, "authenticate_user", AsyncMock(return_value=user))

    response = await client.post(
        "/api/v1/auth/login",
        json={"email": user.email, "password": "secure-test-password"},
    )

    assert response.status_code == 200
    assert response.json()["token_type"] == "bearer"
    assert response.json()["access_token"]
    assert response.json()["refresh_token"]
