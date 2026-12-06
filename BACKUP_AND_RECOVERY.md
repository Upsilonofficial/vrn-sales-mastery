# Backup and recovery

## What exists
| Layer | Mechanism | Status |
|---|---|---|
| Database (free plan) | GitHub Actions **Database backup** workflow: daily `pg_dump` → restore into a scratch Postgres → row-count and function checks → AES-256 encrypted with `BACKUP_PASSPHRASE` → artifact kept 30 days | Built. Runs once `SUPABASE_DB_URL` and `BACKUP_PASSPHRASE` secrets exist. |
| Database (Pro plan) | Supabase daily backups, 7-day retention | Available after upgrade |
| Code and migrations | Git history; `supabase/migrations` are ordered and tracked in `schema_migrations` | ✅ |
| Training content history | `content_versions` keeps every previous version of programmes, sessions, chapters, questions and assignments | ✅ tested |
| App versions | Git tags + release notes in ANDROID_APK_GUIDE | Tag at each release |
| Uploaded files | Supabase Storage. Not covered by pg_dump. | ⬜ Add a storage export when uploads go live |

## Restore test: performed 5 December 2026
`ops/verify_restore.sh` on the local test database (PostgreSQL 16):

```
backup: 236K, archive readable: yes
profiles        source=7   restored=7   OK
audit_log       source=89  restored=89  OK
exam_attempts   source=5   restored=5   OK
session_progress, skill_assessments, security_alerts, permissions (88), role_permissions, questions: all OK
functions restored: 76 · audit immutability: intact
RESTORE TEST PASSED
```
This proves the backup format and the restore procedure work. **It has not yet been run against the real Supabase project.** Do not treat backups as reliable until the first scheduled run shows "RESTORE TEST PASSED".

## How to restore (disaster recovery)
1. Download the latest `vrn-db-backup` artifact from GitHub Actions.
2. Decrypt it: `gpg -d vrn-YYYY-MM-DD.dump.gpg > vrn.dump` (enter the passphrase).
3. Create a **new** Supabase project. Don't overwrite the damaged one until the restore is checked.
4. Restore: `pg_restore --no-owner --no-privileges --dbname "$NEW_DB_URL" --schema=public vrn.dump`
5. Run `ops/verify_restore.sh` against old and new (if the old one is reachable), or check the counts by hand.
6. Point the app at the new project: update `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`, rebuild the web app and APK.
7. Users must reset their passwords if `auth` was not restored. On Pro, use Supabase's own restore for auth.

## Keep the passphrase safe
Store `BACKUP_PASSPHRASE` in the company password manager, separately from GitHub. Without it the backups cannot be opened.
