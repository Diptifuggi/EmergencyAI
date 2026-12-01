from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, Field


class UserSettingsUpdate(BaseModel):
    language: str | None = Field(None, min_length=2, max_length=10)
    cancel_countdown_seconds: int | None = Field(None, ge=0, le=60)
    vibration: bool | None = None
    silent_default: bool | None = None
    live_location_during_sos: bool | None = None


class UserSettingsOut(BaseModel):
    user_id: UUID
    language: str
    cancel_countdown_seconds: int
    vibration: bool
    silent_default: bool
    live_location_during_sos: bool
    updated_at: datetime

    model_config = {"from_attributes": True}


class UserDeviceOut(BaseModel):
    id: UUID
    device_id: UUID
    platform: str
    os_version: str
    app_version: str
    device_model: str
    last_seen_at: datetime
    created_at: datetime

    model_config = {"from_attributes": True}


class LocationConsentUpdate(BaseModel):
    accepted: bool


class UserLastLocationUpdate(BaseModel):
    latitude: float = Field(..., ge=-90, le=90)
    longitude: float = Field(..., ge=-180, le=180)
    accuracy_m: float | None = Field(None, ge=0)
    source: Literal["sos", "trackme", "app"]
    recorded_at: datetime | None = None


class UserLastLocationOut(BaseModel):
    user_id: UUID
    latitude: float
    longitude: float
    accuracy_m: float | None
    source: Literal["sos", "trackme", "app"]
    recorded_at: datetime

    model_config = {"from_attributes": True}
