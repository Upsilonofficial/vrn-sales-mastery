# Deployment guide

> **Status (5 Dec 2026):** steps 1.2 (migrations) and pg_cron are **already done** on the live project via the Supabase connector. What remains for the owner: the Auth settings in step 1.3–1.5, the first Super Admin (step 2), and GitHub for the APK and website.

**Your Supabase project:** `ornwxdveaevijpiuuaff`, so the Project URL is `https://ornwxdveaevijpiuuaff.supabase.co`.

The project has one backend (Supabase: Postgres, Auth, Storage). The web app and the Android APK both use it. No business rule lives only in the app: permissions, data scopes, exam grading, attempts, deadlines and video validation are all enforced in the database.

```
supabase/migrations/   0001 identity + dynamic RBAC + scopes + audit, 0002 training + exam engine
supabase/tests/        end-to-end tests acting as each role (run_tests.sh)
web/                   React + TypeScript (Vite). Web and Android share this code
web/android/           Capacitor Android project
.github/workflows/     APK build + database tests on GitHub
```

## 1. Create the backend (about 15 minutes)

1. Create a free project at supabase.com. Choose region **Mumbai (ap-south-1)**.
2. Apply the database. Use **one** of these:
   - **GitHub (recommended):** add the repository secret `SUPABASE_DB_URL` (Supabase → Connect → URI, with the password). Then Actions → **Apply database migrations** → Run. It records what was applied in `schema_migrations`, so it is safe to re-run.
   - **SQL Editor:** paste `supabase/ALL_MIGRATIONS.sql` (0001–0004 in order) and press Run once.
   Do **not** run anything in `supabase/local/`; that folder is only for local tests.
   Then enable the daily job: Database → Extensions → enable `pg_cron`. In the SQL Editor, run:
   `select cron.schedule('vrn-daily', '30 3 * * *', 'select public.run_daily_jobs()');` (09:00 IST)
3. Authentication → SMTP: connect a real email sender. The built-in one is for testing only (see INFRASTRUCTURE_AND_COST_PLAN).
   Authentication → Providers → Email: keep it enabled and **enable "Confirm email"**. Under Email Templates → "Magic Link", make sure the template includes `{{ .Token }}` so new employees receive a 6-digit code. There is no SMS anywhere.
4. Authentication → URL configuration: add your web URL and `https://localhost` (Android) to the redirect URLs, so password reset links work.
5. Authentication → Sessions: set the inactivity timeout (for example, 7 days). This is the session expiry.

## 2. Create the first Super Admin

1. Open the web app and register with the owner's email (name, mobile, email, city, state → email code → password).
2. In the SQL Editor, run: `select public.bootstrap_super_admin('owner@yourdomain.com');`

This works **only while no active Super Admin exists**, and the client app cannot call it.

## 3. Run the web app

```
cd web
cp .env.example .env      # paste the Project URL and anon key (Settings → API)
npm install
npm run dev               # or: npm run build → upload web/dist to Cloudflare Pages
```

Without `.env` values, the app runs in **Demo mode**: sample data stays in the browser and a visible banner says so.

**Never** put the `service_role` key in the app or in chat.

## 4. Build the Android APK (details: ANDROID_APK_GUIDE.md)

This build environment cannot download the Android SDK, so the APK builds on GitHub:

1. Push this folder to a private GitHub repository.
2. Settings → Secrets → Actions: add `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`.
3. Actions → **Android APK** → Run. Download `vrn-sales-mastery-apk`. The debug APK installs directly on phones for internal testing.
4. For a signed release APK, also add `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`.

Alternatively, run `npm run cap:sync` and build with Android Studio.

## 5. Lockout recovery (if no Super Admin can log in)

Only someone with access to the Supabase dashboard, as the database owner, can do this:

```sql
-- confirm the situation
select id, email, status from profiles where role_key = 'super_admin';
-- reactivate a known owner account (runs as the DB owner, so the protections allow it)
update profiles set status = 'ACTIVE', sessions_revoked_at = null where email = 'owner@yourdomain.com';
insert into audit_log(event_type, module, risk, details)
values ('super_admin_recovery', 'security', 'critical', '{"by":"dashboard owner"}');
```

The owner can then reset the password through "Forgot password". Keep the Supabase dashboard login protected with two-factor authentication.

## 6. Still to do before go-live
See PROJECT_AUDIT_AND_GAP_ANALYSIS.md §5. In short: training content (needs caption files), SMTP, the Storage upload UI, the content editor, real-device APK testing.

## 7. Deploy the web app (Cloudflare Pages)
Cloudflare → Workers & Pages → Create → Pages → connect the GitHub repo.
- Root directory: `web`
- Build command: `npm ci && npm run build`
- Output directory: `dist`
- Environment variables: `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`

Add the resulting `*.pages.dev` URL (or your domain) to Supabase Auth → URL configuration.

## Testing the database

Install PostgreSQL 16 and run `./supabase/run_tests.sh`. The same tests run on every push via GitHub Actions.
