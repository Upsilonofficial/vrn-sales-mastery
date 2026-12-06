-- =====================================================================
-- VRN SALES MASTERY — 0001 Core identity, dynamic RBAC, data scopes, audit
-- Target: Supabase (PostgreSQL 15+). All rules enforced in the database.
-- =====================================================================
create extension if not exists pgcrypto;

-- ---------- Types ----------
create type public.account_status as enum
  ('EMAIL_UNVERIFIED','PENDING_APPROVAL','ACTIVE','REJECTED','SUSPENDED','DEACTIVATED','CORRECTION_REQUESTED');
create type public.scope_type as enum ('all','state','city','region','team','manager','employee');
create type public.override_effect as enum ('grant','revoke');
create type public.risk_level as enum ('info','low','medium','high','critical');

-- ---------- Roles (dynamic; level defines hierarchy) ----------
create table public.roles (
  key         text primary key check (key ~ '^[a-z_]{3,40}$'),
  name        jsonb not null,               -- {"en": "...", "hi": "...", "gu": "..."}
  level       int  not null check (level between 1 and 100),
  is_system   boolean not null default false,
  created_at  timestamptz not null default now()
);
insert into public.roles(key,name,level,is_system) values
 ('super_admin','{"en":"Super Admin","hi":"सुपर एडमिन","gu":"સુપર એડમિન"}',100,true),
 ('admin',      '{"en":"Admin","hi":"एडमिन","gu":"એડમિન"}',75,true),
 ('manager',    '{"en":"Manager","hi":"मैनेजर","gu":"મેનેજર"}',50,true),
 ('salesman',   '{"en":"Salesman","hi":"सेल्समैन","gu":"સેલ્સમેન"}',10,true);

-- ---------- Permission catalogue (module × action) ----------
create table public.permission_modules (
  key        text primary key,
  sort_order int not null,
  name       jsonb not null
);
create table public.permissions (
  key         text primary key,               -- e.g. 'employees.edit'
  module_key  text not null references public.permission_modules(key) on delete cascade,
  action      text not null check (action in ('view','create','edit','delete','approve','reject','assign','export','manage','delegate')),
  sensitive   boolean not null default false, -- requires confirmation in UI
  unique (module_key, action)
);

with m(key, ord, en, actions) as (values
 ('dashboard',1,'Dashboard Access','{view}'::text[]),
 ('employees',2,'Employee Management','{view,create,edit,delete,assign,export}'),
 ('registrations',3,'Registration Approval','{view,approve,reject}'),
 ('employee_profile',4,'Employee Profile View/Edit','{view,edit}'),
 ('admins',5,'Admin Management','{view,create,edit,delete,manage}'),
 ('managers',6,'Manager Management','{view,create,edit,delete,manage}'),
 ('roles',7,'Role Management','{view,create,edit,delete,manage}'),
 ('permissions',8,'Permission Management','{view,manage,delegate}'),
 ('training_programmes',9,'Training Programme Management','{view,create,edit,delete,assign}'),
 ('video_library',10,'Video Library Management','{view,create,edit,delete}'),
 ('sessions_chapters',11,'Session and Chapter Management','{view,create,edit,delete}'),
 ('learning_material',12,'Learning Material Management','{view,create,edit,delete}'),
 ('question_bank',13,'Question Bank Management','{view,create,edit,delete,export}'),
 ('exam_settings',14,'Examination Settings','{view,edit}'),
 ('exam_results',15,'Exam Results and Attempts','{view,export}'),
 ('extra_attempts',16,'Extra Attempt Approval','{view,approve,reject}'),
 ('smart_revision',17,'Smart Revision Management','{view,manage}'),
 ('ai_roleplay',18,'AI Roleplay Management','{view,manage}'),
 ('market_assignments',19,'Market Assignment Management','{view,create,edit,delete,assign}'),
 ('manager_review',20,'Manager Review and Approval','{view,approve,reject}'),
 ('skill_analytics',21,'Skill Analytics','{view,export}'),
 ('employee_performance',22,'Employee Performance','{view,export}'),
 ('reports',23,'Reports and Data Export','{view,export}'),
 ('notifications',24,'Notifications','{view,create,manage}'),
 ('audit_logs',25,'Audit Logs','{view,export}'),
 ('security_alerts',26,'Security Alerts','{view,manage}'),
 ('system_settings',27,'System Settings','{view,edit}'),
 ('backup_recovery',28,'Data Backup and Recovery','{view,manage}')
), ins as (
  insert into public.permission_modules(key,sort_order,name)
  select key, ord, jsonb_build_object('en',en) from m returning key
)
insert into public.permissions(key,module_key,action,sensitive)
select m.key||'.'||a, m.key, a, a in ('delete','approve','manage','delegate','reject')
from m, unnest(m.actions) a;

-- ---------- Teams / regions ----------
create table public.teams (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  region text,
  created_at timestamptz not null default now()
);

-- ---------- Profiles ----------
create table public.profiles (
  id                  uuid primary key references auth.users(id) on delete cascade,
  full_name           text not null check (length(full_name) between 2 and 120),
  mobile              text not null check (mobile ~ '^[0-9+ -]{8,16}$'),
  email               text not null,
  city                text not null,
  state               text not null,
  region              text,
  team_id             uuid references public.teams(id),
  manager_id          uuid references public.profiles(id),
  role_key            text not null default 'salesman' references public.roles(key),
  status              public.account_status not null default 'EMAIL_UNVERIFIED',
  status_note         text,
  preferred_lang      text not null default 'hi' check (preferred_lang in ('en','hi','gu')),
  approved_by         uuid references public.profiles(id),
  approved_at         timestamptz,
  last_login_at       timestamptz,
  sessions_revoked_at timestamptz,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  check (manager_id is null or manager_id <> id)
);
create index on public.profiles(manager_id);
create index on public.profiles(status);
create index on public.profiles(state, city);

-- ---------- Role default permissions (editable by Super Admin, no code change) ----------
create table public.role_permissions (
  role_key        text not null references public.roles(key) on delete cascade,
  permission_key  text not null references public.permissions(key) on delete cascade,
  can_delegate    boolean not null default false,
  primary key (role_key, permission_key)
);

-- ---------- Per-user overrides (direct grant / revoke) ----------
create table public.user_permission_overrides (
  user_id         uuid not null references public.profiles(id) on delete cascade,
  permission_key  text not null references public.permissions(key) on delete cascade,
  effect          public.override_effect not null,
  can_delegate    boolean not null default false,
  granted_by      uuid references public.profiles(id),
  granted_at      timestamptz not null default now(),
  primary key (user_id, permission_key),
  check (effect = 'grant' or can_delegate = false)
);

-- ---------- Data scopes (which employees a user may see) ----------
create table public.user_data_scopes (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  scope       public.scope_type not null,
  value       text,                           -- state/city/region name, team id, manager id, employee id
  granted_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now(),
  unique (user_id, scope, value),
  check ((scope = 'all') = (value is null))
);

-- ---------- Append-only audit / activity log ----------
create table public.audit_log (
  id           bigserial primary key,
  created_at   timestamptz not null default now(),
  actor_id     uuid,
  subject_id   uuid,                           -- employee the event is about
  event_type   text not null,
  module       text not null,
  status       text not null default 'ok',
  risk         public.risk_level not null default 'info',
  details      jsonb not null default '{}'::jsonb,
  device       text,
  app_version  text
);
create index on public.audit_log(created_at desc);
create index on public.audit_log(subject_id, created_at desc);
create index on public.audit_log(risk) where risk in ('high','critical');

create or replace function public.tg_audit_immutable() returns trigger language plpgsql as $$
begin raise exception 'audit_log is append-only' using errcode = '42501'; end $$;
create trigger audit_no_update before update or delete or truncate on public.audit_log
  for each statement execute function public.tg_audit_immutable();

-- =====================================================================
-- Helper functions (SECURITY DEFINER, fixed search_path, bypass RLS safely)
-- =====================================================================
create or replace function public.log_event(
  p_event text, p_module text, p_subject uuid default null, p_details jsonb default '{}'::jsonb,
  p_risk public.risk_level default 'info', p_status text default 'ok')
returns void language sql security definer set search_path = public as $$
  insert into public.audit_log(actor_id, subject_id, event_type, module, status, risk, details, device, app_version)
  values (auth.uid(), p_subject, p_event, p_module, p_status, p_risk, coalesce(p_details,'{}'),
          left(nullif(current_setting('request.headers', true),'')::jsonb->>'x-client-device', 120),
          left(nullif(current_setting('request.headers', true),'')::jsonb->>'x-app-version', 40));
$$;

-- Denials are logged from an EXCEPTION handler (a savepoint), so the log row survives
-- while every change attempted by the blocked call is rolled back.
create or replace function public.log_denial(p_reason text, p_fn text, p_subject uuid default null, p_details jsonb default '{}')
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  insert into public.audit_log(actor_id, subject_id, event_type, module, status, risk, details)
  values (auth.uid(), p_subject,
          case when p_reason in ('ACCOUNT_NOT_ACTIVE') then 'inactive_account_request'
               when p_reason like '%OWN%' or p_reason in ('OUTSIDE_DELEGATION_SCOPE') then 'privilege_escalation_attempt'
               else 'access_denied' end,
          'security', 'blocked',
          case when p_reason in ('ACCOUNT_NOT_ACTIVE','SESSION_LOCKED','VIDEO_NOT_COMPLETED') then 'medium' else 'high' end::public.risk_level,
          coalesce(p_details,'{}') || jsonb_build_object('reason',p_reason,'function',p_fn));
  return jsonb_build_object('ok', false, 'error', p_reason);
end $$;

-- Transaction-local marker set only inside trusted admin functions. Clients cannot call set_config
-- through the API (pg_catalog is not an exposed schema).
create or replace function public.mark_trusted() returns void language sql as $$
  select set_config('vrn.trusted','on',true) $$;

create or replace function public.role_level(p_user uuid) returns int
language sql stable security definer set search_path = public as $$
  select r.level from profiles p join roles r on r.key = p.role_key where p.id = p_user $$;

create or replace function public.is_super_admin(p_user uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from profiles where id = p_user and role_key = 'super_admin' and status = 'ACTIVE') $$;

-- Caller is ACTIVE and their token was issued after any session revocation.
create or replace function public.caller_active() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(
    select 1 from profiles p
    where p.id = auth.uid() and p.status = 'ACTIVE'
      and (p.sessions_revoked_at is null
           or coalesce((auth.jwt()->>'iat')::bigint, 0) >= extract(epoch from p.sessions_revoked_at)::bigint))
$$;

create or replace function public.require_active() returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.caller_active() then
    raise exception 'ACCOUNT_NOT_ACTIVE' using errcode = '42501';
  end if;
end $$;

-- Effective permission = super admin OR ((role default ∪ direct grant) − direct revoke)
create or replace function public.has_perm(p_user uuid, p_perm text) returns boolean
language sql stable security definer set search_path = public as $$
  select case
    when not exists(select 1 from profiles where id = p_user and status = 'ACTIVE') then false
    when public.is_super_admin(p_user) then true
    when exists(select 1 from user_permission_overrides o where o.user_id = p_user and o.permission_key = p_perm and o.effect = 'revoke') then false
    when exists(select 1 from user_permission_overrides o where o.user_id = p_user and o.permission_key = p_perm and o.effect = 'grant') then true
    else exists(select 1 from profiles p join role_permissions rp on rp.role_key = p.role_key
                where p.id = p_user and rp.permission_key = p_perm)
  end $$;

create or replace function public.can_delegate(p_user uuid, p_perm text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_super_admin(p_user) or (
    public.has_perm(p_user, p_perm) and public.has_perm(p_user, 'permissions.delegate') and (
      exists(select 1 from user_permission_overrides o where o.user_id = p_user and o.permission_key = p_perm and o.effect='grant' and o.can_delegate)
      or (not exists(select 1 from user_permission_overrides o where o.user_id = p_user and o.permission_key = p_perm)
          and exists(select 1 from profiles p join role_permissions rp on rp.role_key = p.role_key
                     where p.id = p_user and rp.permission_key = p_perm and rp.can_delegate))))
$$;

create or replace function public.my_perm(p_perm text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.caller_active() and public.has_perm(auth.uid(), p_perm) $$;

-- Is p_target in p_viewer's reporting chain (direct or indirect report)?
create or replace function public.is_in_chain(p_viewer uuid, p_target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  with recursive chain as (
    select id, manager_id, 1 as depth from profiles where id = p_target
    union all
    select p.id, p.manager_id, c.depth + 1 from profiles p join chain c on p.id = c.manager_id where c.depth < 20
  ) select exists(select 1 from chain where manager_id = p_viewer) $$;

-- Hierarchical data access: may p_viewer see records about p_target?
create or replace function public.can_see_user(p_viewer uuid, p_target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select
    p_viewer = p_target
    or public.is_super_admin(p_viewer)
    or public.is_in_chain(p_viewer, p_target)
    or exists (
      select 1 from user_data_scopes s, profiles t
      where s.user_id = p_viewer and t.id = p_target
        and public.role_level(p_target) < public.role_level(p_viewer)
        and (   s.scope = 'all'
             or (s.scope = 'state'    and lower(s.value) = lower(t.state))
             or (s.scope = 'city'     and lower(s.value) = lower(t.city))
             or (s.scope = 'region'   and lower(s.value) = lower(coalesce(t.region,'')))
             or (s.scope = 'team'     and s.value = t.team_id::text)
             or (s.scope = 'manager'  and (s.value = t.manager_id::text or public.is_in_chain(s.value::uuid, t.id)))
             or (s.scope = 'employee' and s.value = t.id::text)))
$$;

create or replace function public.i_can_see(p_target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.caller_active() and public.can_see_user(auth.uid(), p_target) $$;

-- ---------- Rate limiting (per key, fixed window) ----------
create table public.rate_limits (
  key          text primary key,
  window_start timestamptz not null,
  hits         int not null
);
alter table public.rate_limits enable row level security;   -- no policies: functions only

-- Returns false when over the limit (caller returns an error object, so this log row is kept).
create or replace function public.rate_limit(p_key text, p_max int, p_window_sec int)
returns boolean language plpgsql security definer set search_path = public as $$
declare v_hits int;
begin
  insert into rate_limits(key, window_start, hits) values (p_key, now(), 1)
  on conflict (key) do update set
    hits = case when rate_limits.window_start < now() - make_interval(secs => p_window_sec) then 1 else rate_limits.hits + 1 end,
    window_start = case when rate_limits.window_start < now() - make_interval(secs => p_window_sec) then now() else rate_limits.window_start end
  returning hits into v_hits;
  if v_hits > p_max then
    if v_hits = p_max + 1 then   -- log once per window, not on every rejected call
      insert into audit_log(actor_id, event_type, module, status, risk, details)
      values (auth.uid(), 'rate_limited', 'security', 'blocked', 'medium', jsonb_build_object('key', p_key));
    end if;
    return false;
  end if;
  return true;
end $$;

-- =====================================================================
-- Guard: users can never change their own role/status/manager/scope fields directly
-- =====================================================================
create or replace function public.tg_profiles_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and coalesce(current_setting('vrn.trusted', true),'') <> 'on' then
    if new.role_key is distinct from old.role_key or new.status is distinct from old.status
       or new.manager_id is distinct from old.manager_id or new.team_id is distinct from old.team_id
       or new.region is distinct from old.region or new.approved_by is distinct from old.approved_by
       or new.approved_at is distinct from old.approved_at or new.sessions_revoked_at is distinct from old.sessions_revoked_at
       or new.email is distinct from old.email or new.id is distinct from old.id then
      insert into audit_log(actor_id, subject_id, event_type, module, status, risk, details)
      values (auth.uid(), old.id, 'privilege_escalation_attempt', 'security', 'blocked', 'high',
              jsonb_build_object('attempt','direct update of protected profile fields',
                                 'role_to', new.role_key, 'status_to', new.status));
      -- silently keep protected values; only ordinary fields are saved
      new.role_key := old.role_key; new.status := old.status; new.manager_id := old.manager_id;
      new.team_id := old.team_id; new.region := old.region; new.approved_by := old.approved_by;
      new.approved_at := old.approved_at; new.sessions_revoked_at := old.sessions_revoked_at;
      new.email := old.email; new.id := old.id;
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
create trigger profiles_guard before update on public.profiles
  for each row execute function public.tg_profiles_guard();

-- =====================================================================
-- Registration: profile is created by trigger from auth signup metadata
-- Flow: email OTP (creates auth user) -> verify -> set password -> PENDING_APPROVAL
-- =====================================================================
create or replace function public.tg_handle_new_auth_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
begin
  insert into public.profiles(id, full_name, mobile, email, city, state, status, preferred_lang)
  values (new.id,
          coalesce(nullif(m->>'full_name',''), split_part(new.email,'@',1)),
          coalesce(nullif(m->>'mobile',''), '00000000'),
          new.email,
          coalesce(nullif(m->>'city',''), '—'),
          coalesce(nullif(m->>'state',''), '—'),
          (case when new.email_confirmed_at is not null then 'PENDING_APPROVAL' else 'EMAIL_UNVERIFIED' end)::public.account_status,
          coalesce(nullif(m->>'lang',''), 'hi'))
  on conflict (id) do nothing;
  insert into public.audit_log(actor_id, subject_id, event_type, module, details)
  values (new.id, new.id, 'registration', 'auth', jsonb_build_object('email', new.email));
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.tg_handle_new_auth_user();

create or replace function public.tg_handle_email_confirmed() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.email_confirmed_at is null and new.email_confirmed_at is not null then
    perform public.mark_trusted();
    update public.profiles set status = 'PENDING_APPROVAL'
     where id = new.id and status = 'EMAIL_UNVERIFIED';
    insert into public.audit_log(actor_id, subject_id, event_type, module)
    values (new.id, new.id, 'email_verified', 'auth');
  end if;
  return new;
end $$;
create trigger on_auth_user_confirmed after update of email_confirmed_at on auth.users
  for each row execute function public.tg_handle_email_confirmed();

-- =====================================================================
-- Admin operations (all checks server-side, all audited)
-- =====================================================================
create or replace function public.admin_set_status(p_target uuid, p_status public.account_status, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_old public.account_status; v_perm text;
begin
  perform public.mark_trusted();
  perform public.require_active();
  if p_target = auth.uid() then raise exception 'CANNOT_CHANGE_OWN_STATUS' using errcode='42501'; end if;
  select status into v_old from profiles where id = p_target for update;
  if v_old is null then raise exception 'NOT_FOUND'; end if;

  v_perm := case
    when v_old in ('PENDING_APPROVAL','CORRECTION_REQUESTED') and p_status = 'ACTIVE' then 'registrations.approve'
    when v_old in ('PENDING_APPROVAL','CORRECTION_REQUESTED') and p_status in ('REJECTED','CORRECTION_REQUESTED') then 'registrations.reject'
    else 'employees.edit' end;

  if not public.has_perm(auth.uid(), v_perm) or not public.can_see_user(auth.uid(), p_target)
     or (public.role_level(p_target) >= public.role_level(auth.uid()) and not public.is_super_admin(auth.uid())) then
    raise exception 'NOT_AUTHORIZED' using errcode='42501';
  end if;

  -- Never remove the last active Super Admin
  if v_old = 'ACTIVE' and p_status <> 'ACTIVE'
     and (select role_key from profiles where id = p_target) = 'super_admin'
     and (select count(*) from profiles where role_key='super_admin' and status='ACTIVE') <= 1 then
    raise exception 'LAST_SUPER_ADMIN';
  end if;

  update profiles set status = p_status, status_note = p_note,
         approved_by = case when p_status='ACTIVE' and approved_by is null then auth.uid() else approved_by end,
         approved_at = case when p_status='ACTIVE' and approved_at is null then now() else approved_at end,
         sessions_revoked_at = case when p_status in ('SUSPENDED','DEACTIVATED','REJECTED') then now() else sessions_revoked_at end
   where id = p_target;
  perform public.log_event('account_status_changed','employees', p_target,
    jsonb_build_object('from',v_old,'to',p_status,'note',p_note),
    case when p_status in ('SUSPENDED','DEACTIVATED') then 'medium' else 'info' end::public.risk_level);
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'admin_set_status', p_target);
end $$;

create or replace function public.admin_assign_manager(p_target uuid, p_manager uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.mark_trusted();
  perform public.require_active();
  if not public.has_perm(auth.uid(),'employees.assign') or not public.can_see_user(auth.uid(), p_target)
     or (p_manager is not null and not public.can_see_user(auth.uid(), p_manager)) then
    raise exception 'NOT_AUTHORIZED' using errcode='42501';
  end if;
  if p_manager is not null and (p_manager = p_target or public.is_in_chain(p_target, p_manager)) then
    raise exception 'CYCLIC_REPORTING_LINE';
  end if;
  if p_manager is not null and public.role_level(p_manager) <= public.role_level(p_target) then
    raise exception 'MANAGER_MUST_BE_SENIOR';
  end if;
  update profiles set manager_id = p_manager where id = p_target;
  perform public.log_event('manager_assigned','employees', p_target, jsonb_build_object('manager',p_manager));
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'admin_assign_manager', p_target);
end $$;

create or replace function public.admin_set_role(p_target uuid, p_role text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_new_level int; v_old text;
begin
  perform public.mark_trusted();
  perform public.require_active();
  if p_target = auth.uid() then
    raise exception 'CANNOT_CHANGE_OWN_ROLE' using errcode='42501';
  end if;
  select level into v_new_level from roles where key = p_role;
  if v_new_level is null then raise exception 'UNKNOWN_ROLE'; end if;
  select role_key into v_old from profiles where id = p_target for update;

  if not public.is_super_admin(auth.uid()) then
    if not public.has_perm(auth.uid(),'roles.manage') or not public.can_see_user(auth.uid(), p_target)
       or v_new_level >= public.role_level(auth.uid())
       or public.role_level(p_target) >= public.role_level(auth.uid()) then
      raise exception 'NOT_AUTHORIZED' using errcode='42501';
    end if;
  end if;
  if v_old = 'super_admin' and p_role <> 'super_admin'
     and (select count(*) from profiles where role_key='super_admin' and status='ACTIVE') <= 1 then
    raise exception 'LAST_SUPER_ADMIN';
  end if;
  update profiles set role_key = p_role, sessions_revoked_at = now() where id = p_target;
  perform public.log_event('role_changed','roles', p_target, jsonb_build_object('from',v_old,'to',p_role),'medium');
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'admin_set_role', p_target);
end $$;

-- Grant / revoke / clear one permission for one user, within the actor's delegation scope.
-- p_effect: 'grant' | 'revoke' | null (= remove override, fall back to role default)
create or replace function public._apply_user_permission(
  p_target uuid, p_perm text, p_effect public.override_effect, p_can_delegate boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare v_actor uuid := auth.uid(); v_super boolean; v_before jsonb;
begin
  perform public.require_active();
  v_super := public.is_super_admin(v_actor);
  if not exists(select 1 from permissions where key = p_perm) then raise exception 'UNKNOWN_PERMISSION'; end if;
  if p_target = v_actor then
    raise exception 'CANNOT_CHANGE_OWN_PERMISSIONS' using errcode='42501';
  end if;

  if not v_super then
    if not public.has_perm(v_actor,'permissions.delegate')
       or not public.can_delegate(v_actor, p_perm)
       or not public.can_see_user(v_actor, p_target)
       or public.role_level(p_target) >= public.role_level(v_actor)
       or coalesce(p_can_delegate,false) then      -- only Super Admin can hand out re-delegation rights
      raise exception 'OUTSIDE_DELEGATION_SCOPE' using errcode='42501';
    end if;
  end if;

  select to_jsonb(o) into v_before from user_permission_overrides o where user_id = p_target and permission_key = p_perm;
  if p_effect is null then
    delete from user_permission_overrides where user_id = p_target and permission_key = p_perm;
  else
    insert into user_permission_overrides(user_id, permission_key, effect, can_delegate, granted_by)
    values (p_target, p_perm, p_effect, case when p_effect='grant' then coalesce(p_can_delegate,false) else false end, v_actor)
    on conflict (user_id, permission_key) do update
      set effect = excluded.effect, can_delegate = excluded.can_delegate, granted_by = excluded.granted_by, granted_at = now();
  end if;
  perform public.log_event('permission_'||coalesce(p_effect::text,'cleared'),'permissions', p_target,
    jsonb_build_object('perm',p_perm,'can_delegate',p_can_delegate,'before',v_before),'medium');
end $$;

create or replace function public.set_user_permission(
  p_target uuid, p_perm text, p_effect public.override_effect, p_can_delegate boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public._apply_user_permission(p_target, p_perm, p_effect, p_can_delegate);
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'set_user_permission', p_target, jsonb_build_object('perm',p_perm,'effect',p_effect));
end $$;

-- Batch save from the permission screen: [{perm, effect|null, can_delegate}] — all or nothing.
create or replace function public.save_user_permissions(p_target uuid, p_changes jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare c jsonb; n int := 0;
begin
  for c in select * from jsonb_array_elements(p_changes) loop
    perform public._apply_user_permission(p_target, c->>'perm',
      nullif(c->>'effect','')::public.override_effect, coalesce((c->>'can_delegate')::boolean,false));
    n := n + 1;
  end loop;
  return jsonb_build_object('ok', true, 'applied', n);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'save_user_permissions', p_target, jsonb_build_object('changes',p_changes));
end $$;

-- Role defaults: Super Admin only (or roles.manage for roles strictly below the actor, within delegation)
create or replace function public.set_role_permission(p_role text, p_perm text, p_enabled boolean, p_can_delegate boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_active();
  if not public.is_super_admin(auth.uid()) then
    if not public.has_perm(auth.uid(),'roles.manage') or not public.can_delegate(auth.uid(), p_perm)
       or (select level from roles where key = p_role) >= public.role_level(auth.uid()) or p_can_delegate then
      raise exception 'NOT_AUTHORIZED' using errcode='42501';
    end if;
  end if;
  if p_role = 'super_admin' then raise exception 'SUPER_ADMIN_HAS_ALL_PERMISSIONS'; end if;
  if p_enabled then
    insert into role_permissions values (p_role, p_perm, coalesce(p_can_delegate,false))
    on conflict (role_key, permission_key) do update set can_delegate = excluded.can_delegate;
  else
    delete from role_permissions where role_key = p_role and permission_key = p_perm;
  end if;
  perform public.log_event(case when p_enabled then 'role_permission_granted' else 'role_permission_revoked' end,
    'permissions', null, jsonb_build_object('role',p_role,'perm',p_perm,'can_delegate',p_can_delegate),'medium');
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'set_role_permission', null);
end $$;

create or replace function public.set_data_scope(p_target uuid, p_scope public.scope_type, p_value text, p_enabled boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_active();
  if p_target = auth.uid() then raise exception 'CANNOT_CHANGE_OWN_SCOPE' using errcode='42501'; end if;
  if not public.is_super_admin(auth.uid()) then
    -- a delegator may only hand out scopes they hold themselves (never 'all' unless they hold 'all')
    if not public.has_perm(auth.uid(),'permissions.delegate') or not public.can_see_user(auth.uid(), p_target)
       or public.role_level(p_target) >= public.role_level(auth.uid())
       or not exists(select 1 from user_data_scopes s where s.user_id = auth.uid()
                     and (s.scope = 'all' or (s.scope = p_scope and s.value is not distinct from p_value))) then
      raise exception 'OUTSIDE_DELEGATION_SCOPE' using errcode='42501';
    end if;
  end if;
  if p_enabled then
    insert into user_data_scopes(user_id, scope, value, granted_by) values (p_target, p_scope, p_value, auth.uid())
    on conflict do nothing;
  else
    delete from user_data_scopes where user_id = p_target and scope = p_scope and value is not distinct from p_value;
  end if;
  perform public.log_event('data_scope_'||case when p_enabled then 'granted' else 'revoked' end,'permissions', p_target,
    jsonb_build_object('scope',p_scope,'value',p_value),'medium');
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'set_data_scope', p_target);
end $$;

create or replace function public.admin_revoke_sessions(p_target uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.mark_trusted();
  perform public.require_active();
  if not (public.has_perm(auth.uid(),'employees.edit') and public.can_see_user(auth.uid(), p_target)) then
    raise exception 'NOT_AUTHORIZED' using errcode='42501'; end if;
  update profiles set sessions_revoked_at = now() where id = p_target;
  perform public.log_event('sessions_revoked','security', p_target, '{}'::jsonb, 'medium');
  return jsonb_build_object('ok', true);
exception when insufficient_privilege then
  return public.log_denial(sqlerrm, 'admin_revoke_sessions', p_target);
end $$;

-- Effective permissions of a user, with source — powers the live preview panel.
create or replace function public.effective_permissions(p_user uuid)
returns table(permission_key text, module_key text, action text, allowed boolean, source text, can_delegate boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (public.caller_active() and (p_user = auth.uid() or (public.has_perm(auth.uid(),'permissions.view') and public.can_see_user(auth.uid(), p_user)))) then
    raise exception 'NOT_AUTHORIZED' using errcode='42501';
  end if;
  return query
  select p.key, p.module_key, p.action, public.has_perm(p_user, p.key),
    case when public.is_super_admin(p_user) then 'super_admin'
         when o.effect = 'revoke' then 'revoked'
         when o.effect = 'grant'  then 'direct'
         when rp.permission_key is not null then 'inherited'
         else 'none' end,
    public.can_delegate(p_user, p.key)
  from permissions p
  left join user_permission_overrides o on o.user_id = p_user and o.permission_key = p.key
  left join profiles u on u.id = p_user
  left join role_permissions rp on rp.role_key = u.role_key and rp.permission_key = p.key
  order by p.module_key, p.action;
end $$;

-- One-time bootstrap: only works while no Super Admin exists; callable by service_role / SQL editor only.
create or replace function public.bootstrap_super_admin(p_email text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.mark_trusted();
  if exists(select 1 from profiles where role_key='super_admin' and status='ACTIVE') then
    raise exception 'SUPER_ADMIN_ALREADY_EXISTS';
  end if;
  update profiles set role_key='super_admin', status='ACTIVE', approved_at = now() where lower(email) = lower(p_email);
  if not found then raise exception 'NO_PROFILE_FOR_EMAIL'; end if;
  insert into audit_log(event_type, module, details, risk) values ('super_admin_bootstrap','security', jsonb_build_object('email',p_email),'high');
end $$;
revoke all on function public.bootstrap_super_admin(text) from public, anon, authenticated;

-- Login hook called by the app after every successful sign-in.
create or replace function public.record_login(p_device text default null, p_app_version text default null)
returns public.account_status language plpgsql security definer set search_path = public as $$
declare v_status public.account_status;
begin
  select status into v_status from profiles where id = auth.uid();
  if v_status is null then raise exception 'NO_PROFILE'; end if;
  if v_status = 'ACTIVE' then
    update profiles set last_login_at = now() where id = auth.uid();
  end if;
  insert into audit_log(actor_id, subject_id, event_type, module, status, device, app_version)
  values (auth.uid(), auth.uid(), 'login', 'auth', v_status::text, left(p_device,120), left(p_app_version,40));
  return v_status;
end $$;

-- Client-reported security events (e.g., repeated failed logins counted client-side, tamper detection)
create or replace function public.report_client_event(p_event text, p_details jsonb default '{}')
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_event not in ('logout','password_changed','failed_login','tamper_detected','devtools_open') then
    raise exception 'UNKNOWN_EVENT'; end if;
  perform public.log_event(p_event, 'client', auth.uid(), p_details,
    case when p_event in ('tamper_detected') then 'high' when p_event='failed_login' then 'low' else 'info' end::public.risk_level);
end $$;

-- =====================================================================
-- Default role permissions (editable later in the Admin Panel — not hard-coded logic)
-- =====================================================================
insert into public.role_permissions(role_key, permission_key)
select 'admin', key from public.permissions
where module_key not in ('admins','roles','backup_recovery','system_settings','permissions')
  and action <> 'delete';
insert into public.role_permissions(role_key, permission_key) values
 ('admin','permissions.view');
insert into public.role_permissions(role_key, permission_key) values
 ('manager','dashboard.view'), ('manager','employees.view'), ('manager','employee_profile.view'),
 ('manager','exam_results.view'), ('manager','manager_review.view'), ('manager','manager_review.approve'),
 ('manager','manager_review.reject'), ('manager','employee_performance.view'), ('manager','skill_analytics.view'),
 ('manager','smart_revision.view'), ('manager','ai_roleplay.view'), ('manager','market_assignments.view');

-- =====================================================================
-- Row Level Security
-- =====================================================================
alter table public.roles enable row level security;
alter table public.permission_modules enable row level security;
alter table public.permissions enable row level security;
alter table public.teams enable row level security;
alter table public.profiles enable row level security;
alter table public.role_permissions enable row level security;
alter table public.user_permission_overrides enable row level security;
alter table public.user_data_scopes enable row level security;
alter table public.audit_log enable row level security;

create policy roles_read on public.roles for select to authenticated using (true);
create policy modules_read on public.permission_modules for select to authenticated using (true);
create policy perms_read on public.permissions for select to authenticated using (true);
create policy teams_read on public.teams for select to authenticated using (public.caller_active());
create policy teams_write on public.teams for all to authenticated
  using (public.my_perm('employees.edit')) with check (public.my_perm('employees.edit'));

-- Own profile is always readable (needed to show "pending approval" screen); others need view perm + data scope.
create policy profiles_self_read on public.profiles for select to authenticated using (id = auth.uid());
create policy profiles_scoped_read on public.profiles for select to authenticated
  using ((public.my_perm('employees.view') or public.my_perm('employee_profile.view')) and public.i_can_see(id));
create policy profiles_self_update on public.profiles for update to authenticated
  using (id = auth.uid() and status in ('ACTIVE','CORRECTION_REQUESTED','PENDING_APPROVAL'))
  with check (id = auth.uid());
create policy profiles_scoped_update on public.profiles for update to authenticated
  using (public.my_perm('employee_profile.edit') and public.i_can_see(id)
         and (public.role_level(id) < public.role_level(auth.uid()) or public.is_super_admin(auth.uid())))
  with check (true);

create policy rp_read on public.role_permissions for select to authenticated using (public.my_perm('permissions.view') or public.caller_active());
create policy upo_read on public.user_permission_overrides for select to authenticated
  using (user_id = auth.uid() or (public.my_perm('permissions.view') and public.i_can_see(user_id)));
create policy uds_read on public.user_data_scopes for select to authenticated
  using (user_id = auth.uid() or (public.my_perm('permissions.view') and public.i_can_see(user_id)));
create policy audit_read on public.audit_log for select to authenticated
  using (public.my_perm('audit_logs.view') and (subject_id is null or public.i_can_see(subject_id)));
-- No insert/update/delete policies on RBAC tables or audit_log: writes only through the functions above.

grant select on all tables in schema public to authenticated;
grant update (full_name, mobile, city, state, preferred_lang) on public.profiles to authenticated;
grant update (full_name, mobile, city, state, preferred_lang, region, team_id) on public.profiles to authenticated;
grant insert, update, delete on public.teams to authenticated;
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
revoke execute on function public.bootstrap_super_admin(text) from authenticated;
revoke execute on function public._apply_user_permission(uuid, text, public.override_effect, boolean) from authenticated;
revoke execute on function public.log_denial(text, text, uuid, jsonb) from authenticated;
revoke execute on function public.mark_trusted() from authenticated;
revoke execute on function public.rate_limit(text, int, int) from authenticated;
revoke execute on function public.log_event(text, text, uuid, jsonb, public.risk_level, text) from authenticated;
