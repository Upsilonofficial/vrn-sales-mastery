# Authentication and registration test report

## Flow implemented
1. **Register:** full name, mobile (10 digits), email, city, state. `signInWithOtp` creates the Supabase Auth user with this metadata and emails a 6-digit code. No SMS anywhere.
2. **Verify:** `verifyOtp(type: 'email')`. The trigger moves the profile from EMAIL_UNVERIFIED to PENDING_APPROVAL, logs `email_verified` and notifies approvers in scope.
3. **Set password:** `updateUser({password})`. The UI requires 8+ characters with letters and numbers. `password_changed` is logged.
4. **Wait:** the gate screen shows "Waiting for approval". No internal data is reachable (RLS plus `require_active`).
5. **Admin action:** approve, reject, request correction, activate, suspend or deactivate (`admin_set_status`), assign Manager (`admin_assign_manager`), assign training (`assign_training`).
6. **Login:** email + password, with no OTP on normal login. `record_login` logs it and starts the 15-day deadline on the first login after training is assigned.
7. **Forgot password:** reset link to the verified email. The same message is shown whether or not the email exists, so accounts can't be discovered this way.
8. **Logout and session control:** logout is logged. Suspending, rejecting or deactivating an account, or changing its role, sets `sessions_revoked_at`. Any token issued before that is refused by every RPC.

## Results
| Check | Result |
|---|---|
| New user without verified email → EMAIL_UNVERIFIED | ✅ |
| Email verified → PENDING_APPROVAL, registration event logged | ✅ |
| Pending user calls `my_dashboard` → refused (ACCOUNT_NOT_ACTIVE, logged) | ✅ |
| Pending user sees only own profile | ✅ |
| Admin approves → ACTIVE, approver recorded | ✅ |
| Salesman cannot change own status or role by direct update | ✅ (column privilege denied) |
| Super Admin bootstrap works once only | ✅ |
| Suspended account's existing token refused | ✅ (by design via `sessions_revoked_at`; covered by `caller_active`) |
| 5 failed logins in 15 min → HIGH alert, account NOT locked automatically | ✅ |
| Real email delivery, link/code expiry, password reset email | 🟡 needs the live project plus custom SMTP |

## Owner settings to apply in Supabase
- Auth → Email: Confirm email **on**. Magic Link template must contain `{{ .Token }}`.
- Auth → URL configuration: add the web URL and `https://localhost` (Android).
- Auth → SMTP: connect a sender (built-in email is test-only).
- Auth → Sessions: inactivity timeout (for example, 7 days).
