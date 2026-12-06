-- =====================================================================
-- VRN SALES MASTERY — 0005 Exact table/function grants.
-- Supabase grants anon/authenticated ALL on new public tables and functions by default.
-- RLS already blocks unauthorised rows; this adds the second layer: clients get only the
-- privileges the app needs, so protected columns (role, status, scores) are not writable at all.
-- =====================================================================
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke all on sequences from anon, authenticated;
alter default privileges in schema public revoke execute on functions from anon, public;

grant usage on schema public to anon, authenticated;
grant select on all tables in schema public to authenticated;            -- rows still filtered by RLS
revoke select on public.rate_limits from authenticated;

-- profile: only these columns are client-editable (protected fields also guarded by trigger)
grant update (full_name, mobile, city, state, preferred_lang) on public.profiles to authenticated;
-- content management (RLS requires the matching permission)
grant insert, update, delete on public.teams, public.programmes, public.sessions, public.chapters,
  public.questions, public.flashcards, public.assignments, public.followup_rules, public.roleplay_scenarios to authenticated;
grant insert on public.roleplay_sessions to authenticated;
grant update (read_at) on public.notifications to authenticated;

-- functions: signed-in users may call the public API; anon may only report failed logins
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
grant execute on function public.report_failed_login(text) to anon;
revoke execute on function public.bootstrap_super_admin(text) from authenticated;
revoke execute on function public._apply_user_permission(uuid, text, public.override_effect, boolean) from authenticated;
revoke execute on function public.log_event(text, text, uuid, jsonb, public.risk_level, text) from authenticated;
revoke execute on function public.log_denial(text, text, uuid, jsonb) from authenticated;
revoke execute on function public.mark_trusted() from authenticated;
revoke execute on function public.rate_limit(text, int, int) from authenticated;
revoke execute on function public.try_unlock_next(uuid, uuid) from authenticated;
revoke execute on function public.notify(uuid, text, text, text, text) from authenticated;
revoke execute on function public.notify_viewers(uuid, text, text, text, text, text) from authenticated;
revoke execute on function public.run_daily_jobs() from authenticated;
