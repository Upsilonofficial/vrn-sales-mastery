# Architecture

```
 Salesman phone (APK)      Browser (web)          Manager / Admin (web or APK)
        │                       │                          │
        └──────────── one React + TypeScript app (web/) ───┘
                     │  HTTPS, anon key + user JWT only
                     ▼
            Supabase (one project, Mumbai region)
   ┌───────────┬───────────────────────────┬─────────────────────────┐
   │ Auth      │ PostgreSQL                │ Storage (private bucket) │
   │ email OTP │ • tables + Row Level Sec. │ submissions/{user}/...   │
   │ password  │ • SECURITY DEFINER RPCs   │ policies call            │
   │ reset     │   (all business rules)    │ can_open_media()         │
   │           │ • append-only audit_log   │ signed URLs, 5 min       │
   │           │ • triggers: alerts,       │                          │
   │           │   notifications, analytics│                          │
   │           │ • pg_cron daily job       │                          │
   └───────────┴───────────────────────────┴─────────────────────────┘
        ▲                         ▲
   GitHub Actions: APK build · DB tests · migrations · encrypted daily backup + restore test
```

## Decisions and why

| Decision | Reason |
|---|---|
| Rules live in Postgres functions, not the app | The brief requires backend enforcement. One rule set protects the web app, the APK and anyone calling the API directly. |
| Client gets only the anon key | Every call runs as the signed-in user under RLS. The service-role key never ships in the web build or APK. |
| Denials return `{ok:false}` from an exception handler | Postgres rolls back everything after a `raise`, including the audit row. A savepoint handler keeps the security log. |
| One codebase, Capacitor for Android | Web and APK share code, auth and database (the brief forbids separate databases). Capacitor gives native access for FLAG_SECURE. |
| Hash routing in the app | Works offline inside the APK with no server rewrites. |
| Demo mode when no keys are set | The design can be reviewed before the backend exists. A banner says so on every screen. |
| Fixed exam rules are SQL constants, not settings | The brief says they must not change, so no admin screen can change them. |

## Request flow: official exam
1. The salesman opens a session. `video_heartbeat` is called every 5 seconds while the video plays. The server credits only real elapsed time, in 5-second segments.
2. When every segment is played, `video_completed` is logged and a notification says the exam is ready.
3. `start_exam` checks: account active, session unlocked, video done in this cycle, attempts left. It picks 10 random questions, shuffles the options and stores the order. It returns no answers.
4. `submit_exam` maps the displayed choices back to the original options, grades, and updates attempts. On a fail it starts a new watch cycle (full rewatch). On a pass it schedules revision and unlocks the next session, unless a mandatory assignment is pending.
5. All of this runs inside one database transaction.

## Folders
`supabase/` SQL and tests, `web/src/lib` (API contract, live and demo implementations, i18n, auth), `web/src/pages` (auth, sales, manager, admin), `web/android` (native project), `ops/` (backup tooling), `.github/workflows/`.
