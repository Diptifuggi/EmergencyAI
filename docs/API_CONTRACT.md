# API Contract

## Citizen registration

`POST /api/v1/auth/register` accepts JSON fields `username`, `email`, `password`,
`confirm_password`, `full_name`, `phone`, optional `alternate_phone`,
`guardian_phone`, `guardian_relation`, `address`, `age`, `blood_group`,
`allergies`, `medical_history`, `medical_consent`, `location_consent`,
`terms_accepted`, and `terms_version`. Optional `device_metadata` includes a
client-generated UUID `device_id`, `platform`, `os_version`, `app_version`,
`device_model`, and optional `push_token`.

- Phone fields may be entered as 10 Indian mobile digits or with `+91`; clients
  should trim and normalize them to `+91` followed by 10 digits. The three
  supplied contact numbers must be different.
- `blood_group` is one of `A+`, `A-`, `B+`, `B-`, `AB+`, `AB-`, `O+`, `O-`,
  or `unknown`. `guardian_relation` is free text, 2–50 characters.
- `alternate_phone` may be `null` or empty. When supplied, it must differ from
  the primary and guardian phone numbers.
- Medical sharing is a separate optional consent. Allergies and medical history
  are stored only when `medical_consent` is true; otherwise they are not saved.
- Location sharing is a separate optional consent. It is never inferred from
  operating-system location permission. TrackMe and the last-location endpoint
  require an accepted location-consent record. A one-time location submitted
  with an SOS is part of that user-initiated emergency request.
- When `ENFORCE_TERMS=true` (the default), registration requires
  `terms_accepted: true` and `terms_version` equal to the configured
  `TERMS_VERSION` (`2026-12-v1` by default). `device_metadata` is optional;
  absent metadata creates no device row.
- Passwords must contain at least 8 characters, including an uppercase letter,
  a lowercase letter, and a digit. The confirmation must match.
- `full_name` is trimmed and limited to 2–80 characters.

Successful requests return `201`. Duplicate email, username, or phone requests
return `409`. Registration validation errors return `422` with this shape:

```json
{
  "code": "validation_error",
  "message": "Registration data is invalid.",
  "fields": [
    { "field": "phone", "message": "Invalid Indian phone number." }
  ]
}
```

The `fields` array contains field names and user-facing messages only; rejected
values are not logged. Errors without an associated field use `"request"`.

Authenticated user-data endpoints include `/api/v1/users/me/settings`,
`/api/v1/users/me/consents/location`, `/api/v1/users/me/devices`, and
`/api/v1/users/me/last-location`. Existing emergency-contact and notification
endpoints remain under `/api/v1/users/me/`.
