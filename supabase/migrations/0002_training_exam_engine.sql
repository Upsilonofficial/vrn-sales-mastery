-- =====================================================================
-- VRN SALES MASTERY — 0002 Training content, video progress, official exams,
-- revision, market assignments, roleplay. FIXED EXAM RULES are enforced here.
-- =====================================================================

-- Fixed exam rules live as constants in code, not in an editable table (they "must not be changed").
create or replace function public.exam_rule(p_key text) returns int language sql immutable as $$
  select case p_key
    when 'questions_per_exam' then 10
    when 'pass_correct'       then 8      -- 80%
    when 'normal_attempts'    then 3
    when 'deadline_days'      then 15
  end $$;

create type public.sub_status as enum ('submitted','approved','rejected','resubmit_requested');
create type public.request_status as enum ('pending','approved','rejected');

-- ---------- Content (versioned) ----------
create table public.programmes (
  id          uuid primary key default gen_random_uuid(),
  title       jsonb not null,                 -- {"en","hi","gu"}
  description jsonb not null default '{}',
  is_active   boolean not null default true,
  version     int not null default 1,
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.sessions (
  id                 uuid primary key default gen_random_uuid(),
  programme_id       uuid not null references public.programmes(id) on delete restrict,
  seq                int  not null check (seq > 0),
  title              jsonb not null,
  summary            jsonb not null default '{}',
  video_provider     text not null default 'youtube' check (video_provider in ('youtube','hosted')),
  video_ref          text not null,           -- YouTube ID or storage path
  video_duration_sec int  not null check (video_duration_sec > 0),
  source_refs        jsonb not null default '[]',  -- [{video:1, from:"02:10", to:"05:40"}]
  is_published       boolean not null default false,
  version            int not null default 1,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  unique (programme_id, seq)
);

create table public.chapters (
  id          uuid primary key default gen_random_uuid(),
  session_id  uuid not null references public.sessions(id) on delete cascade,
  seq         int not null,
  title       jsonb not null,
  body        jsonb not null default '{}',    -- per language: objective, explanation, techniques, say, dont_say, roleplay, takeaway, assignment
  start_sec   int,
  unique (session_id, seq)
);

create table public.questions (
  id             uuid primary key default gen_random_uuid(),
  session_id     uuid not null references public.sessions(id) on delete cascade,
  lang           text not null check (lang in ('en','hi','gu')),
  question       text not null,
  options        jsonb not null check (jsonb_typeof(options)='array' and jsonb_array_length(options) between 2 and 6),
  correct_index  int  not null,
  explanation    text not null,
  topic          text,
  difficulty     text not null default 'medium' check (difficulty in ('easy','medium','hard')),
  source_ref     text,
  pool           text not null default 'official' check (pool in ('official','chapter_check','revision')),
  is_active      boolean not null default true,
  version        int not null default 1,
  created_at     timestamptz not null default now(),
  check (correct_index >= 0 and correct_index < jsonb_array_length(options))
);
create index on public.questions(session_id, lang, pool) where is_active;

-- ---------- Assignment of training & deadlines ----------
create table public.training_assignments (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references public.profiles(id) on delete cascade,
  programme_id  uuid not null references public.programmes(id),
  assigned_by   uuid references public.profiles(id),
  assigned_at   timestamptz not null default now(),
  started_at    timestamptz,       -- first successful login AFTER assignment
  deadline_at   timestamptz,       -- started_at + 15 days (server computed)
  completed_at  timestamptz,
  unique (user_id, programme_id)
);

create table public.session_progress (
  user_id            uuid not null references public.profiles(id) on delete cascade,
  session_id         uuid not null references public.sessions(id) on delete cascade,
  unlocked_at        timestamptz,
  watch_cycle        int not null default 1,     -- increments after each failed attempt (rewatch required)
  video_completed_cycle int not null default 0,  -- cycle in which the video was last fully watched
  attempts_used      int not null default 0,
  extra_attempts     int not null default 0,     -- granted by Admin after lockout
  locked_out         boolean not null default false,
  passed_at          timestamptz,
  best_score         int,
  primary key (user_id, session_id)
);

create table public.video_progress (
  user_id            uuid not null references public.profiles(id) on delete cascade,
  session_id         uuid not null references public.sessions(id) on delete cascade,
  watch_cycle        int not null,
  last_position      numeric not null default 0,
  credited_seconds   numeric not null default 0,  -- only time that passed in real life counts
  watched_buckets    bit varying not null default B'',  -- 5-second buckets actually played
  last_heartbeat_at  timestamptz,
  state              text not null default 'started' check (state in ('started','paused','playing','completed')),
  completed_at       timestamptz,
  suspicious_events  int not null default 0,
  updated_at         timestamptz not null default now(),
  primary key (user_id, session_id, watch_cycle)
);

create table public.exam_attempts (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references public.profiles(id) on delete cascade,
  session_id    uuid not null references public.sessions(id),
  session_version int not null,
  attempt_no    int not null,
  lang          text not null,
  question_ids  uuid[] not null,
  option_orders jsonb not null,                -- per question: permutation of original option indexes
  answers       int[],                         -- as displayed
  correct_count int,
  passed        boolean,
  started_at    timestamptz not null default now(),
  submitted_at  timestamptz,
  is_extra      boolean not null default false,
  unique (user_id, session_id, attempt_no)
);

create table public.extra_attempt_requests (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  session_id  uuid not null references public.sessions(id),
  status      public.request_status not null default 'pending',
  reason      text,
  decided_by  uuid references public.profiles(id),
  decided_at  timestamptz,
  created_at  timestamptz not null default now()
);
create unique index one_pending_extra on public.extra_attempt_requests(user_id, session_id) where status='pending';

-- ---------- Smart revision (Day 1/3/7/12) — never touches exam attempts ----------
create table public.revision_tasks (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references public.profiles(id) on delete cascade,
  session_id   uuid not null references public.sessions(id) on delete cascade,
  day_offset   int not null check (day_offset in (1,3,7,12)),
  due_on       date not null,
  completed_at timestamptz,
  score        int,
  unique (user_id, session_id, day_offset)
);

create table public.flashcards (
  id         uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions(id) on delete cascade,
  lang       text not null check (lang in ('en','hi','gu')),
  front      text not null,
  back       text not null
);

-- ---------- Market assignments ----------
create table public.assignments (
  id           uuid primary key default gen_random_uuid(),
  session_id   uuid not null references public.sessions(id) on delete cascade,
  title        jsonb not null,
  instructions jsonb not null,
  mandatory    boolean not null default true,
  formats      text[] not null default '{text,audio,photo}' check (formats <@ '{text,audio,photo,file}'),
  created_at   timestamptz not null default now()
);

create table public.assignment_submissions (
  id            uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.assignments(id) on delete cascade,
  user_id       uuid not null references public.profiles(id) on delete cascade,
  text_body     text,
  files         jsonb not null default '[]',   -- [{path, kind, size}] in private storage bucket
  status        public.sub_status not null default 'submitted',
  feedback      text,
  reviewed_by   uuid references public.profiles(id),
  reviewed_at   timestamptz,
  created_at    timestamptz not null default now()
);
create index on public.assignment_submissions(user_id, assignment_id);

-- ---------- Roleplay (kept separate from official scores) ----------
create table public.roleplay_sessions (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  persona     text not null,
  lang        text not null,
  mode        text not null check (mode in ('simulated','ai')),   -- simulated must be labelled as such in UI
  transcript  jsonb not null default '[]',
  scores      jsonb not null default '{}',     -- opening, communication, confidence, ... closing (0-10)
  report      text,
  created_at  timestamptz not null default now()
);

create table public.notifications (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references public.profiles(id) on delete cascade,
  kind       text not null,
  title      text not null,
  body       text,
  link       text,
  read_at    timestamptz,
  created_at timestamptz not null default now()
);

-- =====================================================================
-- Training logic
-- =====================================================================
create or replace function public.notify(p_user uuid, p_kind text, p_title text, p_body text default null, p_link text default null)
returns void language sql security definer set search_path = public as $$
  insert into notifications(user_id, kind, title, body, link) values (p_user, p_kind, p_title, p_body, p_link) $$;

create or replace function public.assign_training(p_user uuid, p_programme uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_first uuid;
begin
  perform public.require_active();
  if not public.has_perm(auth.uid(),'training_programmes.assign') or not public.can_see_user(auth.uid(), p_user) then
    raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  if (select status from profiles where id = p_user) <> 'ACTIVE' then raise exception 'EMPLOYEE_NOT_ACTIVE'; end if;
  insert into training_assignments(user_id, programme_id, assigned_by) values (p_user, p_programme, auth.uid())
  on conflict (user_id, programme_id) do nothing;
  select id into v_first from sessions where programme_id = p_programme and is_published order by seq limit 1;
  if v_first is not null then
    insert into session_progress(user_id, session_id, unlocked_at) values (p_user, v_first, now())
    on conflict do nothing;
  end if;
  perform public.log_event('training_assigned','training', p_user, jsonb_build_object('programme',p_programme));
  perform public.notify(p_user,'training','New training assigned');
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'assign_training', p_user);
end $$;

-- Deadline starts at the first successful login after assignment (called inside record_login)
create or replace function public.tg_start_deadlines() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.last_login_at is distinct from old.last_login_at and new.status = 'ACTIVE' then
    update training_assignments
       set started_at = new.last_login_at,
           deadline_at = new.last_login_at + make_interval(days => public.exam_rule('deadline_days'))
     where user_id = new.id and started_at is null and assigned_at <= new.last_login_at;
  end if;
  return new;
end $$;
create trigger profiles_start_deadlines after update of last_login_at on public.profiles
  for each row execute function public.tg_start_deadlines();

-- Is the session open for this user? (sequential, no skipping, mandatory assignment approved)
create or replace function public.session_unlocked(p_user uuid, p_session uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from session_progress where user_id = p_user and session_id = p_session and unlocked_at is not null)
$$;

create or replace function public.try_unlock_next(p_user uuid, p_session uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_prog uuid; v_seq int; v_next uuid; v_pending int;
begin
  select programme_id, seq into v_prog, v_seq from sessions where id = p_session;
  if (select passed_at from session_progress where user_id=p_user and session_id=p_session) is null then return; end if;
  -- every mandatory assignment for this session needs an approved submission
  select count(*) into v_pending from assignments a
   where a.session_id = p_session and a.mandatory
     and not exists(select 1 from assignment_submissions s where s.assignment_id = a.id and s.user_id = p_user and s.status='approved');
  if v_pending > 0 then return; end if;
  select id into v_next from sessions where programme_id = v_prog and is_published and seq > v_seq order by seq limit 1;
  if v_next is null then
    update training_assignments set completed_at = coalesce(completed_at, now()) where user_id = p_user and programme_id = v_prog;
    perform public.log_event('training_completed','training', p_user, jsonb_build_object('programme',v_prog));
    return;
  end if;
  insert into session_progress(user_id, session_id, unlocked_at) values (p_user, v_next, now())
  on conflict (user_id, session_id) do update set unlocked_at = coalesce(session_progress.unlocked_at, now());
  perform public.log_event('session_unlocked','training', p_user, jsonb_build_object('session',v_next));
  perform public.notify(p_user,'training','Next session unlocked');
end $$;

-- ---------- Video heartbeat: server-side validation of real viewing ----------
-- The client sends its position every ~10s while playing. Credit is capped by real elapsed time,
-- so seeking to the end or replaying fake requests never completes a video.
create or replace function public.video_heartbeat(p_session uuid, p_position numeric, p_state text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_sp session_progress; v_dur int; v_vp video_progress;
  v_elapsed numeric; v_delta numeric; v_credit numeric := 0; b_from int; b_to int; v_bits bit varying; nb int; i int;
  v_done boolean := false;
begin
  perform public.require_active();
  if not public.rate_limit('hb:'||v_uid, 120, 60) then return jsonb_build_object('ok',false,'error','RATE_LIMITED'); end if;
  if p_state not in ('started','playing','paused','ended') then raise exception 'BAD_STATE'; end if;
  select * into v_sp from session_progress where user_id = v_uid and session_id = p_session;
  if v_sp.unlocked_at is null then
    raise exception 'SESSION_LOCKED' using errcode='42501';
  end if;
  select video_duration_sec into v_dur from sessions where id = p_session;
  nb := ceil(v_dur / 5.0)::int;
  p_position := greatest(0, least(p_position, v_dur));

  insert into video_progress(user_id, session_id, watch_cycle, watched_buckets, last_heartbeat_at, state)
  values (v_uid, p_session, v_sp.watch_cycle, repeat('0', nb)::bit varying, null, 'started')
  on conflict do nothing;
  select * into v_vp from video_progress where user_id=v_uid and session_id=p_session and watch_cycle=v_sp.watch_cycle for update;
  if v_vp.state = 'completed' then
    return jsonb_build_object('completed', true, 'resume_at', 0);
  end if;

  v_elapsed := extract(epoch from (now() - coalesce(v_vp.last_heartbeat_at, now())));
  v_delta := p_position - v_vp.last_position;
  if v_vp.last_heartbeat_at is not null and v_vp.state = 'playing' and v_delta > 0 then
    -- playback speed up to 2x allowed; anything beyond is a seek, not viewing
    if v_delta <= v_elapsed * 2 + 3 then
      v_credit := v_delta;
      b_from := floor(v_vp.last_position / 5)::int; b_to := least(nb - 1, floor((p_position - 0.01) / 5)::int);
      v_bits := v_vp.watched_buckets;
      for i in b_from..b_to loop v_bits := set_bit(v_bits, i, 1); end loop;
      v_vp.watched_buckets := v_bits;
    elsif v_delta > v_elapsed * 2 + 30 then
      v_vp.suspicious_events := v_vp.suspicious_events + 1;
      if v_vp.suspicious_events in (3, 10) then
        perform public.log_event('suspicious_video_progress','security', v_uid,
          jsonb_build_object('session',p_session,'jump',v_delta,'elapsed',v_elapsed),'medium');
      end if;
    end if;
  end if;

  v_vp.credited_seconds := v_vp.credited_seconds + v_credit;
  -- 100% rule: every 5-second bucket must have been played (bit_count = all buckets)
  v_done := length(replace(v_vp.watched_buckets::text,'0','')) >= nb;

  update video_progress set
    last_position = p_position, credited_seconds = v_vp.credited_seconds, watched_buckets = v_vp.watched_buckets,
    last_heartbeat_at = now(), suspicious_events = v_vp.suspicious_events, updated_at = now(),
    state = case when v_done then 'completed' when p_state = 'ended' then 'paused' else p_state end,
    completed_at = case when v_done then now() else null end
  where user_id=v_uid and session_id=p_session and watch_cycle=v_sp.watch_cycle;

  if v_vp.last_heartbeat_at is null then
    perform public.log_event('video_started','training', v_uid, jsonb_build_object('session',p_session,'cycle',v_sp.watch_cycle));
  elsif p_state = 'paused' and v_vp.state = 'playing' then
    perform public.log_event('video_paused','training', v_uid, jsonb_build_object('session',p_session,'pos',p_position));
  elsif p_state = 'playing' and v_vp.state = 'paused' then
    perform public.log_event('video_resumed','training', v_uid, jsonb_build_object('session',p_session,'pos',p_position));
  end if;
  if v_done then
    update session_progress set video_completed_cycle = v_sp.watch_cycle where user_id=v_uid and session_id=p_session;
    perform public.log_event('video_completed','training', v_uid, jsonb_build_object('session',p_session,'cycle',v_sp.watch_cycle));
  end if;
  return jsonb_build_object('completed', v_done, 'resume_at', p_position,
    'watched_pct', round(100.0 * length(replace(v_vp.watched_buckets::text,'0','')) / nb, 1));
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'video_heartbeat', auth.uid(), jsonb_build_object('arg', $1));
end $$;

-- ---------- Official exam ----------
create or replace function public.start_exam(p_session uuid, p_lang text default 'hi')
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_sp session_progress; v_open exam_attempts; v_qs uuid[]; v_orders jsonb := '[]';
  v_q record; v_perm jsonb; v_out jsonb := '[]'; v_allowed int; v_attempt exam_attempts; v_ver int;
begin
  perform public.require_active();
  if not public.rate_limit('exam:'||v_uid, 20, 60) then return jsonb_build_object('ok',false,'error','RATE_LIMITED'); end if;
  if p_lang not in ('en','hi','gu') then raise exception 'BAD_LANG'; end if;
  select * into v_sp from session_progress where user_id=v_uid and session_id=p_session for update;
  if v_sp.unlocked_at is null then
    raise exception 'SESSION_LOCKED' using errcode='42501'; end if;
  if v_sp.passed_at is not null then raise exception 'ALREADY_PASSED'; end if;

  -- resume an unsubmitted attempt (refreshing never burns or re-rolls an attempt)
  select * into v_open from exam_attempts where user_id=v_uid and session_id=p_session and submitted_at is null;
  if v_open.id is null then
    if v_sp.video_completed_cycle < v_sp.watch_cycle then raise exception 'VIDEO_NOT_COMPLETED'; end if;
    v_allowed := public.exam_rule('normal_attempts') + v_sp.extra_attempts;
    if v_sp.attempts_used >= v_allowed then raise exception 'SESSION_LOCKED_NEEDS_ADMIN_APPROVAL'; end if;

    select array_agg(id) into v_qs from (
      select id from questions where session_id=p_session and lang=p_lang and pool='official' and is_active
      order by random() limit public.exam_rule('questions_per_exam')) t;
    if coalesce(array_length(v_qs,1),0) < public.exam_rule('questions_per_exam') then
      raise exception 'QUESTION_BANK_TOO_SMALL'; end if;
    for v_q in select q.id, jsonb_array_length(q.options) n from unnest(v_qs) with ordinality u(id, ord) join questions q on q.id=u.id order by u.ord loop
      select jsonb_agg(x order by random()) into v_perm from generate_series(0, v_q.n - 1) x;
      v_orders := v_orders || jsonb_build_array(v_perm);
    end loop;
    select version into v_ver from sessions where id = p_session;
    insert into exam_attempts(user_id, session_id, session_version, attempt_no, lang, question_ids, option_orders, is_extra)
    values (v_uid, p_session, v_ver, v_sp.attempts_used + 1, p_lang, v_qs, v_orders, v_sp.attempts_used >= public.exam_rule('normal_attempts'))
    returning * into v_open;
    perform public.log_event('exam_started','exam', v_uid, jsonb_build_object('session',p_session,'attempt',v_open.attempt_no));
  end if;

  -- return questions with shuffled options and NO correct answers
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', q.id, 'question', q.question,
           'options', (select jsonb_agg(q.options->(o.v::int) order by o.ord) from jsonb_array_elements_text(v_open.option_orders->(u.ord::int-1)) with ordinality o(v, ord))
         ) order by u.ord), '[]')
    into v_out
    from unnest(v_open.question_ids) with ordinality u(id, ord) join questions q on q.id = u.id;
  return jsonb_build_object('attempt_id', v_open.id, 'attempt_no', v_open.attempt_no, 'questions', v_out);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'start_exam', auth.uid(), jsonb_build_object('arg', $1));
end $$;

create or replace function public.submit_exam(p_attempt uuid, p_answers int[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); a exam_attempts; v_correct int := 0; i int; v_orig int; v_q questions; v_passed boolean;
  v_sp session_progress; v_review jsonb := '[]'; v_left int;
begin
  perform public.require_active();
  if not public.rate_limit('submit:'||v_uid, 20, 60) then return jsonb_build_object('ok',false,'error','RATE_LIMITED'); end if;
  select * into a from exam_attempts where id = p_attempt for update;
  if a.id is null or a.user_id <> v_uid then
    raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  if a.submitted_at is not null then raise exception 'ALREADY_SUBMITTED'; end if;
  if coalesce(array_length(p_answers,1),0) <> array_length(a.question_ids,1) then raise exception 'ANSWER_ALL_QUESTIONS'; end if;

  for i in 1..array_length(a.question_ids,1) loop
    select * into v_q from questions where id = a.question_ids[i];
    v_orig := case when p_answers[i] is null or p_answers[i] < 0 or p_answers[i] >= jsonb_array_length(a.option_orders->(i-1)) then -1
                   else (a.option_orders->(i-1)->>p_answers[i])::int end;
    if v_orig = v_q.correct_index then v_correct := v_correct + 1; end if;
    v_review := v_review || jsonb_build_array(jsonb_build_object(
      'question', v_q.question, 'your_answer', case when v_orig>=0 then v_q.options->>v_orig end,
      'correct', v_orig = v_q.correct_index, 'explanation', v_q.explanation));
  end loop;
  v_passed := v_correct >= public.exam_rule('pass_correct');

  update exam_attempts set answers = p_answers, correct_count = v_correct, passed = v_passed, submitted_at = now() where id = a.id;
  update session_progress set
     attempts_used = attempts_used + 1,
     best_score = greatest(coalesce(best_score,0), v_correct),
     passed_at = case when v_passed then now() else passed_at end,
     watch_cycle = case when v_passed then watch_cycle else watch_cycle + 1 end   -- full rewatch required
   where user_id = v_uid and session_id = a.session_id
   returning * into v_sp;
  v_left := public.exam_rule('normal_attempts') + v_sp.extra_attempts - v_sp.attempts_used;
  if not v_passed and v_left <= 0 then
    update session_progress set locked_out = true where user_id=v_uid and session_id=a.session_id;
    perform public.log_event('session_locked_out','exam', v_uid, jsonb_build_object('session',a.session_id),'low');
  end if;

  perform public.log_event(case when v_passed then 'exam_passed' else 'exam_failed' end,'exam', v_uid,
    jsonb_build_object('session',a.session_id,'attempt',a.attempt_no,'score',v_correct));

  if v_passed then
    insert into revision_tasks(user_id, session_id, day_offset, due_on)
    select v_uid, a.session_id, d, (now() at time zone 'Asia/Kolkata')::date + d from unnest(array[1,3,7,12]) d
    on conflict do nothing;
    perform public.try_unlock_next(v_uid, a.session_id);
  end if;

  -- Explanations only after submission; correct option text is shown only once passed or locked out
  return jsonb_build_object('correct', v_correct, 'total', array_length(a.question_ids,1), 'passed', v_passed,
    'attempts_left', greatest(v_left,0), 'locked_out', (not v_passed and v_left <= 0),
    'must_rewatch', not v_passed, 'review', v_review);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'submit_exam', auth.uid(), jsonb_build_object('arg', $1));
end $$;

create or replace function public.request_extra_attempt(p_session uuid, p_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.require_active();
  if not exists(select 1 from session_progress where user_id=auth.uid() and session_id=p_session and locked_out) then
    raise exception 'NOT_LOCKED_OUT'; end if;
  insert into extra_attempt_requests(user_id, session_id, reason) values (auth.uid(), p_session, left(p_reason,500))
  on conflict do nothing;
  perform public.log_event('extra_attempt_requested','exam', auth.uid(), jsonb_build_object('session',p_session));
end $$;

create or replace function public.decide_extra_attempt(p_request uuid, p_approve boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r extra_attempt_requests;
begin
  perform public.require_active();
  select * into r from extra_attempt_requests where id = p_request for update;
  if r.id is null or r.status <> 'pending' then raise exception 'NOT_PENDING'; end if;
  if not public.has_perm(auth.uid(), case when p_approve then 'extra_attempts.approve' else 'extra_attempts.reject' end)
     or not public.can_see_user(auth.uid(), r.user_id) or r.user_id = auth.uid() then
    raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  update extra_attempt_requests set status = case when p_approve then 'approved' else 'rejected' end::request_status,
         decided_by = auth.uid(), decided_at = now() where id = r.id;
  if p_approve then
    update session_progress set extra_attempts = extra_attempts + 1, locked_out = false
     where user_id = r.user_id and session_id = r.session_id;
  end if;
  perform public.log_event(case when p_approve then 'extra_attempt_approved' else 'extra_attempt_rejected' end,'exam', r.user_id,
    jsonb_build_object('session', r.session_id));
  perform public.notify(r.user_id,'exam', case when p_approve then 'Extra attempt approved' else 'Extra attempt rejected' end);
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'decide_extra_attempt', null);
end $$;

-- ---------- Practice / revision (never consumes official attempts) ----------
create or replace function public.practice_questions(p_session uuid, p_lang text, p_n int default 5)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_active();
  if not public.session_unlocked(auth.uid(), p_session) then raise exception 'SESSION_LOCKED'; end if;
  -- practice pools reveal answers (they are for learning); official pool is never exposed here
  return (select coalesce(jsonb_agg(jsonb_build_object('id',id,'question',question,'options',options,
            'correct_index',correct_index,'explanation',explanation,'topic',topic)), '[]')
          from (select * from questions where session_id=p_session and lang=p_lang and pool in ('chapter_check','revision')
                and is_active order by random() limit least(greatest(p_n,1),20)) t);
end $$;

create or replace function public.complete_revision(p_task uuid, p_score int)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.require_active();
  update revision_tasks set completed_at = now(), score = p_score
   where id = p_task and user_id = auth.uid() and completed_at is null;
  if not found then raise exception 'NOT_FOUND'; end if;
  perform public.log_event('revision_completed','revision', auth.uid(), jsonb_build_object('task',p_task,'score',p_score));
end $$;

-- ---------- Market assignments ----------
create or replace function public.submit_assignment(p_assignment uuid, p_text text, p_files jsonb default '[]')
returns uuid language plpgsql security definer set search_path = public as $$
declare v_session uuid; v_id uuid;
begin
  perform public.require_active();
  select session_id into v_session from assignments where id = p_assignment;
  if not exists(select 1 from session_progress where user_id=auth.uid() and session_id=v_session and passed_at is not null) then
    raise exception 'PASS_SESSION_EXAM_FIRST'; end if;
  if exists(select 1 from assignment_submissions where assignment_id=p_assignment and user_id=auth.uid() and status in ('submitted','approved')) then
    raise exception 'ALREADY_SUBMITTED'; end if;
  insert into assignment_submissions(assignment_id, user_id, text_body, files) values (p_assignment, auth.uid(), left(p_text, 5000), coalesce(p_files,'[]'))
  returning id into v_id;
  perform public.log_event('assignment_submitted','assignments', auth.uid(), jsonb_build_object('assignment',p_assignment));
  return v_id;
end $$;

create or replace function public.review_assignment(p_submission uuid, p_status public.sub_status, p_feedback text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare s assignment_submissions; v_session uuid;
begin
  perform public.require_active();
  if p_status = 'submitted' then raise exception 'BAD_STATUS'; end if;
  select * into s from assignment_submissions where id = p_submission for update;
  if s.id is null then raise exception 'NOT_FOUND'; end if;
  if s.user_id = auth.uid()
     or not public.has_perm(auth.uid(), case when p_status='approved' then 'manager_review.approve' else 'manager_review.reject' end)
     or not public.can_see_user(auth.uid(), s.user_id) then
    raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  update assignment_submissions set status = p_status, feedback = left(p_feedback,2000), reviewed_by = auth.uid(), reviewed_at = now()
   where id = s.id;
  perform public.log_event('assignment_reviewed','assignments', s.user_id, jsonb_build_object('submission',s.id,'status',p_status));
  perform public.notify(s.user_id,'assignment','Assignment '||replace(p_status::text,'_',' '), p_feedback);
  if p_status = 'approved' then
    select session_id into v_session from assignments where id = s.assignment_id;
    perform public.try_unlock_next(s.user_id, v_session);
  end if;
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'review_assignment', null);
end $$;

-- ---------- Salesman dashboard (one round trip) ----------
create or replace function public.my_dashboard()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  perform public.require_active();
  return jsonb_build_object(
    'profile', (select jsonb_build_object('name',full_name,'lang',preferred_lang,'role',role_key) from profiles where id=v_uid),
    'programmes', (select coalesce(jsonb_agg(jsonb_build_object(
        'id',p.id,'title',p.title,'deadline_at',ta.deadline_at,'completed_at',ta.completed_at,
        'total',(select count(*) from sessions s where s.programme_id=p.id and s.is_published),
        'passed',(select count(*) from session_progress sp join sessions s on s.id=sp.session_id
                  where sp.user_id=v_uid and s.programme_id=p.id and sp.passed_at is not null))),'[]')
      from training_assignments ta join programmes p on p.id=ta.programme_id where ta.user_id=v_uid),
    'sessions', (select coalesce(jsonb_agg(jsonb_build_object(
        'id',s.id,'seq',s.seq,'title',s.title,'programme_id',s.programme_id,'duration',s.video_duration_sec,
        'video_provider',s.video_provider,'video_ref',s.video_ref,
        'unlocked',sp.unlocked_at is not null,'passed',sp.passed_at is not null,'locked_out',coalesce(sp.locked_out,false),
        'attempts_used',coalesce(sp.attempts_used,0),'attempts_allowed',3+coalesce(sp.extra_attempts,0),
        'video_done',coalesce(sp.video_completed_cycle >= sp.watch_cycle,false),'best_score',sp.best_score,
        'resume_at',(select last_position from video_progress v where v.user_id=v_uid and v.session_id=s.id and v.watch_cycle=sp.watch_cycle),
        'watched_pct',(select round(100.0*length(replace(watched_buckets::text,'0',''))/greatest(length(watched_buckets),1),0)
                       from video_progress v where v.user_id=v_uid and v.session_id=s.id and v.watch_cycle=sp.watch_cycle)
      ) order by s.programme_id, s.seq),'[]')
      from sessions s join training_assignments ta on ta.programme_id=s.programme_id and ta.user_id=v_uid
      left join session_progress sp on sp.session_id=s.id and sp.user_id=v_uid where s.is_published),
    'revision_due', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'session_id',session_id,'day',day_offset,'due_on',due_on)),'[]')
      from revision_tasks where user_id=v_uid and completed_at is null and due_on <= (now() at time zone 'Asia/Kolkata')::date),
    'assignments_pending', (select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'title',a.title,'session_id',a.session_id,
         'status',(select s.status from assignment_submissions s where s.assignment_id=a.id and s.user_id=v_uid order by created_at desc limit 1),
         'feedback',(select s.feedback from assignment_submissions s where s.assignment_id=a.id and s.user_id=v_uid order by created_at desc limit 1))),'[]')
      from assignments a join session_progress sp on sp.session_id=a.session_id and sp.user_id=v_uid and sp.passed_at is not null
      where not exists(select 1 from assignment_submissions s where s.assignment_id=a.id and s.user_id=v_uid and s.status='approved')),
    'unread_notifications', (select count(*) from notifications where user_id=v_uid and read_at is null)
  );
end $$;

-- ---------- Admin command centre metrics (scoped to what the caller may see) ----------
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
    'active', (select count(*) from visible where status='ACTIVE'),
    'inactive', (select count(*) from visible where status in ('SUSPENDED','DEACTIVATED')),
    'not_started', (select count(*) from training_assignments ta join visible v on v.id=ta.user_id where ta.started_at is null),
    'in_progress', (select count(*) from training_assignments ta join visible v on v.id=ta.user_id where ta.started_at is not null and ta.completed_at is null),
    'behind_schedule', (select count(*) from training_assignments ta join visible v on v.id=ta.user_id where ta.completed_at is null and ta.deadline_at < now()),
    'completed', (select count(*) from training_assignments ta join visible v on v.id=ta.user_id where ta.completed_at is not null),
    'exam_failures_7d', (select count(*) from exam_attempts e join visible v on v.id=e.user_id where e.passed = false and e.submitted_at > now() - interval '7 days'),
    'extra_attempts_pending', (select count(*) from extra_attempt_requests r join visible v on v.id=r.user_id where r.status='pending'),
    'assignments_pending_review', (select count(*) from assignment_submissions s join visible v on v.id=s.user_id where s.status='submitted'),
    'high_risk_alerts_7d', case when public.has_perm(v_uid,'security_alerts.view') then
        (select count(*) from audit_log where risk in ('high','critical') and created_at > now() - interval '7 days') else null end
  ));
end $$;

-- =====================================================================
-- RLS for training tables
-- =====================================================================
alter table public.programmes enable row level security;
alter table public.sessions enable row level security;
alter table public.chapters enable row level security;
alter table public.questions enable row level security;
alter table public.training_assignments enable row level security;
alter table public.session_progress enable row level security;
alter table public.video_progress enable row level security;
alter table public.exam_attempts enable row level security;
alter table public.extra_attempt_requests enable row level security;
alter table public.revision_tasks enable row level security;
alter table public.flashcards enable row level security;
alter table public.assignments enable row level security;
alter table public.assignment_submissions enable row level security;
alter table public.roleplay_sessions enable row level security;
alter table public.notifications enable row level security;

-- content: active employees read published content of programmes assigned to them; content managers read/write all
create policy prog_read on public.programmes for select to authenticated using (
  public.my_perm('training_programmes.view') or (public.caller_active() and exists(select 1 from training_assignments t where t.programme_id=id and t.user_id=auth.uid())));
create policy prog_write on public.programmes for all to authenticated
  using (public.my_perm('training_programmes.edit')) with check (public.my_perm('training_programmes.edit') or public.my_perm('training_programmes.create'));
create policy sess_read on public.sessions for select to authenticated using (
  public.my_perm('sessions_chapters.view') or (public.caller_active() and is_published and public.session_unlocked(auth.uid(), id)));
create policy sess_write on public.sessions for all to authenticated
  using (public.my_perm('sessions_chapters.edit')) with check (public.my_perm('sessions_chapters.edit') or public.my_perm('sessions_chapters.create'));
create policy chap_read on public.chapters for select to authenticated using (
  public.my_perm('learning_material.view') or (public.caller_active() and public.session_unlocked(auth.uid(), session_id)));
create policy chap_write on public.chapters for all to authenticated
  using (public.my_perm('learning_material.edit')) with check (public.my_perm('learning_material.edit') or public.my_perm('learning_material.create'));
-- questions (with correct answers) are NEVER readable by learners directly
create policy q_read on public.questions for select to authenticated using (public.my_perm('question_bank.view'));
create policy q_write on public.questions for all to authenticated
  using (public.my_perm('question_bank.edit')) with check (public.my_perm('question_bank.edit') or public.my_perm('question_bank.create'));
create policy fc_read on public.flashcards for select to authenticated using (
  public.my_perm('smart_revision.view') or (public.caller_active() and public.session_unlocked(auth.uid(), session_id)));
create policy fc_write on public.flashcards for all to authenticated using (public.my_perm('smart_revision.manage')) with check (public.my_perm('smart_revision.manage'));
create policy asg_read on public.assignments for select to authenticated using (
  public.my_perm('market_assignments.view') or (public.caller_active() and public.session_unlocked(auth.uid(), session_id)));
create policy asg_write on public.assignments for all to authenticated
  using (public.my_perm('market_assignments.edit')) with check (public.my_perm('market_assignments.edit') or public.my_perm('market_assignments.create'));

-- personal records: self, or authorised viewer within data scope
create policy ta_read on public.training_assignments for select to authenticated using (
  (user_id = auth.uid() and public.caller_active()) or (public.my_perm('employee_performance.view') and public.i_can_see(user_id)));
create policy sp_read on public.session_progress for select to authenticated using (
  (user_id = auth.uid() and public.caller_active()) or (public.my_perm('employee_performance.view') and public.i_can_see(user_id)));
create policy vp_read on public.video_progress for select to authenticated using (
  (user_id = auth.uid() and public.caller_active()) or (public.my_perm('employee_performance.view') and public.i_can_see(user_id)));
create policy ea_read on public.exam_attempts for select to authenticated using (
  (user_id = auth.uid() and public.caller_active()) or (public.my_perm('exam_results.view') and public.i_can_see(user_id)));
create policy ear_read on public.extra_attempt_requests for select to authenticated using (
  (user_id = auth.uid() and public.caller_active()) or (public.my_perm('extra_attempts.view') and public.i_can_see(user_id)));
create policy rt_read on public.revision_tasks for select to authenticated using (
  (user_id = auth.uid() and public.caller_active()) or (public.my_perm('smart_revision.view') and public.i_can_see(user_id)));
create policy sub_read on public.assignment_submissions for select to authenticated using (
  (user_id = auth.uid() and public.caller_active()) or (public.my_perm('manager_review.view') and public.i_can_see(user_id)));
create policy rp_sess_read on public.roleplay_sessions for select to authenticated using (
  (user_id = auth.uid() and public.caller_active()) or (public.my_perm('ai_roleplay.view') and public.i_can_see(user_id)));
create policy rp_sess_insert on public.roleplay_sessions for insert to authenticated with check (
  user_id = auth.uid() and public.caller_active());
create policy notif_read on public.notifications for select to authenticated using (user_id = auth.uid());
create policy notif_update on public.notifications for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

grant select on all tables in schema public to authenticated;
grant insert, update, delete on public.programmes, public.sessions, public.chapters, public.questions,
  public.flashcards, public.assignments to authenticated;
grant insert on public.roleplay_sessions to authenticated;
grant update (read_at) on public.notifications to authenticated;
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
revoke execute on function public.bootstrap_super_admin(text) from authenticated;
revoke execute on function public.try_unlock_next(uuid, uuid) from authenticated;
revoke execute on function public.notify(uuid, text, text, text, text) from authenticated;
revoke execute on function public.log_event(text, text, uuid, jsonb, public.risk_level, text) from authenticated;
revoke execute on function public.log_denial(text, text, uuid, jsonb) from authenticated;
revoke execute on function public.mark_trusted() from authenticated;
