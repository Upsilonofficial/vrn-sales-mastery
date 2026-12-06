# VRN Sales Mastery

Sales training, examination and field-performance platform for **VRN Lifestyle Pvt. Ltd.** (Evair, Upsilon).
It has one backend, a web app, an Android app built from the same code, an Admin Panel and a Manager Portal.

| What | Where |
|---|---|
| Database: tables, rules, security, exam engine | `supabase/migrations/0001…0004` (also combined in `supabase/ALL_MIGRATIONS.sql`) |
| Automated tests (run as each role) | `supabase/run_tests.sh` → 3 suites, 130+ checks |
| Web app + Android app code | `web/` (React + TypeScript + Vite, Capacitor Android in `web/android/`) |
| Build, backup, migrate on GitHub | `.github/workflows/` |
| Backup verification script | `ops/verify_restore.sh` |

## Start here
1. **DEPLOYMENT_GUIDE.md**: set up Supabase, the first Super Admin, the web app and the APK.
2. **PROJECT_AUDIT_AND_GAP_ANALYSIS.md**: what is done, what is tested, and what is still blocked.
3. **ANDROID_APK_GUIDE.md**: install, signing, key backup.

## Status in one paragraph
The database, permission system, exam engine, analytics, alerts, notifications, privacy and storage rules are built and pass automated tests on PostgreSQL 16.
The web screens are built and checked in screenshots, and run today in clearly-labelled **demo mode**.
Going live needs four things from VRN:
- the Supabase anon key;
- the database migrations applied;
- a GitHub repository (for the APK build);
- the video caption files, so the real training content can be written. No training content has been invented.

## Documents
ARCHITECTURE, DATABASE_SCHEMA, DEPLOYMENT_GUIDE, ANDROID_APK_GUIDE, INFRASTRUCTURE_AND_COST_PLAN, SECURITY_CHECKLIST, TESTING_REPORT, BACKUP_AND_RECOVERY, PROJECT_AUDIT_AND_GAP_ANALYSIS, VIDEO_RESEARCH_AND_CONTENT_COMPLETION_REPORT, AUTHENTICATION_AND_REGISTRATION_TEST_REPORT, PREMIUM_UX_SECURITY_AND_ACTIVITY_AUDIT, ROLE_PERMISSION_HIERARCHY_AND_SECURITY_REPORT
