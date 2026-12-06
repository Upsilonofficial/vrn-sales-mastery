# Security checklist

✅ = implemented and covered by an automated test · 🟡 = implemented, needs live/device verification · ⬜ = owner action required

### Authentication
- ✅ Email OTP registration (no SMS). Password set after verification. New accounts stay PENDING_APPROVAL.
- ✅ Inactive, pending, rejected and suspended accounts are blocked from every internal RPC (`require_active`)
- ✅ Session revocation (`sessions_revoked_at` vs token `iat`). Suspending an account revokes its sessions.
- 🟡 Supabase Auth email delivery: needs custom SMTP for production (see INFRASTRUCTURE_AND_COST_PLAN)
- ⬜ Set the session inactivity timeout in Supabase Auth settings
- ⬜ Two-factor login on the Supabase and GitHub owner accounts

### Authorisation and data
- ✅ RLS on all 38 tables. Writes go through checked functions only.
- ✅ Learners can never read the question bank or correct answers. Grading is server-side.
- ✅ Salesmen cannot read other employees' data, change scores or attempts, unlock sessions, approve their own work, or reach admin functions
- ✅ Delegation limited to the delegator's own scope. No self-escalation.
- ✅ Append-only audit log. Every permission change is logged with before/after values.

### Abuse and monitoring
- ✅ Rate limits: video heartbeats 120/min, exam start and submit 20/min, uploads 30/hour, announcements 10/hour, failed-login reports 30 per 15 minutes per email
- ✅ Alerts for: privilege escalation, exam manipulation, training-skip attempts, suspicious video jumps, repeated failed logins (5 in 15 minutes), automation, inactive-account access. They are deduplicated, carry a LOW/MEDIUM/HIGH risk level, and go to a person for review, notes, resolution or escalation. Nothing happens automatically to the employee.
- ✅ Only VRN app activity is monitored. No personal WhatsApp, calls, browsing, microphone or camera monitoring. The privacy notice says so.

### Files and media
- ✅ Private bucket. Uploads only into your own folder. Readers must be the owner or an authorised reviewer in scope.
- 🟡 Short-lived signed URLs (5 minutes) via `createSignedUrl` when the upload UI is connected
- ✅ Recording needs privacy consent. Recordings carry a retention expiry (90 days, configurable).
- ⬜ Schedule recording clean-up (service role) once storage is in use

### Android
- 🟡 FLAG_SECURE on the whole window: blocks standard screenshots and recording, and hides the recent-apps preview. Not 100%: external cameras, rooted or modified devices can bypass it.
- ✅ Per-user watermark over videos and exams
- ✅ `allowBackup=false` (app data is not copied to cloud backups). Release signing keys come from CI secrets only.
- ⬜ Real-device test (see ANDROID_APK_GUIDE)

### Secrets
- ✅ Only the anon key goes into the web build and APK. The service-role key is never used in client code.
- ✅ CI secrets: `VITE_SUPABASE_*`, `SUPABASE_DB_URL`, `BACKUP_PASSPHRASE`, `ANDROID_*`. `.gitignore` excludes `.env` and keystores.
- ⬜ Never paste the database password or service-role key into chat or email
