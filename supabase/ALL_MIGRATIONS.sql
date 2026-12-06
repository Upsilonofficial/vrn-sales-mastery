-- VRN Sales Mastery: all migrations in order. Paste into Supabase SQL Editor once and press Run.

-- ===== supabase/migrations/0001_core_identity_rbac.sql =====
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

-- ===== supabase/migrations/0002_training_exam_engine.sql =====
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

-- ===== supabase/migrations/0003_alerts_analytics_engagement.sql =====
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

-- ===== supabase/migrations/0004_private_storage.sql =====
-- =====================================================================
-- VRN SALES MASTERY — 0004 Private storage for assignment photos/audio and roleplay recordings.
-- Files are never public: the app requests short-lived signed URLs (5 minutes).
-- =====================================================================
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('submissions', 'submissions', false, 26214400,
        array['image/jpeg','image/png','image/webp','audio/mpeg','audio/mp4','audio/webm','audio/ogg','video/mp4','application/pdf'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

-- Upload only into your own folder: submissions/{your user id}/...
create policy vrn_upload_own_folder on storage.objects for insert to authenticated
  with check (bucket_id = 'submissions' and (storage.foldername(name))[1] = auth.uid()::text and public.caller_active());
-- Read: the owner, or a reviewer who holds the permission AND may see that employee
create policy vrn_read_authorised on storage.objects for select to authenticated
  using (bucket_id = 'submissions' and (((storage.foldername(name))[1] = auth.uid()::text and public.caller_active()) or public.can_open_media(name)));
-- Delete: owner only (retention clean-up runs with the service role)
create policy vrn_remove_own on storage.objects for delete to authenticated
  using (bucket_id = 'submissions' and (storage.foldername(name))[1] = auth.uid()::text);

-- ===== supabase/migrations/0005_supabase_grants_hardening.sql =====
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

-- ===== supabase/migrations/0006_daily_jobs_cron.sql =====
-- =====================================================================
-- VRN SALES MASTERY — 0006 Daily job (Supabase pg_cron). 03:30 UTC = 09:00 IST.
-- Deadline reminders (7/3/1 days), follow-ups due, rate-limit cleanup. Not applied in local tests.
-- =====================================================================
create extension if not exists pg_cron;
select cron.schedule('vrn-daily', '30 3 * * *', 'select public.run_daily_jobs()');

-- ===== supabase/migrations/0007_advisor_hardening.sql =====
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
