from __future__ import annotations

import asyncio
import os
import subprocess
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path
from uuid import uuid4

import asyncpg
import pytest
from sqlalchemy import inspect
from sqlalchemy.engine import make_url
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app.core.database import Base
from app.models.emergency_contact import EmergencyContact
from app.models.track_session import TrackPoint, TrackSession
from app.models.user import User
from app.models.user_data import (
    ProfileAccessLog,
    UserConsent,
    UserDevice,
    UserLastLocation,
    UserSettings,
)
from app.models.user_notification import UserNotification


BACKEND_DIR = Path(__file__).resolve().parents[1]
TEST_DATABASE_URL = os.getenv("EMERGENCYIQ_EMPTY_TEST_DATABASE_URL")


@pytest.fixture(scope="module")
def migrated_empty_database():
    if not TEST_DATABASE_URL:
        pytest.skip("Set EMERGENCYIQ_EMPTY_TEST_DATABASE_URL to an empty disposable PostgreSQL database.")

    url = make_url(TEST_DATABASE_URL)
    if "test" not in (url.database or "").lower():
        pytest.fail("The migration test database name must include 'test'.")

    async def verify_empty_database() -> None:
        connection = await asyncpg.connect(
            TEST_DATABASE_URL.replace("postgresql+asyncpg://", "postgresql://", 1)
        )
        try:
            tables = await connection.fetch(
                "SELECT table_name FROM information_schema.tables "
                "WHERE table_schema = 'public' AND table_type = 'BASE TABLE'"
            )
        finally:
            await connection.close()
        if tables:
            pytest.fail("Migration test requires an empty database; no changes were applied.")

    asyncio.run(verify_empty_database())

    env = os.environ.copy()
    env["DATABASE_URL"] = TEST_DATABASE_URL
    result = subprocess.run(
        [
            sys.executable,
            "-m",
            "alembic",
            "-c",
            str(BACKEND_DIR / "alembic.ini"),
            "upgrade",
            "head",
        ],
        cwd=BACKEND_DIR,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode:
        pytest.fail(f"Alembic upgrade head failed for the disposable database:\n{result.stderr}")

    engine = create_async_engine(TEST_DATABASE_URL)

    async def verify_model_schema() -> None:
        async with engine.connect() as connection:
            actual = await connection.run_sync(
                lambda sync_connection: {
                    table_name: {
                        column["name"]
                        for column in inspect(sync_connection).get_columns(table_name)
                    }
                    for table_name in inspect(sync_connection).get_table_names()
                }
            )
        for table in Base.metadata.tables.values():
            assert table.name in actual, f"Missing table: {table.name}"
            expected_columns = {column.name for column in table.columns}
            assert expected_columns <= actual[table.name], (
                f"Missing columns in {table.name}: "
                f"{sorted(expected_columns - actual[table.name])}"
            )

    asyncio.run(verify_model_schema())
    yield async_sessionmaker(engine, expire_on_commit=False)
    asyncio.run(engine.dispose())


async def _create_user(db):
    unique = uuid4().hex
    user = User(
        username=f"user_{unique}",
        email=f"{unique}@example.test",
        password_hash="test-hash",
        role_name="User",
        is_active=True,
    )
    db.add(user)
    await db.flush()
    return user


@pytest.mark.asyncio
async def test_emergency_contacts_insert_and_read(migrated_empty_database):
    async with migrated_empty_database() as db:
        user = await _create_user(db)
        contact = EmergencyContact(
            user_id=user.id,
            name="Test contact",
            phone="+919876543210",
            relation="Parent",
        )
        db.add(contact)
        await db.commit()
        assert (await db.get(EmergencyContact, contact.id)).phone == "+919876543210"


@pytest.mark.asyncio
async def test_user_devices_insert_and_read(migrated_empty_database):
    async with migrated_empty_database() as db:
        user = await _create_user(db)
        device = UserDevice(
            user_id=user.id,
            device_id=str(uuid4()),
            platform="android",
            os_version="test-os",
            app_version="1.0.0",
            device_model="test-device",
            last_seen_at=datetime.now(timezone.utc),
        )
        db.add(device)
        await db.commit()
        assert (await db.get(UserDevice, device.id)).device_id == device.device_id


@pytest.mark.asyncio
async def test_user_settings_insert_and_read(migrated_empty_database):
    async with migrated_empty_database() as db:
        user = await _create_user(db)
        settings_row = UserSettings(user_id=user.id)
        db.add(settings_row)
        await db.commit()
        assert (await db.get(UserSettings, user.id)).language == "en"


@pytest.mark.asyncio
async def test_user_consents_insert_and_read(migrated_empty_database):
    async with migrated_empty_database() as db:
        user = await _create_user(db)
        consent = UserConsent(
            user_id=user.id,
            consent_type="terms",
            version="2026-12-v1",
            accepted=True,
        )
        db.add(consent)
        await db.commit()
        assert (await db.get(UserConsent, consent.id)).accepted is True


@pytest.mark.asyncio
async def test_user_last_location_insert_and_read(migrated_empty_database):
    async with migrated_empty_database() as db:
        user = await _create_user(db)
        location = UserLastLocation(
            user_id=user.id,
            latitude=12.9,
            longitude=77.6,
            source="app",
        )
        db.add(location)
        await db.commit()
        assert (await db.get(UserLastLocation, user.id)).source == "app"


@pytest.mark.asyncio
async def test_profile_access_log_insert_and_read(migrated_empty_database):
    async with migrated_empty_database() as db:
        user = await _create_user(db)
        access = ProfileAccessLog(
            operator_id=user.id,
            user_id=user.id,
            field_group="profile",
        )
        db.add(access)
        await db.commit()
        assert (await db.get(ProfileAccessLog, access.id)).field_group == "profile"


@pytest.mark.asyncio
async def test_user_notifications_insert_and_read(migrated_empty_database):
    async with migrated_empty_database() as db:
        user = await _create_user(db)
        notification = UserNotification(
            user_id=user.id,
            notification_type="account",
            title="Test",
            message="Test notification",
        )
        db.add(notification)
        await db.commit()
        assert (await db.get(UserNotification, notification.id)).notification_type == "account"


@pytest.mark.asyncio
async def test_track_sessions_insert_and_read(migrated_empty_database):
    async with migrated_empty_database() as db:
        user = await _create_user(db)
        session = TrackSession(
            user_id=user.id,
            share_token=uuid4().hex,
            duration_hours=1,
            expires_at=datetime.now(timezone.utc) + timedelta(hours=1),
        )
        db.add(session)
        await db.commit()
        assert (await db.get(TrackSession, session.id)).status == "active"


@pytest.mark.asyncio
async def test_track_points_insert_and_read(migrated_empty_database):
    async with migrated_empty_database() as db:
        user = await _create_user(db)
        session = TrackSession(
            user_id=user.id,
            share_token=uuid4().hex,
            duration_hours=1,
            expires_at=datetime.now(timezone.utc) + timedelta(hours=1),
        )
        db.add(session)
        await db.flush()
        point = TrackPoint(
            session_id=session.id,
            client_point_id=uuid4().hex,
            latitude=12.9,
            longitude=77.6,
            recorded_at=datetime.now(timezone.utc),
            received_at=datetime.now(timezone.utc),
        )
        db.add(point)
        await db.commit()
        assert (await db.get(TrackPoint, point.id)).session_id == session.id
