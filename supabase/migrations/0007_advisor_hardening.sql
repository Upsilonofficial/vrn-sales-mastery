-- =====================================================================
-- VRN SALES MASTERY — 0007 Hardening from the Supabase security advisor (5 Dec 2026)
-- 1. Trigger functions and internal helpers are not part of the client API.
--    (Triggers do not need the caller to hold EXECUTE; definer functions call helpers as owner.)
--    Helpers that RLS policies call directly (my_perm, caller_active, i_can_see, role_level,
--    is_super_admin, session_unlocked, can_open_media) must stay executable by `authenticated`.
-- 2. Fixed search_path on the remaining functions.
-- =====================================================================
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_proc p
           where p.pronamespace = 'public'::regnamespace
             and (p.proname like 'tg\_%' or p.proname in
                  ('has_perm','can_see_user','can_delegate','is_in_chain','setting','has_consent','require_active','rls_auto_enable'))
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
  end loop;
end $$;

alter function public.tg_audit_immutable() set search_path = public;
alter function public.mark_trusted() set search_path = public;
alter function public.exam_rule(text) set search_path = public;
alter function public.alert_kind(text, jsonb) set search_path = public;
