# Testing report

**Date:** 5 December 2026. **Environment:** PostgreSQL 16.15 (local, with a Supabase compatibility stub for `auth` and `storage`), Chromium via Playwright.
**How to rerun:** `./supabase/run_tests.sh` (also runs on every push in GitHub Actions).

## Summary
| Suite | Checks | Result |
|---|---|---|
| `rbac_and_exam_tests.sql`: registration states, approval, escalation, delegation, data scope, last Super Admin, immutable audit, deadline, no skipping | 45 assertions | ✅ pass |
| `exam_flow_test.py`: video completion, exam rules, lockout, 4th attempt, randomisation, assignment gate | 24 | ✅ pass |
| `phase2_test.py`: alerts, analytics, statuses, badges, leaderboard, follow-ups, announcements, settings, rate limits, consent, private storage, manager portal | 54 | ✅ pass |
| Backup → restore → verify (`ops/verify_restore.sh`) | 9 tables + functions + immutability | ✅ pass |
| Web app: TypeScript strict build | — | ✅ pass |
| Web app: screenshots at 390 px and 1440 px, 0 console errors, no horizontal overflow on any salesman page | 14 screens | ✅ pass (demo mode) |

## Live verification on Supabase (5 Dec 2026)
Run on project `ornwxdveaevijpiuuaff` (Mumbai) through the Supabase connector. The same checks also passed earlier on the replaced Sydney project. Each test ran inside a block that rolled everything back.

| Check | Result |
|---|---|
| 38 tables, all RLS; private bucket; 3 storage policies; 2 auth triggers | ✅ |
| anon cannot call `start_exam`; anon can call only `report_failed_login`; no client column grant on `role_key` | ✅ |
| Signup via real `auth.users` → EMAIL_UNVERIFIED → verify → PENDING_APPROVAL | ✅ |
| Pending user: dashboard blocked, 0 questions readable, self-grant refused, role update denied | ✅ |
| Super Admin approves, assigns training; metrics scoped; internal helpers not callable | ✅ |
| Salesman: login starts the 15-day deadline, exam blocked before video, sees only own profile, gets notifications | ✅ |
| Alert raised for the blocked attempt; audit log update blocked | ✅ |
| Supabase security advisor: trigger/helper functions removed from the API, search_path fixed. Remaining notes are by design: definer RPCs with internal checks, and the rate-limited anon failed-login report. | ✅ |

## Acceptance checklist (brief Section 27)
Legend: ✅ tested and passing · 🟡 built, not yet testable here · ⬜ not built / blocked

**Registration:**
- ✅ account states move correctly (unverified → pending → active)
- ✅ pending, rejected and suspended users are blocked
- ✅ admin approval works
- ✅ admins receive the "new registration" notification
- 🟡 real email OTP delivery: needs live Supabase plus SMTP

**Dynamic permissions:**
- ✅ Super Admin grants and revokes individual permissions
- ✅ Manager sees only their own team
- ✅ Admin cannot grant beyond delegation rights
- ✅ backend blocks unauthorised calls
- ✅ revoked permissions stop working
- ✅ every change is audited
- ✅ last Super Admin is protected
- 🟡 "Admin sees only authorised menus": the menu is computed from effective permissions (screenshot-checked in demo); live check pending

**Training:**
- ✅ assigned training appears
- ✅ progress saves and resumes
- ✅ incomplete video blocks the exam
- ✅ exactly 10 questions
- ✅ 8/10 passes and 7/10 fails
- ✅ 3 failures lock the session
- ✅ 4th attempt needs approval
- ✅ a failed attempt forces a full rewatch
- ✅ randomised questions and options
- ✅ sequential unlock
- ✅ deadline starts at first login
- 🟡 real YouTube playback: embed built, not yet run live

**Assignments:**
- ✅ mandatory assignment blocks the next session
- ✅ Manager review works
- ✅ approval unlocks the next session
- ✅ rejection and resubmission states
- ✅ storage folder isolation
- 🟡 actual photo/audio upload UI: policies are tested, but the upload button is not wired to Storage yet

**Synchronisation (web ↔ Android):**
- 🟡 Architecture guarantees it: one database, one API. Not testable until the APK is built and connected.

**Security:**
- ✅ another employee's data is inaccessible
- ✅ correct answers are not exposed
- ✅ admin APIs are protected
- ✅ private media is not readable by others
- ✅ security events are logged
- ✅ paid services stay disabled
- 🟡 screenshot and recording protection: FLAG_SECURE is in place, needs a device test

**Real-device testing:** ⬜ **Not performed.** The APK has not been built yet (needs the GitHub repository). See ANDROID_APK_GUIDE §7 for the plan.

## Bugs found by the tests and fixed during the build
1. **Audit rows were lost on denial.** Postgres rolls back the log written before a `raise`. Fixed with savepoint handlers; denials are now logged.
2. **Profile creation trigger failed.** The status needed an explicit enum cast. Fixed.
3. **`skill_summary` nested aggregate error.** Rewritten with a grouped subquery.
4. **Rate-limit log rolled back.** The limiter now returns false instead of raising.
5. **Mobile overflow on the Performance page.** Grid tracks now use `minmax(0,1fr)`.
