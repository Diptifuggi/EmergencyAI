from __future__ import annotations

import uuid
from sqlalchemy import Boolean, Column, DateTime, ForeignKey, Index, String, Text, func
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship

from app.core.database import Base


class UserNotification(Base):
    __tablename__ = "user_notifications"
    __table_args__ = (
        Index("ix_user_notifications_user_id_is_read", "user_id", "is_read"),
    )

    id = Column(
        UUID(as_uuid=True),
        primary_key=True,
        default=uuid.uuid4,
    )

    user_id = Column(
        UUID(as_uuid=True),
        ForeignKey("users.id"),
        nullable=False,
    )

    alert_id = Column(
        "related_alert_id",
        UUID(as_uuid=True),
        ForeignKey("sos_alerts.id", ondelete="SET NULL"),
        nullable=True,
    )

    notification_type = Column("type", String(50), nullable=False)
    title = Column(String(255), nullable=False)
    message = Column("body", Text, nullable=False)
    is_read = Column(Boolean, nullable=False, default=False, server_default="false")

    created_at = Column(
        DateTime(timezone=True),
        server_default=func.now(),
        nullable=False,
    )

    user = relationship("User", foreign_keys=[user_id])
