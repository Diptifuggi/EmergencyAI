from __future__ import annotations

import uuid

from sqlalchemy import (
    Boolean,
    Column,
    CheckConstraint,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
    func,
)
from sqlalchemy.dialects.postgresql import UUID

from app.core.database import Base


class UserDevice(Base):
    __tablename__ = "user_devices"
    __table_args__ = (
        UniqueConstraint("user_id", "device_id", name="uq_user_devices_user_device"),
        Index("ix_user_devices_user_id", "user_id"),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id = Column(UUID(as_uuid=True), ForeignKey("users.id"), nullable=False)
    device_id = Column(String(36), nullable=False)
    platform = Column(String(10), nullable=False)
    os_version = Column(String(128), nullable=False)
    app_version = Column(String(64), nullable=False)
    device_model = Column(String(128), nullable=False)
    push_token = Column(Text, nullable=True)
    last_seen_at = Column(DateTime(timezone=True), nullable=False)
    created_at = Column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    )


class UserSettings(Base):
    __tablename__ = "user_settings"

    user_id = Column(
        UUID(as_uuid=True),
        ForeignKey("users.id"),
        primary_key=True,
    )
    language = Column(String(10), nullable=False, default="en", server_default="en")
    cancel_countdown_seconds = Column(
        Integer,
        nullable=False,
        default=5,
        server_default="5",
    )
    vibration = Column(Boolean, nullable=False, default=True, server_default="true")
    silent_default = Column(Boolean, nullable=False, default=False, server_default="false")
    live_location_during_sos = Column(
        Boolean,
        nullable=False,
        default=False,
        server_default="false",
    )
    updated_at = Column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )


class UserConsent(Base):
    __tablename__ = "user_consents"
    __table_args__ = (
        CheckConstraint(
            "consent_type IN ('medical_sharing', 'location', 'terms')",
            name="ck_user_consents_type",
        ),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id = Column(UUID(as_uuid=True), ForeignKey("users.id"), nullable=False, index=True)
    consent_type = Column(String(32), nullable=False)
    version = Column(String(64), nullable=False)
    accepted = Column(Boolean, nullable=False)
    accepted_at = Column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    )
    ip_hash = Column(String(128), nullable=True)


class UserLastLocation(Base):
    __tablename__ = "user_last_location"
    __table_args__ = (
        CheckConstraint(
            "source IN ('sos', 'trackme', 'app')",
            name="ck_user_last_location_source",
        ),
    )

    user_id = Column(
        UUID(as_uuid=True),
        ForeignKey("users.id"),
        primary_key=True,
    )
    latitude = Column(Float, nullable=False)
    longitude = Column(Float, nullable=False)
    accuracy_m = Column(Float, nullable=True)
    source = Column(String(16), nullable=False)
    recorded_at = Column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    )


class ProfileAccessLog(Base):
    __tablename__ = "profile_access_log"
    __table_args__ = (
        CheckConstraint(
            "field_group IN ('profile', 'medical', 'contacts')",
            name="ck_profile_access_log_field_group",
        ),
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    operator_id = Column(UUID(as_uuid=True), ForeignKey("users.id"), nullable=False, index=True)
    user_id = Column(UUID(as_uuid=True), ForeignKey("users.id"), nullable=False, index=True)
    alert_id = Column(
        UUID(as_uuid=True),
        ForeignKey("sos_alerts.id", ondelete="SET NULL"),
        nullable=True,
    )
    field_group = Column(String(20), nullable=False)
    accessed_at = Column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    )
