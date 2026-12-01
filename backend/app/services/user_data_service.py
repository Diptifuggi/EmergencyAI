from __future__ import annotations

from datetime import datetime, timezone
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.user_data import UserConsent, UserDevice, UserLastLocation, UserSettings
from app.schemas.v1 import DeviceMetadata


class UserDataService:
    @staticmethod
    async def has_location_consent(db: AsyncSession, user_id: UUID) -> bool:
        accepted = (
            await db.execute(
                select(UserConsent.accepted)
                .where(
                    UserConsent.user_id == user_id,
                    UserConsent.consent_type == "location",
                )
                .order_by(UserConsent.accepted_at.desc(), UserConsent.id.desc())
                .limit(1)
            )
        ).scalar_one_or_none()
        return accepted is True

    @staticmethod
    async def upsert_device(
        db: AsyncSession,
        user_id: UUID,
        metadata: DeviceMetadata,
    ) -> UserDevice:
        device_id = str(metadata.device_id)
        device = (
            await db.execute(
                select(UserDevice).where(
                    UserDevice.user_id == user_id,
                    UserDevice.device_id == device_id,
                )
            )
        ).scalar_one_or_none()

        now = datetime.now(timezone.utc)
        if device is None:
            device = UserDevice(
                user_id=user_id,
                device_id=device_id,
                platform=metadata.platform.lower(),
                os_version=metadata.os_version,
                app_version=metadata.app_version,
                device_model=metadata.device_model,
                push_token=metadata.push_token,
                last_seen_at=now,
            )
            db.add(device)
        else:
            device.platform = metadata.platform.lower()
            device.os_version = metadata.os_version
            device.app_version = metadata.app_version
            device.device_model = metadata.device_model
            if metadata.push_token is not None:
                device.push_token = metadata.push_token
            device.last_seen_at = now
        return device

    @staticmethod
    async def get_or_create_settings(db: AsyncSession, user_id: UUID) -> UserSettings:
        settings_row = await db.get(UserSettings, user_id)
        if settings_row is None:
            settings_row = UserSettings(user_id=user_id)
            db.add(settings_row)
            await db.flush()
        return settings_row

    @staticmethod
    async def update_last_location(
        db: AsyncSession,
        user_id: UUID,
        latitude: float,
        longitude: float,
        accuracy_m: float | None,
        source: str,
        recorded_at: datetime | None = None,
    ) -> UserLastLocation:
        location = await db.get(UserLastLocation, user_id)
        if location is None:
            location = UserLastLocation(user_id=user_id)
            db.add(location)
        location.latitude = latitude
        location.longitude = longitude
        location.accuracy_m = accuracy_m
        location.source = source
        if recorded_at is None:
            location.recorded_at = datetime.now(timezone.utc)
        elif recorded_at.tzinfo is None:
            location.recorded_at = recorded_at.replace(tzinfo=timezone.utc)
        else:
            location.recorded_at = recorded_at.astimezone(timezone.utc)
        return location
