-- =====================================================================
-- VRN SALES MASTERY — 0003 Security alerts (S16), performance analytics & statuses (S17),
-- VRN Warrior badges & leaderboard (S18), continuous learning (S19), notifications &
-- announcements (S20), content versions & settings (S21), privacy consent (S22).
-- =====================================================================

-- ---------- Extra columns ----------
alter table public.profiles
  add column training_certified_at timestamptz,
  add column market_ready_at timestamptz,
  add column market_ready_by uuid references public.profiles(id),
  add column market_ready_note text;
alter table public.programmes add column kind text not null default 'foundation'
  check (kind in ('foundation','new_product','sales_strategy','refresher'));
alter table public.sessions add column skill_category text;
alter table public.assignments add column skill_category text not null default 'market_execution';

-- Protected status fields join the guard (clients can never set them)
create or replace function public.tg_profiles_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and coalesce(current_setting('vrn.trusted', true),'') <> 'on' then
    if new.role_key is distinct from old.role_key or new.status is distinct from old.status
       or new.manager_id is distinct from old.manager_id or new.team_id is distinct from old.team_id
       or new.region is distinct from old.region or new.approved_by is distinct from old.approved_by
       or new.approved_at is distinct from old.approved_at or new.sessions_revoked_at is distinct from old.sessions_revoked_at
       or new.email is distinct from old.email or new.id is distinct from old.id
       or new.training_certified_at is distinct from old.training_certified_at
       or new.market_ready_at is distinct from old.market_ready_at or new.market_ready_by is distinct from old.market_ready_by then
      insert into audit_log(actor_id, subject_id, event_type, module, status, risk, details)
      values (auth.uid(), old.id, 'privilege_escalation_attempt', 'security', 'blocked', 'high',
              jsonb_build_object('attempt','direct update of protected profile fields'));
      new.role_key := old.role_key; new.status := old.status; new.manager_id := old.manager_id;
      new.team_id := old.team_id; new.region := old.region; new.approved_by := old.approved_by;
      new.approved_at := old.approved_at; new.sessions_revoked_at := old.sessions_revoked_at;
      new.email := old.email; new.id := old.id; new.training_certified_at := old.training_certified_at;
      new.market_ready_at := old.market_ready_at; new.market_ready_by := old.market_ready_by;
      new.market_ready_note := old.market_ready_note;
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;

-- =====================================================================
-- S21: system settings (configurable without code; exam rules are deliberately NOT here)
-- =====================================================================
create table public.system_settings (
  key         text primary key,
  value       jsonb not null,
  description text,
  updated_by  uuid references public.profiles(id),
  updated_at  timestamptz not null default now()
);
insert into public.system_settings(key, value, description) values
 ('deadline_reminder_days', '[7,3,1]', 'Days before the 15-day deadline when reminders are sent'),
 ('failed_login_alert_threshold', '{"count":5,"minutes":15}', 'Failed logins per email that raise a HIGH alert'),
 ('recording_retention_days', '90', 'Roleplay/assignment recordings are deleted after this many days'),
 ('roleplay_ai_enabled', 'false', 'Paid AI voice roleplay. Keep false until VRN approves a provider'),
 ('push_notifications_enabled', 'false', 'Push notifications (needs Firebase setup and approval)'),
 ('privacy_notice_version', '"2026-12-v1"', 'Bump to ask every employee to accept the updated notice');

create or replace function public.setting(p_key text) returns jsonb
language sql stable security definer set search_path = public as $$ select value from system_settings where key = p_key $$;

create or replace function public.set_setting(p_key text, p_value jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_old jsonb;
begin
  perform public.require_active();
  if not public.has_perm(auth.uid(),'system_settings.edit') then raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  select value into v_old from system_settings where key = p_key for update;
  if not found then raise exception 'UNKNOWN_SETTING'; end if;
  update system_settings set value = p_value, updated_by = auth.uid(), updated_at = now() where key = p_key;
  perform public.log_event('setting_changed','system_settings', null, jsonb_build_object('key',p_key,'from',v_old,'to',p_value),'medium');
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'set_setting', null, jsonb_build_object('key',p_key));
end $$;

-- =====================================================================
-- S21: content version history (old exam attempts keep pointing at the version they used)
-- =====================================================================
create table public.content_versions (
  id          bigserial primary key,
  table_name  text not null,
  row_id      uuid not null,
  version     int not null,
  data        jsonb not null,
  changed_by  uuid,
  changed_at  timestamptz not null default now()
);
create index on public.content_versions(table_name, row_id, version desc);

create or replace function public.tg_content_version() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'UPDATE' and to_jsonb(new) - 'version' - 'updated_at' = to_jsonb(old) - 'version' - 'updated_at' then return new; end if;
  insert into content_versions(table_name, row_id, version, data, changed_by)
  values (tg_table_name, old.id, coalesce((to_jsonb(old)->>'version')::int, 1), to_jsonb(old), auth.uid());
  if tg_op = 'UPDATE' then
    if to_jsonb(new) ? 'version' then new := jsonb_populate_record(new, jsonb_build_object('version', coalesce((to_jsonb(old)->>'version')::int,1) + 1)); end if;
    if to_jsonb(new) ? 'updated_at' then new := jsonb_populate_record(new, jsonb_build_object('updated_at', now())); end if;
    return new;
  end if;
  return old;
end $$;
create trigger programmes_version before update or delete on public.programmes for each row execute function public.tg_content_version();
create trigger sessions_version before update or delete on public.sessions for each row execute function public.tg_content_version();
create trigger chapters_version before update or delete on public.chapters for each row execute function public.tg_content_version();
create trigger questions_version before update or delete on public.questions for each row execute function public.tg_content_version();
create trigger assignments_version before update or delete on public.assignments for each row execute function public.tg_content_version();

-- =====================================================================
-- S16: security alerts — review, investigate, notes, resolve, escalate. Never auto-punish.
-- =====================================================================
create type public.alert_risk as enum ('LOW','MEDIUM','HIGH');
create type public.alert_status as enum ('open','investigating','resolved','escalated');

create table public.security_alerts (
  id              uuid primary key default gen_random_uuid(),
  created_at      timestamptz not null default now(),
  last_seen_at    timestamptz not null default now(),
  occurrences     int not null default 1,
  subject_id      uuid references public.profiles(id) on delete set null,
  kind            text not null,
  risk            public.alert_risk not null,
  summary         text not null,
  source_audit_id bigint,
  status          public.alert_status not null default 'open',
  notes           jsonb not null default '[]',   -- [{by, at, text}]
  escalated_to    uuid references public.profiles(id),
  resolved_by     uuid references public.profiles(id),
  resolved_at     timestamptz
);
create index on public.security_alerts(status, risk, created_at desc);

create or replace function public.alert_kind(p_event text, p_details jsonb) returns text language sql immutable as $$
  select case
    when p_event in ('privilege_escalation_attempt','self_permission_change_attempt','self_role_change_attempt') then 'privilege_escalation'
    when p_event = 'access_denied' and p_details->>'function' in ('start_exam','submit_exam') then 'exam_manipulation'
    when p_event = 'access_denied' and p_details->>'function' = 'video_heartbeat' then 'training_skip_attempt'
    when p_event = 'suspicious_video_progress' then 'suspicious_video_completion'
    when p_event = 'failed_login_burst' then 'repeated_failed_logins'
    when p_event = 'unauthorized_file_access' then 'unauthorized_file_access'
    when p_event = 'tamper_detected' then 'app_tampering'
    when p_event = 'rate_limited' then 'automation_suspected'
    when p_event = 'inactive_account_request' then 'inactive_account_access'
    else 'unauthorized_access' end $$;

-- One trigger turns audit events into alerts (deduplicated) and notifications.
create or replace function public.tg_audit_side_effects() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_kind text; v_risk public.alert_risk; v_alert uuid; v_subject uuid := coalesce(new.subject_id, new.actor_id);
begin
  -- ---- alerts ----
  if new.risk in ('medium','high','critical') and (new.status = 'blocked' or new.event_type in ('suspicious_video_progress','failed_login_burst','tamper_detected')) then
    v_kind := public.alert_kind(new.event_type, new.details);
    v_risk := case when new.risk in ('high','critical') then 'HIGH' else 'MEDIUM' end;
    if v_subject is not null and not exists(select 1 from profiles where id = v_subject) then v_subject := null; end if;
    update security_alerts set occurrences = occurrences + 1, last_seen_at = now(),
           risk = greatest(risk, v_risk)
     where kind = v_kind and subject_id is not distinct from v_subject and status in ('open','investigating')
       and last_seen_at > now() - interval '24 hours'
     returning id into v_alert;
    if v_alert is null then
      insert into security_alerts(subject_id, kind, risk, summary, source_audit_id)
      values (v_subject, v_kind, v_risk,
              replace(v_kind,'_',' ') || coalesce(': ' || (new.details->>'reason'), ''), new.id)
      returning id into v_alert;
      if v_risk = 'HIGH' then
        perform public.notify_viewers(v_subject, 'security_alerts.view', 'security', 'High-risk security alert', replace(v_kind,'_',' '), '/admin/alerts');
      end if;
    end if;
  end if;

  -- ---- notifications for employees and their reviewers ----
  case new.event_type
    when 'registration' then
      perform public.notify_viewers(new.subject_id, 'registrations.approve', 'registration', 'New registration waiting for approval', null, '/admin/employees?status=PENDING_APPROVAL');
    when 'account_status_changed' then
      perform public.notify(new.subject_id, 'account', 'Account status: ' || lower(replace(new.details->>'to','_',' ')), new.details->>'note');
    when 'video_completed' then
      perform public.notify(new.subject_id, 'exam', 'Exam ready: you can take the session exam now', null, '/exam/' || (new.details->>'session'));
    when 'exam_failed' then
      perform public.notify(new.subject_id, 'exam', 'Exam not passed: rewatch the video before your next attempt', null, '/session/' || (new.details->>'session'));
    when 'assignment_submitted' then
      perform public.notify_viewers(new.subject_id, 'manager_review.view', 'assignment', 'Assignment submitted for review', null, '/admin/reviews');
    when 'extra_attempt_requested' then
      perform public.notify_viewers(new.subject_id, 'extra_attempts.approve', 'exam', '4th attempt requested', null, '/admin/attempts');
    when 'market_ready_granted' then
      perform public.notify(new.subject_id, 'status', 'You are now MARKET READY', new.details->>'note');
    when 'achievement_awarded' then
      perform public.notify(new.subject_id, 'achievement', 'New badge: ' || coalesce(new.details->>'name', new.details->>'badge'), new.details->>'reason');
    else null;
  end case;
  return new;
end $$;

-- Notify every ACTIVE user who holds p_perm and may see p_subject (the subject excluded).
create or replace function public.notify_viewers(p_subject uuid, p_perm text, p_kind text, p_title text, p_body text, p_link text)
returns void language sql security definer set search_path = public as $$
  insert into notifications(user_id, kind, title, body, link)
  select p.id, p_kind, p_title, p_body, p_link from profiles p
  where p.status = 'ACTIVE' and p.id is distinct from p_subject and public.has_perm(p.id, p_perm)
    and (p_subject is null or public.can_see_user(p.id, p_subject));
$$;

create trigger audit_side_effects after insert on public.audit_log for each row execute function public.tg_audit_side_effects();

create or replace function public.alert_action(p_alert uuid, p_action text, p_note text default null, p_escalate_to uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare a security_alerts;
begin
  perform public.require_active();
  select * into a from security_alerts where id = p_alert for update;
  if a.id is null then raise exception 'NOT_FOUND'; end if;
  if p_action not in ('note','investigate','resolve','escalate','reopen') then raise exception 'BAD_ACTION'; end if;
  if not public.has_perm(auth.uid(), case when p_action = 'note' then 'security_alerts.view' else 'security_alerts.manage' end)
     or (a.subject_id is not null and not public.can_see_user(auth.uid(), a.subject_id))
     or a.subject_id = auth.uid() then
    raise exception 'NOT_AUTHORIZED' using errcode='42501';
  end if;
  if p_action = 'escalate' and (p_escalate_to is null or not public.has_perm(p_escalate_to,'security_alerts.manage')) then
    raise exception 'ESCALATE_TO_SOMEONE_WHO_CAN_MANAGE_ALERTS'; end if;
  update security_alerts set
    notes = case when coalesce(p_note,'') <> '' then notes || jsonb_build_array(jsonb_build_object('by',auth.uid(),'at',now(),'action',p_action,'text',left(p_note,2000))) else notes end,
    status = case p_action when 'investigate' then 'investigating' when 'resolve' then 'resolved' when 'escalate' then 'escalated' when 'reopen' then 'open' else status end::alert_status,
    escalated_to = case when p_action='escalate' then p_escalate_to else escalated_to end,
    resolved_by = case when p_action='resolve' then auth.uid() else resolved_by end,
    resolved_at = case when p_action='resolve' then now() when p_action='reopen' then null else resolved_at end
  where id = a.id;
  perform public.log_event('alert_'||p_action, 'security_alerts', a.subject_id, jsonb_build_object('alert',a.id));
  if p_action = 'escalate' then perform public.notify(p_escalate_to,'security','Security alert escalated to you', a.summary, '/admin/alerts'); end if;
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'alert_action', a.subject_id);
end $$;

-- Unauthenticated: the login screen reports a failed attempt. Rate-limited per email; raises a HIGH
-- alert after N failures in M minutes (from settings). Supabase Auth also rate-limits logins itself.
create or replace function public.report_failed_login(p_email text) returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid; cfg jsonb := public.setting('failed_login_alert_threshold'); n int;
begin
  p_email := lower(left(trim(p_email), 200));
  if not public.rate_limit('fl:'||p_email, 30, 900) then return; end if;
  select id into v_uid from profiles where lower(email) = p_email;
  insert into audit_log(subject_id, event_type, module, status, risk, details)
  values (v_uid, 'failed_login', 'auth', 'failed', 'low', jsonb_build_object('email', p_email));
  select count(*) into n from audit_log where event_type='failed_login' and details->>'email' = p_email
    and created_at > now() - make_interval(mins => (cfg->>'minutes')::int);
  if n = (cfg->>'count')::int then
    insert into audit_log(subject_id, event_type, module, status, risk, details)
    values (v_uid, 'failed_login_burst', 'auth', 'detected', 'high', jsonb_build_object('email', p_email, 'failures', n, 'reason', n||' failed logins'));
  end if;
end $$;

-- =====================================================================
-- S17: performance analytics — separate records per source, never one blended score
-- =====================================================================
create table public.skill_categories (
  key  text primary key,
  sort int not null,
  name jsonb not null
);
insert into public.skill_categories values
 ('product_knowledge',1,'{"en":"Product Knowledge","hi":"प्रोडक्ट नॉलेज","gu":"પ્રોડક્ટ નોલેજ"}'),
 ('communication',2,'{"en":"Communication","hi":"कम्युनिकेशन","gu":"કમ્યુનિકેશન"}'),
 ('presentation',3,'{"en":"Presentation","hi":"प्रेज़ेंटेशन","gu":"પ્રેઝન્ટેશન"}'),
 ('customer_handling',4,'{"en":"Customer Handling","hi":"ग्राहक संभालना","gu":"ગ્રાહક સંભાળ"}'),
 ('objection_handling',5,'{"en":"Objection Handling","hi":"आपत्ति संभालना","gu":"વાંધા સંભાળવા"}'),
 ('negotiation',6,'{"en":"Negotiation","hi":"मोलभाव","gu":"વાટાઘાટ"}'),
 ('closing',7,'{"en":"Closing Skills","hi":"क्लोज़िंग","gu":"ક્લોઝિંગ"}'),
 ('market_execution',8,'{"en":"Market Execution","hi":"मार्केट एक्ज़िक्यूशन","gu":"માર્કેટ એક્ઝિક્યુશન"}');
alter table public.sessions add constraint sessions_skill_fk foreign key (skill_category) references public.skill_categories(key);
alter table public.assignments add constraint assignments_skill_fk foreign key (skill_category) references public.skill_categories(key);

create table public.skill_assessments (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  category    text not null references public.skill_categories(key),
  source      text not null check (source in ('exam','roleplay','assignment','manager','revision')),
  score       numeric not null check (score between 0 and 100),
  ref_id      uuid,
  assessed_by uuid references public.profiles(id),
  note        text,
  created_at  timestamptz not null default now()
);
create index on public.skill_assessments(user_id, category, created_at);

-- exam -> category of the session (if configured); score in percent
create or replace function public.tg_exam_skill() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_cat text;
begin
  if old.submitted_at is null and new.submitted_at is not null then
    select skill_category into v_cat from sessions where id = new.session_id;
    if v_cat is not null then
      insert into skill_assessments(user_id, category, source, score, ref_id)
      values (new.user_id, v_cat, 'exam', new.correct_count * 10, new.id);
    end if;
  end if;
  return new;
end $$;
create trigger exam_skill after update of submitted_at on public.exam_attempts for each row execute function public.tg_exam_skill();

-- roleplay scores (0-10 per dimension) -> skill categories
create or replace function public.tg_roleplay_skill() returns trigger
language plpgsql security definer set search_path = public as $$
declare m jsonb := '{"opening":"communication","communication":"communication","confidence":"communication",
  "product_knowledge":"product_knowledge","customer_understanding":"customer_handling","presentation":"presentation",
  "objection_handling":"objection_handling","benefit_explanation":"presentation","negotiation":"negotiation","closing":"closing"}';
  k text; v numeric;
begin
  for k, v in select key, value::numeric from jsonb_each_text(new.scores) where m ? key loop
    insert into skill_assessments(user_id, category, source, score, ref_id) values (new.user_id, m->>k, 'roleplay', least(greatest(v,0),10) * 10, new.id);
  end loop;
  perform public.log_event('roleplay_completed','roleplay', new.user_id, jsonb_build_object('mode',new.mode,'persona',new.persona));
  return new;
end $$;
create trigger roleplay_skill after insert on public.roleplay_sessions for each row execute function public.tg_roleplay_skill();

-- approved assignment -> 100 in its category; rejected -> 40; resubmit requested -> 60
create or replace function public.tg_assignment_skill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status and new.status in ('approved','rejected','resubmit_requested') then
    insert into skill_assessments(user_id, category, source, score, ref_id, assessed_by)
    select new.user_id, a.skill_category, 'assignment', case new.status when 'approved' then 100 when 'resubmit_requested' then 60 else 40 end, new.id, new.reviewed_by
    from assignments a where a.id = new.assignment_id;
  end if;
  return new;
end $$;
create trigger assignment_skill after update of status on public.assignment_submissions for each row execute function public.tg_assignment_skill();

create or replace function public.tg_revision_skill() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_cat text;
begin
  if old.completed_at is null and new.completed_at is not null and new.score is not null then
    select skill_category into v_cat from sessions where id = new.session_id;
    if v_cat is not null then
      insert into skill_assessments(user_id, category, source, score, ref_id) values (new.user_id, v_cat, 'revision', least(greatest(new.score,0),100), new.id);
    end if;
  end if;
  return new;
end $$;
create trigger revision_skill after update of completed_at on public.revision_tasks for each row execute function public.tg_revision_skill();

create or replace function public.manager_evaluate(p_user uuid, p_category text, p_score int, p_note text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_active();
  if p_user = auth.uid() or not public.has_perm(auth.uid(),'manager_review.approve') or not public.can_see_user(auth.uid(), p_user) then
    raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  if p_score not between 0 and 100 then raise exception 'SCORE_0_TO_100'; end if;
  insert into skill_assessments(user_id, category, source, score, assessed_by, note) values (p_user, p_category, 'manager', p_score, auth.uid(), left(p_note,1000));
  perform public.log_event('manager_evaluation','performance', p_user, jsonb_build_object('category',p_category,'score',p_score));
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'manager_evaluate', p_user);
end $$;

-- Per category × source: latest-30-day average, previous-30-day average, count. Plus a plain recommendation.
create or replace function public.skill_summary(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v jsonb; weakest record;
begin
  if not (public.caller_active() and (p_user = auth.uid() or (public.has_perm(auth.uid(),'employee_performance.view') and public.can_see_user(auth.uid(), p_user)))) then
    raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('category', c.key, 'name', c.name, 'sources', (
      select coalesce(jsonb_object_agg(g.source, jsonb_build_object('recent', g.recent, 'previous', g.previous, 'all_time', g.all_time, 'count', g.n)), '{}')
      from (select s.source,
              round(avg(s.score) filter (where s.created_at > now() - interval '30 days'), 0) recent,
              round(avg(s.score) filter (where s.created_at <= now() - interval '30 days' and s.created_at > now() - interval '60 days'), 0) previous,
              round(avg(s.score), 0) all_time, count(*) n
            from skill_assessments s where s.user_id = p_user and s.category = c.key group by s.source) g)) order by c.sort), '[]')
    into v from skill_categories c;
  select c.key, c.name, avg(s.score) a into weakest from skill_assessments s join skill_categories c on c.key = s.category
   where s.user_id = p_user and s.created_at > now() - interval '60 days' group by c.key, c.name order by avg(s.score) limit 1;
  return jsonb_build_object('categories', v,
    'certified_at', (select training_certified_at from profiles where id = p_user),
    'market_ready_at', (select market_ready_at from profiles where id = p_user),
    'focus', case when weakest.key is null then null else jsonb_build_object('category', weakest.key, 'name', weakest.name, 'average', round(weakest.a,0)) end);
end $$;

-- ---------- Two separate statuses ----------
-- TRAINING CERTIFIED: automatic, when every assigned foundation programme is complete.
create or replace function public.tg_training_certified() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.completed_at is not null and old.completed_at is null
     and not exists(select 1 from training_assignments ta join programmes p on p.id = ta.programme_id
                    where ta.user_id = new.user_id and p.kind = 'foundation' and ta.completed_at is null) then
    perform public.mark_trusted();
    update profiles set training_certified_at = coalesce(training_certified_at, now()) where id = new.user_id;
    perform public.log_event('training_certified','performance', new.user_id);
    perform public.notify(new.user_id, 'status', 'You are TRAINING CERTIFIED', 'Next step: show your skills in the market for MARKET READY.');
    -- S19: schedule configured follow-ups from the certification date
    insert into followup_tasks(user_id, rule_id, due_on)
    select new.user_id, r.id, (now() at time zone 'Asia/Kolkata')::date + r.offset_days from followup_rules r where r.enabled
    on conflict do nothing;
    -- S18: Training Champion = certified with an average best score of 9+/10 (skill, not speed)
    if (select avg(best_score) from session_progress where user_id = new.user_id and passed_at is not null) >= 9 then
      insert into user_achievements(user_id, badge, reason) values (new.user_id, 'training_champion', 'Certified with an average score of 9+/10')
      on conflict do nothing;
    end if;
  end if;
  return new;
end $$;

-- MARKET READY: only by explicit Manager approval, never from exams alone.
create or replace function public.set_market_ready(p_user uuid, p_ready boolean, p_note text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_active();
  perform public.mark_trusted();
  if p_user = auth.uid() or not public.has_perm(auth.uid(),'manager_review.approve') or not public.can_see_user(auth.uid(), p_user) then
    raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  if p_ready then
    if (select training_certified_at from profiles where id = p_user) is null then raise exception 'NOT_TRAINING_CERTIFIED'; end if;
    if not exists(select 1 from skill_assessments where user_id = p_user and source in ('assignment','manager') and score >= 60) then
      raise exception 'NEEDS_PRACTICAL_EVIDENCE'; end if;   -- an approved assignment or a manager evaluation
    if coalesce(trim(p_note),'') = '' then raise exception 'NOTE_REQUIRED'; end if;
  end if;
  update profiles set market_ready_at = case when p_ready then now() end, market_ready_by = case when p_ready then auth.uid() end,
         market_ready_note = left(p_note, 1000) where id = p_user;
  perform public.log_event(case when p_ready then 'market_ready_granted' else 'market_ready_revoked' end, 'performance', p_user,
    jsonb_build_object('note', p_note), 'info');
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'set_market_ready', p_user);
end $$;

-- =====================================================================
-- S18: VRN Warrior — badges & monthly leaderboard rewarding improvement
-- =====================================================================
create table public.achievements (
  key         text primary key,
  name        jsonb not null,
  description jsonb not null,
  monthly     boolean not null default false
);
insert into public.achievements values
 ('training_champion','{"en":"Training Champion","hi":"ट्रेनिंग चैंपियन","gu":"ટ્રેનિંગ ચેમ્પિયન"}','{"en":"Certified with an average score of 9+/10"}',false),
 ('product_knowledge_champion','{"en":"Product Knowledge Champion","hi":"प्रोडक्ट नॉलेज चैंपियन","gu":"પ્રોડક્ટ નોલેજ ચેમ્પિયન"}','{"en":"90+ average in Product Knowledge over 3+ assessments"}',false),
 ('best_presentation','{"en":"Best Presentation","hi":"बेस्ट प्रेज़ेंटेशन","gu":"બેસ્ટ પ્રેઝન્ટેશન"}','{"en":"Awarded by a Manager for the month"}',true),
 ('best_roleplay','{"en":"Best Roleplay","hi":"बेस्ट रोलप्ले","gu":"બેસ્ટ રોલપ્લે"}','{"en":"Highest roleplay improvement of the month"}',true),
 ('market_execution_champion','{"en":"Market Execution Champion","hi":"मार्केट एक्ज़िक्यूशन चैंपियन","gu":"માર્કેટ એક્ઝિક્યુશન ચેમ્પિયન"}','{"en":"Awarded by a Manager for the month"}',true);

create table public.user_achievements (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  badge       text not null references public.achievements(key),
  period      text not null default 'all',      -- 'YYYY-MM' for monthly badges
  reason      text,
  awarded_by  uuid references public.profiles(id),   -- null = automatic
  awarded_at  timestamptz not null default now(),
  unique (user_id, badge, period)
);

create trigger training_certified after update of completed_at on public.training_assignments
  for each row execute function public.tg_training_certified();

create or replace function public.tg_achievement_logged() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into audit_log(actor_id, subject_id, event_type, module, details)
  values (new.awarded_by, new.user_id, 'achievement_awarded', 'achievements',
          jsonb_build_object('badge', new.badge, 'name', (select name->>'en' from achievements where key = new.badge), 'reason', new.reason));
  return new;
end $$;
create trigger achievement_logged after insert on public.user_achievements for each row execute function public.tg_achievement_logged();

create or replace function public.tg_pk_champion() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.category = 'product_knowledge'
     and (select count(*) from skill_assessments where user_id = new.user_id and category = 'product_knowledge') >= 3
     and (select avg(score) from skill_assessments where user_id = new.user_id and category = 'product_knowledge') >= 90 then
    insert into user_achievements(user_id, badge, reason) values (new.user_id, 'product_knowledge_champion', '90+ average in Product Knowledge')
    on conflict do nothing;
  end if;
  return new;
end $$;
create trigger pk_champion after insert on public.skill_assessments for each row execute function public.tg_pk_champion();

create or replace function public.award_achievement(p_user uuid, p_badge text, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_monthly boolean;
begin
  perform public.require_active();
  if p_user = auth.uid() or not public.has_perm(auth.uid(),'manager_review.approve') or not public.can_see_user(auth.uid(), p_user) then
    raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  select monthly into v_monthly from achievements where key = p_badge;
  if v_monthly is null then raise exception 'UNKNOWN_BADGE'; end if;
  insert into user_achievements(user_id, badge, period, reason, awarded_by)
  values (p_user, p_badge, case when v_monthly then to_char(now() at time zone 'Asia/Kolkata','YYYY-MM') else 'all' end, left(p_reason,500), auth.uid());
  return jsonb_build_object('ok', true);
exception
  when insufficient_privilege then return public.log_denial(sqlerrm, 'award_achievement', p_user);
  when unique_violation then return jsonb_build_object('ok', false, 'error', 'ALREADY_AWARDED');
end $$;

-- Monthly leaderboard: improvement points = Σ over categories of (this month's average − earlier average),
-- only where both exist; shown next to its parts so nothing is an unexplained score.
-- Salesmen see their own team (same manager); staff see who they are allowed to see.
create or replace function public.monthly_leaderboard(p_month text default null)
returns table(user_id uuid, full_name text, city text, improvement numeric, assessments bigint, revisions bigint, badges bigint)
language plpgsql stable security definer set search_path = public as $$
declare m_start timestamptz; m_end timestamptz; me profiles;
begin
  perform public.require_active();
  select * into me from profiles where id = auth.uid();
  m_start := (coalesce(p_month, to_char(now() at time zone 'Asia/Kolkata','YYYY-MM')) || '-01')::date::timestamp at time zone 'Asia/Kolkata';
  m_end := m_start + interval '1 month';
  return query
  with people as (
    select p.* from profiles p where p.status = 'ACTIVE' and p.role_key = 'salesman' and (
      (me.role_key = 'salesman' and (p.id = me.id or (me.manager_id is not null and p.manager_id = me.manager_id)))
      or (me.role_key <> 'salesman' and public.can_see_user(me.id, p.id)))
  ), cat as (
    select s.user_id, s.category,
      avg(s.score) filter (where s.created_at >= m_start and s.created_at < m_end) cur,
      avg(s.score) filter (where s.created_at < m_start) prev,
      count(*) filter (where s.created_at >= m_start and s.created_at < m_end) n
    from skill_assessments s join people on people.id = s.user_id
    where s.source <> 'revision' group by s.user_id, s.category
  )
  select pe.id, pe.full_name, pe.city,
    round(coalesce((select sum(cur - prev) from cat where cat.user_id = pe.id and cur is not null and prev is not null), 0), 1),
    coalesce((select sum(n) from cat where cat.user_id = pe.id), 0)::bigint,
    (select count(*) from revision_tasks r where r.user_id = pe.id and r.completed_at >= m_start and r.completed_at < m_end),
    (select count(*) from user_achievements ua where ua.user_id = pe.id)
  from people pe
  order by 4 desc, 5 desc, 2;
end $$;

-- =====================================================================
-- S19: continuous learning (configurable)
-- =====================================================================
create table public.followup_rules (
  id          uuid primary key default gen_random_uuid(),
  kind        text not null check (kind in ('revision_30','assessment_60','manager_review_90','custom')),
  title       jsonb not null,
  offset_days int not null check (offset_days between 1 and 730),
  enabled     boolean not null default true,
  unique (kind, offset_days)
);
insert into public.followup_rules(kind, title, offset_days) values
 ('revision_30','{"en":"30-day revision","hi":"30 दिन का रिवीजन","gu":"30 દિવસનું રિવિઝન"}',30),
 ('assessment_60','{"en":"60-day skill assessment","hi":"60 दिन का स्किल असेसमेंट","gu":"60 દિવસનું સ્કિલ મૂલ્યાંકન"}',60),
 ('manager_review_90','{"en":"90-day Manager review","hi":"90 दिन का मैनेजर रिव्यू","gu":"90 દિવસનો મેનેજર રિવ્યૂ"}',90);

create table public.followup_tasks (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references public.profiles(id) on delete cascade,
  rule_id      uuid not null references public.followup_rules(id) on delete cascade,
  due_on       date not null,
  completed_at timestamptz,
  completed_by uuid references public.profiles(id),
  note         text,
  unique (user_id, rule_id)
);

create or replace function public.complete_followup(p_task uuid, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare t followup_tasks; k text;
begin
  perform public.require_active();
  select * into t from followup_tasks where id = p_task for update;
  if t.id is null or t.completed_at is not null then raise exception 'NOT_OPEN'; end if;
  select kind into k from followup_rules where id = t.rule_id;
  -- the 90-day review is done by a Manager; the employee completes their own revision/assessment tasks
  if k = 'manager_review_90' then
    if t.user_id = auth.uid() or not public.has_perm(auth.uid(),'manager_review.approve') or not public.can_see_user(auth.uid(), t.user_id) then
      raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  elsif t.user_id <> auth.uid() then raise exception 'NOT_AUTHORIZED' using errcode='42501';
  end if;
  update followup_tasks set completed_at = now(), completed_by = auth.uid(), note = left(p_note,1000) where id = t.id;
  perform public.log_event('followup_completed','continuous_learning', t.user_id, jsonb_build_object('kind',k));
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'complete_followup', t.user_id);
end $$;

-- =====================================================================
-- S20: announcements, read/unread, reminders
-- =====================================================================
create table public.announcements (
  id         uuid primary key default gen_random_uuid(),
  title      text not null check (length(title) between 3 and 140),
  body       text not null check (length(body) <= 4000),
  audience   jsonb not null,     -- {"all":true} or {"teams":[],"regions":[],"states":[],"cities":[],"managers":[],"users":[]}
  priority   text not null default 'normal' check (priority in ('normal','important')),
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  recipients int not null default 0
);

create or replace function public.create_announcement(p_title text, p_body text, p_audience jsonb, p_priority text default 'normal')
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_id uuid; n int; a jsonb := coalesce(p_audience,'{}');
begin
  perform public.require_active();
  if not public.has_perm(auth.uid(),'notifications.create') then raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  if not public.rate_limit('ann:'||auth.uid(), 10, 3600) then return jsonb_build_object('ok',false,'error','RATE_LIMITED'); end if;
  insert into announcements(title, body, audience, priority, created_by) values (p_title, p_body, a, p_priority, auth.uid()) returning id into v_id;
  -- recipients: only people the sender may see (an Admin's "all" means all in their scope)
  insert into notifications(user_id, kind, title, body, link)
  select p.id, 'announcement', p_title, p_body, '/notifications' from profiles p
  where p.status = 'ACTIVE' and p.id <> auth.uid() and public.can_see_user(auth.uid(), p.id) and (
        (a->>'all')::boolean is true
     or p.team_id::text in (select jsonb_array_elements_text(coalesce(a->'teams','[]')))
     or lower(coalesce(p.region,'')) in (select lower(jsonb_array_elements_text(coalesce(a->'regions','[]'))))
     or lower(p.state) in (select lower(jsonb_array_elements_text(coalesce(a->'states','[]'))))
     or lower(p.city) in (select lower(jsonb_array_elements_text(coalesce(a->'cities','[]'))))
     or p.manager_id::text in (select jsonb_array_elements_text(coalesce(a->'managers','[]')))
     or p.id::text in (select jsonb_array_elements_text(coalesce(a->'users','[]'))));
  get diagnostics n = row_count;
  update announcements set recipients = n where id = v_id;
  perform public.log_event('announcement_created','notifications', null, jsonb_build_object('announcement',v_id,'recipients',n));
  return jsonb_build_object('ok', true, 'recipients', n);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'create_announcement', null);
end $$;

create or replace function public.mark_notifications_read(p_ids uuid[] default null) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  update notifications set read_at = now() where user_id = auth.uid() and read_at is null and (p_ids is null or id = any(p_ids));
  get diagnostics n = row_count; return n;
end $$;

-- Daily job (pg_cron on Supabase: select cron.schedule('vrn-daily','30 3 * * *','select public.run_daily_jobs()');  -- 09:00 IST)
create or replace function public.run_daily_jobs() returns jsonb
language plpgsql security definer set search_path = public as $$
declare days int[]; r int := 0; f int := 0; d int;
begin
  select array_agg(x::int) into days from jsonb_array_elements_text(public.setting('deadline_reminder_days')) x;
  foreach d in array coalesce(days, '{}') loop
    insert into notifications(user_id, kind, title, body, link)
    select ta.user_id, 'deadline', d || ' day(s) left to finish your training', null, '/training'
    from training_assignments ta join profiles p on p.id = ta.user_id and p.status = 'ACTIVE'
    where ta.completed_at is null and ta.deadline_at is not null
      and (ta.deadline_at at time zone 'Asia/Kolkata')::date - (now() at time zone 'Asia/Kolkata')::date = d;
    get diagnostics f = row_count; r := r + f;
  end loop;
  insert into notifications(user_id, kind, title, link)
  select t.user_id, 'followup', (select title->>'en' from followup_rules where id = t.rule_id) || ' is due', '/practice'
  from followup_tasks t where t.completed_at is null and t.due_on = (now() at time zone 'Asia/Kolkata')::date;
  get diagnostics f = row_count;
  insert into audit_log(event_type, module, details) values ('daily_jobs','system', jsonb_build_object('deadline_reminders', r, 'followups_due', f));
  return jsonb_build_object('deadline_reminders', r, 'followups_due', f);
end $$;
revoke execute on function public.run_daily_jobs() from public, anon, authenticated;

-- =====================================================================
-- S14 / S22: roleplay scenarios, recordings with consent, retention
-- =====================================================================
create table public.roleplay_scenarios (
  key         text primary key,
  persona     jsonb not null,
  brief       jsonb not null,           -- what the simulated customer wants / objects to
  difficulty  text not null default 'medium' check (difficulty in ('easy','medium','hard')),
  is_active   boolean not null default true
);
insert into public.roleplay_scenarios(key, persona, brief, difficulty) values
 ('price_sensitive','{"en":"Price-sensitive retailer","hi":"कीमत पर अटका रिटेलर","gu":"કિંમત પર અટકેલો રિટેલર"}','{"en":"Keeps saying the product is too expensive and asks for a lower price."}','medium'),
 ('competitor_loyal','{"en":"Competitor-loyal retailer","hi":"दूसरे ब्रांड का वफ़ादार रिटेलर","gu":"બીજી બ્રાન્ડનો વફાદાર રિટેલર"}','{"en":"Happy with another brand and sees no reason to change."}','hard'),
 ('busy','{"en":"Busy retailer","hi":"बहुत व्यस्त रिटेलर","gu":"ખૂબ વ્યસ્ત રિટેલર"}','{"en":"Serving customers; gives you less than a minute."}','medium'),
 ('quality_focused','{"en":"Quality-focused retailer","hi":"क्वालिटी पूछने वाला रिटेलर","gu":"ક્વોલિટી પૂછતો રિટેલર"}','{"en":"Asks detailed questions about quality and how long the product lasts."}','medium'),
 ('distributor_margins','{"en":"Distributor negotiating margins","hi":"मार्जिन पर मोलभाव करता डिस्ट्रीब्यूटर","gu":"માર્જિન પર વાટાઘાટ કરતો ડિસ્ટ્રિબ્યુટર"}','{"en":"Wants better terms before placing an order. (Uses no real VRN margins.)"}','hard'),
 ('doubtful','{"en":"Doubtful retailer","hi":"शक करने वाला रिटेलर","gu":"શંકા કરતો રિટેલર"}','{"en":"Doubts that customers will buy a new brand."}','medium'),
 ('interested','{"en":"Interested buyer","hi":"रुचि रखने वाला ग्राहक","gu":"રસ ધરાવતો ગ્રાહક"}','{"en":"Interested and asks how to start; practise closing."}','easy'),
 ('refusing','{"en":"Retailer refusing to purchase","hi":"खरीदने से मना करने वाला","gu":"ખરીદવાની ના પાડતો રિટેલર"}','{"en":"Says no at the start; practise keeping the door open."}','hard'),
 ('comparing','{"en":"Customer comparing competitors","hi":"तुलना करने वाला ग्राहक","gu":"સરખામણી કરતો ગ્રાહક"}','{"en":"Compares you with two other brands point by point."}','hard'),
 ('difficult_objections','{"en":"Customer raising difficult objections","hi":"कठिन आपत्तियाँ उठाने वाला","gu":"મુશ્કેલ વાંધા ઉઠાવતો ગ્રાહક"}','{"en":"Raises several objections in a row."}','hard');

create table public.privacy_consents (
  user_id     uuid not null references public.profiles(id) on delete cascade,
  kind        text not null check (kind in ('monitoring','recording')),
  version     text not null,
  accepted_at timestamptz not null default now(),
  primary key (user_id, kind, version)
);

create or replace function public.accept_privacy(p_kind text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'NOT_AUTHENTICATED'; end if;
  insert into privacy_consents(user_id, kind, version) values (auth.uid(), p_kind, public.setting('privacy_notice_version')#>>'{}')
  on conflict do nothing;
  perform public.log_event('privacy_accepted','privacy', auth.uid(), jsonb_build_object('kind',p_kind));
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.has_consent(p_user uuid, p_kind text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from privacy_consents where user_id = p_user and kind = p_kind and version = public.setting('privacy_notice_version')#>>'{}') $$;

create table public.media_files (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null references public.profiles(id) on delete cascade,
  bucket      text not null default 'submissions',
  path        text not null unique,          -- '{owner_id}/{uuid}.{ext}' in a PRIVATE bucket
  kind        text not null check (kind in ('photo','audio','video','document')),
  bytes       int not null check (bytes > 0 and bytes <= 25 * 1024 * 1024),
  purpose     text not null check (purpose in ('assignment','roleplay')),
  ref_id      uuid,
  expires_at  timestamptz,
  created_at  timestamptz not null default now(),
  check (split_part(path,'/',1) = owner_id::text)
);

create or replace function public.register_upload(p_path text, p_kind text, p_bytes int, p_purpose text, p_ref uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_days int := (public.setting('recording_retention_days')#>>'{}')::int;
begin
  perform public.require_active();
  if split_part(p_path,'/',1) <> auth.uid()::text then
    raise exception 'NOT_YOUR_FOLDER' using errcode='42501'; end if;
  if p_kind in ('audio','video') and not public.has_consent(auth.uid(), 'recording') then raise exception 'RECORDING_CONSENT_REQUIRED'; end if;
  if not public.rate_limit('up:'||auth.uid(), 30, 3600) then return jsonb_build_object('ok',false,'error','RATE_LIMITED'); end if;
  insert into media_files(owner_id, path, kind, bytes, purpose, ref_id, expires_at)
  values (auth.uid(), p_path, p_kind, p_bytes, p_purpose, p_ref, case when p_kind in ('audio','video') then now() + make_interval(days => v_days) end)
  returning id into v_id;
  perform public.log_event(p_kind||'_uploaded','media', auth.uid(), jsonb_build_object('purpose',p_purpose,'bytes',p_bytes));
  return jsonb_build_object('ok', true, 'id', v_id);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'register_upload', auth.uid(), jsonb_build_object('path',p_path));
end $$;

-- Who may open a private file (used by the storage policy and the signed-URL edge function)
create or replace function public.can_open_media(p_path text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.caller_active() and exists(
    select 1 from media_files m where m.path = p_path and (
      m.owner_id = auth.uid()
      or (m.purpose = 'assignment' and public.has_perm(auth.uid(),'manager_review.view') and public.can_see_user(auth.uid(), m.owner_id))
      or (m.purpose = 'roleplay' and public.has_perm(auth.uid(),'ai_roleplay.view') and public.can_see_user(auth.uid(), m.owner_id))))
$$;


create or replace function public.my_privacy_status() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('version', public.setting('privacy_notice_version')#>>'{}',
    'monitoring', public.has_consent(auth.uid(),'monitoring'), 'recording', public.has_consent(auth.uid(),'recording')) $$;

-- Manager portal: the team the caller may see, with progress and the two statuses.
create or replace function public.team_overview()
returns table(id uuid, full_name text, city text, passed bigint, total bigint, deadline_at timestamptz,
              training_certified_at timestamptz, market_ready_at timestamptz, pending_reviews bigint, open_alerts bigint, last_activity timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_active();
  if not public.has_perm(auth.uid(),'employee_performance.view') then raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  return query
  select p.id, p.full_name, p.city,
    (select count(*) from session_progress sp where sp.user_id = p.id and sp.passed_at is not null),
    (select count(*) from sessions s join training_assignments ta on ta.programme_id = s.programme_id and ta.user_id = p.id where s.is_published),
    (select min(ta.deadline_at) from training_assignments ta where ta.user_id = p.id and ta.completed_at is null),
    p.training_certified_at, p.market_ready_at,
    (select count(*) from assignment_submissions a where a.user_id = p.id and a.status = 'submitted'),
    case when public.has_perm(auth.uid(),'security_alerts.view') then (select count(*) from security_alerts al where al.subject_id = p.id and al.status in ('open','investigating')) end,
    (select max(created_at) from audit_log l where l.subject_id = p.id)
  from profiles p
  where p.role_key = 'salesman' and p.status = 'ACTIVE' and p.id <> auth.uid() and public.can_see_user(auth.uid(), p.id)
  order by p.full_name;
end $$;


-- Command centre metrics, now with both statuses (replaces the 0002 version)
create or replace function public.admin_metrics()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  perform public.require_active();
  if not public.has_perm(v_uid,'dashboard.view') then raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  return (with visible as (select p.* from profiles p where p.id <> v_uid and public.can_see_user(v_uid, p.id))
  select jsonb_build_object(
    'total_employees', (select count(*) from visible),
    'pending_registrations', (select count(*) from visible where status='PENDING_APPROVAL'),
    'approved', (select count(*) from visible where approved_at is not null),
    'active', (select count(*) from visible where status='ACTIVE'),
    'inactive', (select count(*) from visible where status in ('SUSPENDED','DEACTIVATED')),
    'not_started', (select count(*) from training_assignments ta join visible v on v.id=ta.user_id where ta.started_at is null),
    'in_progress', (select count(*) from training_assignments ta join visible v on v.id=ta.user_id where ta.started_at is not null and ta.completed_at is null),
    'behind_schedule', (select count(*) from training_assignments ta join visible v on v.id=ta.user_id where ta.completed_at is null and ta.deadline_at < now()),
    'completed', (select count(*) from training_assignments ta join visible v on v.id=ta.user_id where ta.completed_at is not null),
    'training_certified', (select count(*) from visible where training_certified_at is not null),
    'market_ready', (select count(*) from visible where market_ready_at is not null),
    'exam_failures_7d', (select count(*) from exam_attempts e join visible v on v.id=e.user_id where e.passed = false and e.submitted_at > now() - interval '7 days'),
    'extra_attempts_pending', (select count(*) from extra_attempt_requests r join visible v on v.id=r.user_id where r.status='pending'),
    'assignments_pending_review', (select count(*) from assignment_submissions s join visible v on v.id=s.user_id where s.status='submitted'),
    'high_risk_alerts_open', case when public.has_perm(v_uid,'security_alerts.view') then
        (select count(*) from security_alerts a where a.risk = 'HIGH' and a.status in ('open','investigating','escalated')
           and (a.subject_id is null or a.subject_id in (select id from visible))) else null end
  ));
end $$;

-- =====================================================================
-- RLS
-- =====================================================================
alter table public.system_settings enable row level security;
alter table public.content_versions enable row level security;
alter table public.security_alerts enable row level security;
alter table public.skill_categories enable row level security;
alter table public.skill_assessments enable row level security;
alter table public.achievements enable row level security;
alter table public.user_achievements enable row level security;
alter table public.followup_rules enable row level security;
alter table public.followup_tasks enable row level security;
alter table public.announcements enable row level security;
alter table public.roleplay_scenarios enable row level security;
alter table public.privacy_consents enable row level security;
alter table public.media_files enable row level security;

create policy settings_read on public.system_settings for select to authenticated using (public.my_perm('system_settings.view'));
create policy cv_read on public.content_versions for select to authenticated using (public.my_perm('sessions_chapters.view') or public.my_perm('question_bank.view'));
create policy alerts_read on public.security_alerts for select to authenticated
  using (public.my_perm('security_alerts.view') and (subject_id is null or (subject_id <> auth.uid() and public.i_can_see(subject_id))));
create policy skillcat_read on public.skill_categories for select to authenticated using (true);
create policy skill_read on public.skill_assessments for select to authenticated using (
  (user_id = auth.uid() and public.caller_active()) or (public.my_perm('employee_performance.view') and public.i_can_see(user_id)));
create policy ach_read on public.achievements for select to authenticated using (true);
create policy uach_read on public.user_achievements for select to authenticated using (public.caller_active());  -- badges are public recognition
create policy fr_read on public.followup_rules for select to authenticated using (public.caller_active());
create policy fr_write on public.followup_rules for all to authenticated using (public.my_perm('smart_revision.manage')) with check (public.my_perm('smart_revision.manage'));
create policy ft_read on public.followup_tasks for select to authenticated using (
  (user_id = auth.uid() and public.caller_active()) or (public.my_perm('employee_performance.view') and public.i_can_see(user_id)));
create policy ann_read on public.announcements for select to authenticated using (created_by = auth.uid() or public.my_perm('notifications.manage'));
create policy rps_read on public.roleplay_scenarios for select to authenticated using (public.caller_active());
create policy rps_write on public.roleplay_scenarios for all to authenticated using (public.my_perm('ai_roleplay.manage')) with check (public.my_perm('ai_roleplay.manage'));
create policy pc_read on public.privacy_consents for select to authenticated using (user_id = auth.uid());
create policy media_read on public.media_files for select to authenticated using (public.can_open_media(path));

-- roleplay inserts additionally need recording consent when audio is attached (enforced in register_upload)
grant select on all tables in schema public to authenticated;
grant insert, update, delete on public.followup_rules, public.roleplay_scenarios to authenticated;
revoke all on public.rate_limits from authenticated;
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
grant execute on function public.report_failed_login(text) to anon, authenticated;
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
