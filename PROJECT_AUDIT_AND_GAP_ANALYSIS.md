# PROJECT AUDIT AND GAP ANALYSIS
**Project:** VRN Sales Mastery, VRN Lifestyle Pvt. Ltd.
**Updated:** 5 December 2026, end of build session 2 (complete brief, Sections 1–30, now received)

Status labels: **Tested** = implemented and verified by automated tests (TESTING_REPORT.md). **Built** = implemented and type-checked or screenshot-checked, but not yet run against the live Supabase project or a real phone. **Blocked** = waiting on something only VRN can provide. **Not built** = still to do.

## 1. Starting point
- No earlier code was available. The owner chose to start fresh on 5 Dec 2026.
- Supabase project `ornwxdveaevijpiuuaff` (PostgreSQL 17, region **ap-south-1 Mumbai**) is **live**. It replaced the first, empty Sydney project `pnmoizizmhuabvlhnvdp`, which is now paused; regions cannot be changed in place. All migrations were applied through the Supabase connector on 5 Dec 2026:
  - 38 tables, all with RLS;
  - private storage bucket;
  - daily pg_cron job at 09:00 IST;
  - security-advisor hardening.
- Two live smoke tests ran on the real database (all changes rolled back): registration triggers, approval gate, self-escalation blocked, audit immutable, training assignment, 15-day deadline, exam blocked before video, question bank unreadable, alerts and notifications. **All passed.**
- The web build is configured with the project URL and publishable key (`web/.env.production`).

## 2. Coverage by brief section

| § | Requirement | Status | Notes |
|---|---|---|---|
| 3 | Video research | **Blocked** | YouTube content is unreachable from this environment. Titles confirmed. Needs the 7 caption files from YouTube Studio. |
| 4–5 | Curriculum, scripts, MCQs (gu/hi/en), flashcards, roleplay scripts | **Blocked** | The brief forbids invented content. The schema and screens are ready to receive it. |
| 6 | One backend for web + APK | **Tested** (DB) / **Built** (apps) | |
| 7 | Premium mobile-first UI, salesman dashboard items, 5-tab nav, Manager portal, Admin command centre | **Built** | 13 screens screenshot-checked, 0 errors |
| 8 | Registration, email OTP, password, states, approval, reset, logout, session expiry/revocation | **Tested** (DB) / **Built** (UI) | Real email delivery needs SMTP |
| 9 | Dynamic RBAC, delegation, live preview, data scope, security rules, lockout recovery | **Tested** | ROLE_PERMISSION_HIERARCHY_AND_SECURITY_REPORT.md |
| 10 | Command centre metrics + drill-down + filters + CSV | **Built** | 15 metrics. Filters by status/search; filters by session/score are partial. |
| 10 | Bulk import, bulk assignment, change manager **UI** | **Not built** (UI) | DB functions exist and are tested |
| 10 | Content management **UI** + version history | Versions **tested**; editor **not built** | |
| 11 | All 15 fixed exam rules | **Tested** | |
| 12 | 100% video, resume, server validation, YouTube limitation documented | **Tested** | |
| 13 | Chapter checks + Day 1/3/7/12 revision, separate from exams | **Tested** (DB) / basic UI | |
| 14 | AI roleplay: personas, evaluation dimensions, coaching report, separate scores, cost control | Architecture **tested**; real AI **disabled** | 10 personas, scores → skill analytics. Practice is clearly marked "Simulated". |
| 15 | Market assignments + Manager approval gate | **Tested** | Photo/audio upload UI not wired (storage policies tested) |
| 16 | Activity monitoring, append-only, suspicious detection, LOW/MEDIUM/HIGH alerts, review/notes/resolve/escalate, no auto-punishment, no personal monitoring | **Tested** + UI **built** | |
| 17 | 8 skill categories, separate sources, trends, recommendations, TRAINING CERTIFIED vs MARKET READY | **Tested** + UI **built** | Market Ready only by a Manager, with a note and evidence |
| 18 | 5 badges, monthly leaderboard by improvement, manager recognition | **Tested** + UI **built** | |
| 19 | 30/60/90-day follow-ups, new product / strategy / refresher programmes | **Tested** (DB) | `programmes.kind`. Follow-up rules are configurable. |
| 20 | In-app notifications for all listed events, announcements by audience, read/unread, reminders | **Tested** + UI **built** | Push disabled until approved |
| 21 | Normalised schema, constraints, indexes, transactions, RLS | **Tested** | DATABASE_SCHEMA.md maps the brief's entity names |
| 22 | Rate limiting, protected storage, signed URLs, privacy notice and consent, retention | **Tested** (DB) / **Built** (notice) | Signed-URL call to be wired with the upload UI |
| 23 | APK API 26+, FLAG_SECURE, watermark, signing, guides | **Built** | APK not built yet (needs GitHub). **No device testing yet.** |
| 24 | Infrastructure and cost plan | **Done** | INFRASTRUCTURE_AND_COST_PLAN.md |
| 25 | Backups, restore test, version history | Local restore **tested**; scheduled job **built** | Live run pending secrets |
| 27 | Acceptance tests | See TESTING_REPORT.md | Device and live sync tests pending |
| 28 | 14 documentation files | **Done** | Test reports state honestly what was not tested |

## 3. Test totals
45 SQL assertions + 24 exam-flow checks + 54 phase-2 checks, all passing, plus a backup/restore verification. Bugs found by the tests and fixed are listed in TESTING_REPORT.md.

## 4. Honest limitations
- YouTube embeds cannot prove a person watched. Server-side segment timing stops skipping and faked requests, nothing more.
- FLAG_SECURE is not 100%. It does not stop external cameras, rooted phones or modified Android builds.
- Demo mode exists only for design review. It is labelled and is not a security boundary.
- Nothing has run against the live Supabase project or on a real phone yet.

## 5. Needed from VRN (in order)
1. ~~Supabase key and migrations~~ **Done via the connector.**
2. **Supabase Auth settings** (connector cannot change these): Confirm email on, `{{ .Token }}` in the Magic Link template, redirect URLs, custom SMTP.
3. **First Super Admin:** add your user in Supabase → Authentication → Users → Add user (auto-confirm). Claude then promotes it with `bootstrap_super_admin`.
4. **GitHub repository** `vrn-sales-mastery` created by you, with Claude App access (the connector cannot create repositories). Needed for the APK and the website.
5. **The 7 caption files (.srt)**, to unblock all training content.
6. **Release signing key** (ANDROID_APK_GUIDE §3) and a **backup passphrase**.
7. **Approval decisions:** Supabase Pro at launch; optionally AI voice, push notifications, private video hosting.

## 6. Next build steps (no VRN input needed)
Content editor (programmes, sessions, chapters, question bank with CSV import), bulk employee import and bulk training assignment, photo/audio upload with signed URLs, and a session/score filter on the command centre.
