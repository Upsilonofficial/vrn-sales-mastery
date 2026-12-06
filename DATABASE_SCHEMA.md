# Database schema

PostgreSQL 15+ on Supabase. There are 4 migrations and 38 tables, and **every table has Row Level Security enabled**. There are 114 functions, plus RLS policies and triggers. All writes to protected data go through `SECURITY DEFINER` functions with a fixed `search_path`. Each one re-checks the account status, permission and data scope.

## Tables by area

| Area | Tables | Notes |
|---|---|---|
| Identity | `auth.users` (Supabase), `profiles` | Profile created by trigger at signup. States: EMAIL_UNVERIFIED, PENDING_APPROVAL, ACTIVE, REJECTED, SUSPENDED, DEACTIVATED, CORRECTION_REQUESTED |
| RBAC | `roles`, `permission_modules` (28), `permissions` (88), `role_permissions`, `user_permission_overrides` | Role defaults plus per-user grant/revoke, with a `can_delegate` flag |
| Data scope | `user_data_scopes`, `teams`, `profiles.manager_id` | Scopes: all, state, city, region, team, manager, employee. Reporting chain is recursive. |
| Content (versioned) | `programmes`, `sessions`, `chapters`, `questions`, `flashcards`, `assignments`, `content_versions` | Each edit stores the old row and bumps `version`. Exam attempts keep `session_version`. |
| Learning | `training_assignments`, `session_progress`, `video_progress`, `exam_attempts`, `extra_attempt_requests`, `revision_tasks` | Fixed exam rules are constants in `exam_rule()` |
| Market | `assignment_submissions`, `media_files` + storage bucket `submissions` | Mandatory assignment gates the next session |
| Analytics | `skill_categories` (8), `skill_assessments` | Source is exam, roleplay, assignment, manager or revision. Sources are never blended. |
| Status | `profiles.training_certified_at`, `market_ready_at/by/note` | Certified is automatic. Market Ready is set only by a Manager, with a note and evidence. |
| Engagement | `achievements` (5), `user_achievements`, `followup_rules`, `followup_tasks` | Badges, monthly awards, 30/60/90-day follow-ups |
| Roleplay | `roleplay_scenarios` (10 personas), `roleplay_sessions` | `mode` is `simulated` or `ai`. Scores are kept apart from exams. |
| Communication | `notifications`, `announcements` | Triggers fan out to recipients inside the sender's scope |
| Security | `audit_log` (append-only), `security_alerts`, `rate_limits`, `privacy_consents` | Audit cannot be updated or deleted by anyone |
| Config | `system_settings` | Reminder days, alert thresholds, retention, paid-feature switches (off) |

## Mapping to the entity list in the brief (Section 21)

| Brief name | Implemented as |
|---|---|
| users / employee_profiles | `auth.users` + `profiles` |
| roles, permissions, role_permissions | same names |
| user_permissions, permission_delegations | `user_permission_overrides` (`effect` + `can_delegate`) |
| registrations, registration_approvals | `profiles.status` + `approved_by/at` + audit events |
| manager_employee_assignments | `profiles.manager_id` (+ history in `audit_log`) |
| regions, teams | `profiles.region`, `teams` |
| training_programs | `programmes` |
| videos, video_sources | `sessions.video_provider` + `video_ref` + `source_refs` |
| learning_materials | `chapters.body` (per language) |
| question_banks, question_options | `questions` (`options` array, `pool`) |
| exam_responses | `exam_attempts.answers` + `option_orders` |
| revision_progress | `revision_tasks.completed_at/score` |
| roleplay_recordings | `media_files` (purpose = roleplay) |
| market_assignments, assignment_reviews | `assignments`, `assignment_submissions.status/feedback/reviewed_by` |
| skill_assessments, achievements, notifications, audit_logs, security_alerts, content_versions, system_settings | same or near-identical names |

Some brief entities were merged into a parent table where a separate table would only duplicate data. Each has a column-level equivalent, listed above.

## Key functions (callable by signed-in users; each checks permission + scope)
- **Accounts:** `admin_set_status`, `admin_set_role`, `admin_assign_manager`, `admin_revoke_sessions`, `record_login`
- **Permissions:** `set_user_permission`, `save_user_permissions` (all-or-nothing), `set_role_permission`, `set_data_scope`, `effective_permissions`
- **Training:** `assign_training`, `video_heartbeat`, `start_exam`, `submit_exam`, `request_extra_attempt`, `decide_extra_attempt`, `practice_questions`, `complete_revision`
- **Assignments and status:** `submit_assignment`, `review_assignment`, `manager_evaluate`, `set_market_ready`, `skill_summary`, `team_overview`
- **Engagement:** `monthly_leaderboard`, `award_achievement`, `complete_followup`
- **Alerts and notifications:** `alert_action`, `create_announcement`, `mark_notifications_read`
- **Settings and privacy:** `set_setting`, `accept_privacy`, `my_privacy_status`, `register_upload`
- **Dashboards:** `my_dashboard`, `admin_metrics`
- **Before login (anon):** `report_failed_login` (rate-limited)
- **Server only:** `bootstrap_super_admin`, `run_daily_jobs` (pg_cron), `log_event`, `rate_limit`, `notify*`

## Transactions
Each RPC is one transaction: exam submission, attempt counting, approvals and session progression either fully apply or fully roll back. Row locks (`for update`) prevent double submission.
