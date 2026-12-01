from __future__ import annotations
            # Older rows may predate the persisted status column.
from datetime import datetime
from typing import Any
from uuid import UUID
            # Fall back to coordinates for records created before this migration.
from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from ..core.language import bcp47_language


class EmergencyCallTextCreate(BaseModel):
    """Create a text-only emergency report. Extra fields are ignored for forward compatibility."""

    model_config = ConfigDict(extra="ignore")

    text: str = Field(..., min_length=1, max_length=10000)
    language: str = Field(
        ...,
        min_length=2,
        max_length=35,
        pattern=r"^(?:auto|[A-Za-z]{2,3}(?:-[A-Za-z0-9]+)*)$",
    )
    latitude: float | None = Field(default=None, ge=-90, le=90)
    longitude: float | None = Field(default=None, ge=-180, le=180)
    location_accuracy: float | None = Field(default=None, ge=0)
    location_timestamp: datetime | None = None
    location_address: str | None = Field(default=None, max_length=1000)
    source: str = Field(default="flutter", min_length=1, max_length=50)
    priority: str = Field(default="normal", min_length=1, max_length=35)
    client_metadata: dict[str, Any] | None = None

    @field_validator("text", "language", "source", "priority")
    @classmethod
    def strip_values(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("must not be empty")
        return value


class EmergencyCallManualCreate(BaseModel):
    """Persist an operator-entered call shell without inventing a transcript."""

    model_config = ConfigDict(extra="ignore")

    caller_name: str = Field(..., min_length=1, max_length=200)
    caller_phone: str = Field(..., min_length=1, max_length=50)
    started_at: datetime | None = None
    latitude: float | None = Field(default=None, ge=-90, le=90)
    longitude: float | None = Field(default=None, ge=-180, le=180)
    location_address: str | None = Field(default=None, max_length=1000)
    source: str = Field(default="react_operator", min_length=1, max_length=50)

    @field_validator("caller_name", "caller_phone", "source")
    @classmethod
    def strip_manual_values(cls, value: str) -> str:
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("must not be empty")
        return cleaned


class EmergencyCallUpdate(BaseModel):
    """Partial update — only provided fields are changed. Safe for future clients."""

    model_config = ConfigDict(extra="ignore")

    transcription: str | None = Field(default=None, max_length=10000)
    text_content: str | None = Field(default=None, max_length=10000)
    status: str | None = Field(default=None, min_length=1, max_length=35)
    priority: str | None = Field(default=None, min_length=1, max_length=35)
    language: str | None = Field(default=None, min_length=2, max_length=35)
    latitude: float | None = Field(default=None, ge=-90, le=90)
    longitude: float | None = Field(default=None, ge=-180, le=180)
    location_accuracy: float | None = Field(default=None, ge=0)
    location_timestamp: datetime | None = None
    location_address: str | None = Field(default=None, max_length=1000)
    client_metadata: dict[str, Any] | None = None

    @field_validator(
        "transcription",
        "text_content",
        "status",
        "priority",
        "language",
        "location_address",
    )
    @classmethod
    def strip_optional(cls, value: str | None) -> str | None:
        if value is None:
            return None
        value = value.strip()
        return value or None


class LocationResponse(BaseModel):
    model_config = ConfigDict(extra="ignore")

    latitude: float | None = None
    longitude: float | None = None
    accuracy_meters: float | None = None
    captured_at: datetime | None = None
    location_available: bool
    status: str
    address_status: str = "unavailable"
    reason: str | None = None


class EmergencyCallOut(BaseModel):
    model_config = ConfigDict(from_attributes=True, extra="ignore")

    id: UUID
    user_id: UUID | None = None
    alternate_phone: str | None = None
    call_type: str
    text_content: str | None = None
    requested_language: str | None = None
    language: str | None = None
    status: str
    priority: str
    audio_file_path: str | None = None
    original_audio_filename: str | None = None
    audio_content_type: str | None = None
    audio_file_size: int | None = None
    audio_url: str | None = None
    transcription: str | None = None
    source: str | None = None
    client_metadata: dict[str, Any] | None = None
    latitude: float | None = None
    longitude: float | None = None
    location_accuracy: float | None = None
    location_timestamp: datetime | None = None
    location_address: str | None = None
    location_address_status: str = "unavailable"
    location_status: str = "unavailable"
    map_snapshot_available: bool = False
    map_snapshot_filename: str | None = None
    map_snapshot_content_type: str | None = None
    map_snapshot_size: int | None = None
    map_snapshot_url: str | None = None
    created_at: datetime
    updated_at: datetime
    location: LocationResponse | None = None

    @field_validator("language", mode="before")
    @classmethod
    def normalize_language(cls, value: Any) -> Any:
        if value is None or str(value).strip().lower() == "auto":
            return value
        return bcp47_language(str(value)) or value

    @field_validator("requested_language", mode="before")
    @classmethod
    def normalize_requested_language(cls, value: Any) -> Any:
        if value is None or str(value).strip().lower() == "auto":
            return value
        return bcp47_language(str(value)) or value

    @model_validator(mode="before")
    @classmethod
    def populate_location(cls, data: Any) -> Any:
        if isinstance(data, dict):
            # Check if already populated
            if "location" in data and data["location"] is not None:
                return data
            lat = data.get("latitude")
            lon = data.get("longitude")
            acc = data.get("location_accuracy")
            ts = data.get("location_timestamp")
            meta = data.get("client_metadata") or {}
            location_status = data.get("location_status") or (
                "captured" if lat is not None and lon is not None else "unavailable"
            )
            # Older rows may predate the persisted status column.
            if lat is not None and lon is not None:
                data["location"] = {
                    "latitude": lat,
                    "longitude": lon,
                    "accuracy_meters": acc,
                    "captured_at": ts,
                    "location_available": True,
                    "status": location_status,
                    "address_status": data.get("location_address_status", "unavailable"),
                }
            else:
                reason = meta.get("location_error") if isinstance(meta, dict) else None
                data["location"] = {
                    "location_available": False,
                    "status": location_status,
                    "reason": reason if isinstance(reason, str) and reason.strip() else None,
                }
        else:
            # Check if already populated
            if getattr(data, "location", None) is not None:
                return data
            lat = getattr(data, "latitude", None)
            lon = getattr(data, "longitude", None)
            acc = getattr(data, "location_accuracy", None)
            ts = getattr(data, "location_timestamp", None)
            meta = getattr(data, "client_metadata", None) or {}
            location_status = getattr(data, "location_status", None) or (
                "captured" if lat is not None and lon is not None else "unavailable"
            )
            # Fall back to coordinates for records created before this migration.
            if lat is not None and lon is not None:
                data.location = LocationResponse(
                    latitude=lat,
                    longitude=lon,
                    accuracy_meters=acc,
                    captured_at=ts,
                    location_available=True,
                    status=location_status,
                    address_status=getattr(data, "location_address_status", "unavailable"),
                )
            else:
                reason = meta.get("location_error") if isinstance(meta, dict) else None
                data.location = LocationResponse(
                    location_available=False,
                    status=location_status,
                    reason=reason if isinstance(reason, str) and reason.strip() else None,
                )
        return data


class EmergencyCallListOut(BaseModel):
    """Paginated list envelope — stable shape when filters/fields grow later."""

    model_config = ConfigDict(extra="ignore")

    items: list[EmergencyCallOut]
    total: int
    limit: int
    offset: int
    api_version: str = "v1"
