from datetime import datetime, timezone
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ...core.config import settings
from ...core.database import get_db
from ...core.dependencies import get_current_citizen
from ...models.user_data import UserConsent, UserDevice, UserLastLocation
from ...schemas.user_data import (
    LocationConsentUpdate,
    UserDeviceOut,
    UserLastLocationOut,
    UserLastLocationUpdate,
    UserSettingsOut,
    UserSettingsUpdate,
)
from ...schemas.v1 import DeviceMetadata, UserOut
from ...services.user_data_service import UserDataService

router = APIRouter()


@router.get("/me/settings", response_model=UserSettingsOut)
async def get_my_settings(
    current_user: UserOut = Depends(get_current_citizen),
    db: AsyncSession = Depends(get_db),
) -> UserSettingsOut:
    settings_row = await UserDataService.get_or_create_settings(db, current_user.id)
    await db.commit()
    return UserSettingsOut.model_validate(settings_row)


@router.put("/me/settings", response_model=UserSettingsOut)
async def update_my_settings(
    payload: UserSettingsUpdate,
    current_user: UserOut = Depends(get_current_citizen),
    db: AsyncSession = Depends(get_db),
) -> UserSettingsOut:
    values = payload.model_dump(exclude_unset=True)
    if values.get("live_location_during_sos") is True and not await UserDataService.has_location_consent(
        db,
        current_user.id,
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Explicit location consent is required.",
        )
    settings_row = await UserDataService.get_or_create_settings(db, current_user.id)
    for key, value in values.items():
        if value is not None:
            setattr(settings_row, key, value)
    settings_row.updated_at = datetime.now(timezone.utc)
    await db.commit()
    await db.refresh(settings_row)
    return UserSettingsOut.model_validate(settings_row)


@router.put("/me/consents/location")
async def update_location_consent(
    payload: LocationConsentUpdate,
    current_user: UserOut = Depends(get_current_citizen),
    db: AsyncSession = Depends(get_db),
):
    now = datetime.now(timezone.utc)
    db.add(
        UserConsent(
            user_id=current_user.id,
            consent_type="location",
            version=settings.TERMS_VERSION,
            accepted=payload.accepted,
            accepted_at=now,
        )
    )
    settings_row = await UserDataService.get_or_create_settings(db, current_user.id)
    settings_row.live_location_during_sos = payload.accepted
    settings_row.updated_at = now
    await db.commit()
    return {
        "accepted": payload.accepted,
        "version": settings.TERMS_VERSION,
        "recorded_at": now,
    }


@router.get("/me/devices", response_model=list[UserDeviceOut])
async def list_my_devices(
    current_user: UserOut = Depends(get_current_citizen),
    db: AsyncSession = Depends(get_db),
) -> list[UserDeviceOut]:
    devices = (
        await db.execute(
            select(UserDevice)
            .where(UserDevice.user_id == current_user.id)
            .order_by(UserDevice.last_seen_at.desc())
        )
    ).scalars().all()
    return [UserDeviceOut.model_validate(device) for device in devices]


@router.post(
    "/me/devices",
    response_model=UserDeviceOut,
    status_code=status.HTTP_200_OK,
)
async def upsert_my_device(
    payload: DeviceMetadata,
    current_user: UserOut = Depends(get_current_citizen),
    db: AsyncSession = Depends(get_db),
) -> UserDeviceOut:
    device = await UserDataService.upsert_device(db, current_user.id, payload)
    await db.commit()
    await db.refresh(device)
    return UserDeviceOut.model_validate(device)


@router.put("/me/last-location", response_model=UserLastLocationOut)
async def update_my_last_location(
    payload: UserLastLocationUpdate,
    current_user: UserOut = Depends(get_current_citizen),
    db: AsyncSession = Depends(get_db),
) -> UserLastLocationOut:
    if not await UserDataService.has_location_consent(db, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Explicit location consent is required.",
        )
    location = await UserDataService.update_last_location(
        db,
        current_user.id,
        payload.latitude,
        payload.longitude,
        payload.accuracy_m,
        payload.source,
        payload.recorded_at,
    )
    await db.commit()
    await db.refresh(location)
    return UserLastLocationOut.model_validate(location)


@router.get("/me/last-location", response_model=UserLastLocationOut)
async def get_my_last_location(
    current_user: UserOut = Depends(get_current_citizen),
    db: AsyncSession = Depends(get_db),
) -> UserLastLocationOut:
    location = await db.get(UserLastLocation, current_user.id)
    if location is None:
        raise HTTPException(status_code=404, detail="Last location not found")
    return UserLastLocationOut.model_validate(location)
