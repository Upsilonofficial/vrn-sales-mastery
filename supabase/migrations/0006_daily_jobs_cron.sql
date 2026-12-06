-- =====================================================================
-- VRN SALES MASTERY — 0006 Daily job (Supabase pg_cron). 03:30 UTC = 09:00 IST.
-- Deadline reminders (7/3/1 days), follow-ups due, rate-limit cleanup. Not applied in local tests.
-- =====================================================================
create extension if not exists pg_cron;
select cron.schedule('vrn-daily', '30 3 * * *', 'select public.run_daily_jobs()');
