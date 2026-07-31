# Email Verification on Registration — Design

**Date:** 2026-07-23
**Status:** Approved (pending spec review)
**Component:** `backend/accounts` + Flutter `mobile`

## Context / current state

Registration today (`accounts/serializers.py::RegisterSerializer`) collects
`phone`, `password`, `role`, `first_name`, `last_name`. It creates the user
immediately and active — there is **no email field and no verification step**.
Login is by phone + password (`PhoneTokenObtainPairView`, SimpleJWT). The only
verification concepts that exist are `is_phone_verified` (unused flag) and
`MyIDVerification` (national ID, worker-only gate).

Production DB currently holds **one user: `admin`** (superuser). The two test
users were deleted on 2026-07-23 (backup: `/root/db-backups/terrajobs-20260723-050607.sql`).

## Goal

Add **mandatory email verification** to registration: collect an email, email a
6-digit code, and keep the account unusable until the code is confirmed.

## Chosen approach — A: inactive-until-verified

Register creates the `User` with `is_active=False`; SimpleJWT already refuses
tokens to inactive users, so an unverified account cannot log in. Confirming the
code flips `is_active=True` and returns JWT tokens (auto-login).

## Backend design (`accounts`)

### 1. New model — `EmailVerification`
One row per user (`OneToOneField(User)`), regenerated on resend.

| Field | Type | Notes |
|-------|------|-------|
| `user` | OneToOneField(User, on_delete=CASCADE) | |
| `code` | CharField(6) | 6-digit numeric, zero-padded |
| `created_at` | DateTimeField(auto_now_add) | |
| `expires_at` | DateTimeField | `created_at + 10 min` |
| `attempts` | PositiveSmallIntegerField(default=0) | max 5 wrong tries |
| `last_sent_at` | DateTimeField | for 60s resend cooldown |

### 2. `User` change
Add `is_email_verified = BooleanField(default=False)` (mirrors `is_phone_verified`).
Migration also leaves existing `admin` untouched (stays active, verified flag False).

### 3. Registration (`RegisterSerializer` / `RegisterView`)
- Add `email` field: **required**, valid format, **unique** (case-insensitive;
  validated in serializer against existing users — no DB-level unique to avoid
  clashing with blank emails on legacy rows).
- `create()`: build user with `is_active=False`, save (post_save signal still
  provisions profile + wallet), then create `EmailVerification` with a fresh code
  and send the email.
- **Abandoned-registration re-try:** if the phone already belongs to an
  **inactive, unverified** user (someone registered but never confirmed), do not
  hard-error — refresh that user's submitted data + password, regenerate the code,
  and resend. A phone/email on an **active** user is rejected with `400`.
- Response: `201` `{ "detail": "Verification code sent", "phone": <phone> }`.
  **No JWT** (account not active yet).

### 4. New endpoints
- `POST /api/auth/verify-email/` — body `{ phone, code }`.
  Validates: record exists, not expired, `attempts < 5`, code matches.
  - Wrong code → increment `attempts`, `400`.
  - Expired / attempts exhausted → `400` with "request a new code".
  - Success → `user.is_active=True`, `user.is_email_verified=True`, delete the
    verification row, return `{ access, refresh }` (auto-login).
- `POST /api/auth/resend-code/` — body `{ phone }`.
  Cooldown 60s (else `429`). Regenerates code + `expires_at`, resets `attempts`,
  re-sends email.

### 5. Login
Unchanged. SimpleJWT rejects inactive users with "No active account". (Optional
nicety later: a clearer "email not verified" message.)

### 6. Email sending
`django.core.mail.send_mail`, from `DEFAULT_FROM_EMAIL` (`no-reply@devarkdev.uz`).
Subject: "TerraJobs — tasdiqlash kodi". Body: plain text with the 6-digit code and
"10 daqiqa amal qiladi". (HTML template out of scope.)

### 7. Parameters (defaults)
- Code: 6-digit numeric, `secrets.randbelow`.
- Expiry: 10 minutes.
- Max verify attempts: 5 (then resend required).
- Resend cooldown: 60 seconds.

## Mobile design (Flutter)

### Registration screen
Add an **email** field (required, format-validated) alongside phone/password/role.

### New "Email tasdiqlash" screen
Shown after a successful `register` call. Contains:
- 6-digit code input.
- **Tasdiqlash** button → `POST /verify-email/`. On success store tokens → home.
- **Qayta yuborish** button with a 60s countdown → `POST /resend-code/`.
- Inline error text (wrong/expired code, cooldown).

`lib/core/config.dart` already points at `https://api-handsman.devarkdev.uz`.

## Data flow

```
Register form (email, phone, pw, role)
   → POST /auth/register/  → User(is_active=False) + EmailVerification + email sent
   → 201 {detail, phone}
App → "Email tasdiqlash" screen
   → POST /auth/verify-email/ {phone, code}
        code OK  → is_active=True, is_email_verified=True → {access, refresh} → home
        code bad → 400 (attempts++)
   → POST /auth/resend-code/ {phone}  (60s cooldown) → new code emailed
Login (later) → phone+pw → SimpleJWT (inactive users blocked)
```

## Error handling
- Duplicate email / phone → `400` field error at register.
- Email send failure → registration still creates the inactive user; return `201`
  but log the error; user can use resend. (Avoids losing the account on a transient
  SMTP hiccup.)
- Expired or >5 attempts → must call resend.

## Existing users
Only `admin` remains (superuser, active). Unaffected — email verification applies
to new registrations only; login gates on `is_active`, not `is_email_verified`.

## Testing (backend)
- register → creates inactive user + EmailVerification, email sent (mail outbox).
- verify with correct code → active, verified, tokens returned.
- verify with wrong code → 400, attempts increment.
- verify after expiry / after 5 attempts → 400.
- resend within 60s → 429; after 60s → new code.
- duplicate email → 400.
- inactive user cannot obtain JWT via login.

## Out of scope (later)
- SMS/phone OTP.
- Password reset via email.
- HTML email templates.
- Backfilling email for the `admin` account.
