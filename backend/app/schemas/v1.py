from typing import Optional
from pydantic import BaseModel, EmailStr, Field, ValidationInfo, field_validator, model_validator
from datetime import datetime
from uuid import UUID

from app.core.security import validate_password_length, validate_password_policy
from app.schemas.sos import VALID_BLOOD_GROUPS, normalize_indian_phone


# ==================== Authentication Schemas ====================

class Token(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in: int


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in: int


class LoginRequest(BaseModel):
    email: EmailStr
    password: str


class DeviceMetadata(BaseModel):
    device_id: UUID
    platform: str = Field(..., min_length=1, max_length=10)
    os_version: str = Field(..., min_length=1, max_length=128)
    app_version: str = Field(..., min_length=1, max_length=64)
    device_model: str = Field(..., min_length=1, max_length=128)
    push_token: Optional[str] = None


class RegisterRequest(BaseModel):
    username: str = Field(..., min_length=2, max_length=100)
    email: EmailStr
    password: str = Field(..., min_length=8)
    confirm_password: str = Field(..., min_length=8)
    role_name: Optional[str] = "Operator"
    full_name: str = Field(..., min_length=2, max_length=80)
    phone: str
    guardian_phone: str
    alternate_phone: Optional[str] = None
    guardian_relation: str = Field(..., min_length=2, max_length=50)
    address: str = Field(..., min_length=10, max_length=500)
    age: int = Field(..., ge=1, le=120)
    blood_group: str
    allergies: Optional[str] = Field(None, max_length=1000)
    medical_history: Optional[str] = Field(None, max_length=1000)
    medical_consent: bool = False
    location_consent: bool = False
    terms_accepted: Optional[bool] = None
    terms_version: Optional[str] = Field(None, max_length=64)
    device_metadata: Optional[DeviceMetadata] = None

    @field_validator("password")
    @classmethod
    def validate_password(cls, value: str) -> str:
        validate_password_policy(value)
        return value

    @field_validator("confirm_password")
    @classmethod
    def validate_confirm_password_length(cls, value: str) -> str:
        validate_password_length(value)
        return value

    @field_validator("full_name")
    @classmethod
    def validate_full_name(cls, v: str) -> str:
        clean = v.strip()
        if len(clean) < 2 or len(clean) > 80:
            raise ValueError("Full name must be between 2 and 80 characters")
        return clean

    @field_validator("guardian_relation")
    @classmethod
    def validate_guardian_relation(cls, v: str) -> str:
        clean = v.strip()
        if len(clean) < 2:
            raise ValueError("Guardian relation is required (min 2 characters)")
        return clean

    @field_validator("address")
    @classmethod
    def validate_address(cls, v: str) -> str:
        clean = v.strip()
        if len(clean) < 10:
            raise ValueError("Address must be at least 10 characters")
        return clean

    @field_validator("allergies", "medical_history")
    @classmethod
    def validate_medical_text(cls, v: Optional[str]) -> Optional[str]:
        if v is None:
            return None
        clean = v.strip()
        return clean or None

    @field_validator("phone", "alternate_phone", "guardian_phone")
    @classmethod
    def validate_indian_phones(cls, v: Optional[str]) -> Optional[str]:
        normalized = normalize_indian_phone(v)
        if v and not normalized:
            raise ValueError("Phone number is required")
        return normalized

    @field_validator("alternate_phone")
    @classmethod
    def validate_alternate_phone(
        cls, value: Optional[str], info: ValidationInfo
    ) -> Optional[str]:
        if value is not None and value in {
            info.data.get("phone"),
            info.data.get("guardian_phone"),
        }:
            raise ValueError("Alternate phone must differ from phone and guardian phone")
        return value

    @field_validator("blood_group")
    @classmethod
    def validate_blood_group(cls, v: str) -> str:
        clean = v.strip()
        if clean not in VALID_BLOOD_GROUPS:
            raise ValueError(
                f"Invalid blood group. Choose one of: {sorted(VALID_BLOOD_GROUPS)}"
            )
        return clean

    @model_validator(mode="after")
    def validate_cross_fields(self) -> "RegisterRequest":
        if self.password != self.confirm_password:
            raise ValueError("Passwords do not match")
        phones = [p for p in (self.phone, self.alternate_phone, self.guardian_phone) if p]
        if len(set(phones)) != len(phones):
            raise ValueError(
                "Phone, alternate phone, and guardian phone must be different"
            )
        return self


class ChangePasswordRequest(BaseModel):
    old_password: str = Field(..., min_length=8)
    new_password: str = Field(..., min_length=8)
    confirm_password: str = Field(..., min_length=8)

    @field_validator("old_password", "confirm_password")
    @classmethod
    def validate_password_lengths(cls, value: str) -> str:
        validate_password_length(value)
        return value

    @field_validator("new_password")
    @classmethod
    def validate_new_password(cls, value: str) -> str:
        validate_password_policy(value)
        return value


class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class ResetPasswordRequest(BaseModel):
    token: str
    new_password: str = Field(..., min_length=8)
    confirm_password: str = Field(..., min_length=8)

    @field_validator("new_password")
    @classmethod
    def validate_new_password(cls, value: str) -> str:
        validate_password_policy(value)
        return value

    @field_validator("confirm_password")
    @classmethod
    def validate_confirm_password_length(cls, value: str) -> str:
        validate_password_length(value)
        return value


# ==================== User Schemas ====================

class UserOut(BaseModel):
    id: UUID
    username: str
    email: EmailStr
    role_name: str
    is_active: bool
    created_at: datetime

    model_config = {"from_attributes": True}


class UserCreate(BaseModel):
    username: str = Field(..., min_length=3, max_length=100)
    email: EmailStr
    password: str = Field(..., min_length=8)
    role_name: Optional[str] = 'Operator'
    is_active: Optional[bool] = True

    @field_validator("password")
    @classmethod
    def validate_password(cls, value: str) -> str:
        validate_password_policy(value)
        return value


class UserUpdate(BaseModel):
    username: Optional[str] = None
    email: Optional[EmailStr] = None
    role_name: Optional[str] = None
    is_active: Optional[bool] = None


# ==================== Call Schemas ====================

class CallOut(BaseModel):
    id: Optional[str]
    started_at: Optional[datetime]
    duration_seconds: Optional[int]


class IncidentOut(BaseModel):
    id: Optional[str]
    title: str
    created_at: Optional[datetime]


class UploadOut(BaseModel):
    filename: str
    content_type: Optional[str]


__all__ = [
    "Token",
    "TokenResponse",
    "LoginRequest",
    "DeviceMetadata",
    "RegisterRequest",
    "ChangePasswordRequest",
    "ForgotPasswordRequest",
    "ResetPasswordRequest",
    "UserOut",
    "UserCreate",
    "UserUpdate",
    "CallOut",
    "IncidentOut",
    "UploadOut",
]
