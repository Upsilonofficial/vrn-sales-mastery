-- End-to-end database tests. Run against a fresh DB with stub + migrations applied.
-- psql -v ON_ERROR_STOP=1 -f tests/rbac_and_exam_tests.sql
\set ON_ERROR_STOP 1
\set QUIET 1
\set sa  '''00000000-0000-0000-0000-0000000000a1'''
\set ad  '''00000000-0000-0000-0000-0000000000a2'''
\set mg  '''00000000-0000-0000-0000-0000000000a3'''
\set s1  '''00000000-0000-0000-0000-0000000000b1'''
\set s2  '''00000000-0000-0000-0000-0000000000b2'''
\set s3  '''00000000-0000-0000-0000-0000000000b3'''
\set nu  '''00000000-0000-0000-0000-0000000000c1'''
\set as_sa 'reset role; select set_config(''request.jwt.claims'', ''{"sub":"00000000-0000-0000-0000-0000000000a1","iat":9999999999}'', false); set role authenticated;'
\set as_ad 'reset role; select set_config(''request.jwt.claims'', ''{"sub":"00000000-0000-0000-0000-0000000000a2","iat":9999999999}'', false); set role authenticated;'
\set as_mg 'reset role; select set_config(''request.jwt.claims'', ''{"sub":"00000000-0000-0000-0000-0000000000a3","iat":9999999999}'', false); set role authenticated;'
\set as_s1 'reset role; select set_config(''request.jwt.claims'', ''{"sub":"00000000-0000-0000-0000-0000000000b1","iat":9999999999}'', false); set role authenticated;'
\set as_nu 'reset role; select set_config(''request.jwt.claims'', ''{"sub":"00000000-0000-0000-0000-0000000000c1","iat":9999999999}'', false); set role authenticated;'
\set as_db 'reset role; select set_config(''request.jwt.claims'', '''', false);'
\pset tuples_only on
\o /dev/null
\pset format unaligned

\echo '--- 1. Registration flow & account states'
\o /dev/null
:as_db
insert into auth.users(id,email,raw_user_meta_data,email_confirmed_at) values
 (:sa,'sa@vrn.test','{"full_name":"Super Admin","mobile":"9000000001","city":"Ahmedabad","state":"Gujarat"}',now()),
 (:ad,'ad@vrn.test','{"full_name":"Asha Admin","mobile":"9000000002","city":"Ahmedabad","state":"Gujarat"}',now()),
 (:mg,'mg@vrn.test','{"full_name":"Mehul Manager","mobile":"9000000003","city":"Surat","state":"Gujarat"}',now()),
 (:s1,'s1@vrn.test','{"full_name":"Ravi Sales","mobile":"9000000004","city":"Surat","state":"Gujarat"}',now()),
 (:s2,'s2@vrn.test','{"full_name":"Kiran Sales","mobile":"9000000005","city":"Vadodara","state":"Gujarat"}',now()),
 (:s3,'s3@vrn.test','{"full_name":"Amit Sales","mobile":"9000000006","city":"Mumbai","state":"Maharashtra"}',now()),
 (:nu,'nu@vrn.test','{"full_name":"New User","mobile":"9000000007","city":"Rajkot","state":"Gujarat"}',null);
do $$ begin
  assert (select status from profiles where email='nu@vrn.test') = 'EMAIL_UNVERIFIED', 'unverified state';
  assert (select status from profiles where email='s1@vrn.test') = 'PENDING_APPROVAL', 'pending state';
end $$;
update auth.users set email_confirmed_at = now() where email='nu@vrn.test';
do $$ begin assert (select status from profiles where email='nu@vrn.test') = 'PENDING_APPROVAL', 'verify -> pending'; end $$;
select public.bootstrap_super_admin('sa@vrn.test');
do $$ begin
  begin perform public.bootstrap_super_admin('ad@vrn.test'); assert false, 'second bootstrap must fail';
  exception when others then assert sqlerrm = 'SUPER_ADMIN_ALREADY_EXISTS', sqlerrm; end;
end $$;

\o
\echo '--- 2. Pending users are locked out of internal features'
\o /dev/null
:as_nu
do $$ begin
  begin perform public.my_dashboard(); assert false, 'pending must not reach dashboard';
  exception when insufficient_privilege then null; end;
  assert (select count(*) from profiles) = 1, 'pending user sees only own profile';
end $$;

\o
\echo '--- 3. Super Admin approves, sets roles, assigns manager & scopes'
\o /dev/null
:as_sa
do $$ declare r jsonb; begin
  foreach r in array array[
    public.admin_set_status('00000000-0000-0000-0000-0000000000a2','ACTIVE'),
    public.admin_set_status('00000000-0000-0000-0000-0000000000a3','ACTIVE'),
    public.admin_set_status('00000000-0000-0000-0000-0000000000b1','ACTIVE'),
    public.admin_set_status('00000000-0000-0000-0000-0000000000b2','ACTIVE'),
    public.admin_set_status('00000000-0000-0000-0000-0000000000b3','ACTIVE'),
    public.admin_set_role('00000000-0000-0000-0000-0000000000a2','admin'),
    public.admin_set_role('00000000-0000-0000-0000-0000000000a3','manager'),
    public.admin_assign_manager('00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000a3'),
    public.set_data_scope('00000000-0000-0000-0000-0000000000a2','state','Gujarat',true)
  ] loop assert (r->>'ok')::boolean, r::text; end loop;
end $$;

\o
\echo '--- 4. Self-escalation via direct UPDATE is neutralised and logged'
\o /dev/null
:as_s1
do $$ begin
  -- layer 1: column privileges — role/status are not updatable by clients at all
  begin update profiles set role_key='super_admin' where id = auth.uid(); assert false, 'role update must fail';
  exception when insufficient_privilege then null; end;
  begin update profiles set status='ACTIVE' where id = auth.uid(); assert false, 'status update must fail';
  exception when insufficient_privilege then null; end;
end $$;
-- layer 1b: scope fields (region/team) are not client-writable either; ordinary fields are
do $$ begin
  begin update profiles set region='ALL-INDIA' where id = auth.uid(); assert false, 'region update must fail';
  exception when insufficient_privilege then null; end;
end $$;
update profiles set full_name='Ravi K Sales' where id = :s1;
:as_db
do $$ begin
  assert (select role_key from profiles where id='00000000-0000-0000-0000-0000000000b1') = 'salesman', 'role must not change';
  assert (select region from profiles where id='00000000-0000-0000-0000-0000000000b1') is null, 'scope field unchanged';
  assert (select full_name from profiles where id='00000000-0000-0000-0000-0000000000b1') = 'Ravi K Sales', 'ordinary field saved';
end $$;
-- layer 2 (trigger) still guards definer/edge paths: a trusted-less update by a signed-in user is reverted
:as_s1
reset role;
do $$ begin
  perform set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1"}', true);
  update profiles set status = 'SUSPENDED' where id = '00000000-0000-0000-0000-0000000000b1';
  assert (select status from profiles where id='00000000-0000-0000-0000-0000000000b1') = 'ACTIVE', 'trigger reverted status';
  assert exists(select 1 from audit_log where event_type='privilege_escalation_attempt' and actor_id='00000000-0000-0000-0000-0000000000b1'), 'logged';
end $$;

\echo '--- 5. Salesman cannot grant permissions; denial persists in audit log'
\o /dev/null
:as_s1
do $$ declare r jsonb; begin
  r := public.set_user_permission('00000000-0000-0000-0000-0000000000b1','permissions.manage','grant');
  assert r->>'error' = 'CANNOT_CHANGE_OWN_PERMISSIONS', r::text;
  r := public.set_user_permission('00000000-0000-0000-0000-0000000000b2','employees.view','grant');
  assert r->>'error' = 'OUTSIDE_DELEGATION_SCOPE', r::text;
  r := public.admin_set_role('00000000-0000-0000-0000-0000000000b1','admin');
  assert r->>'error' = 'CANNOT_CHANGE_OWN_ROLE', r::text;
end $$;
:as_db
do $$ begin
  assert (select count(*) from audit_log where actor_id='00000000-0000-0000-0000-0000000000b1' and status='blocked') >= 4, 'denials logged';
  assert not exists(select 1 from user_permission_overrides where user_id='00000000-0000-0000-0000-0000000000b2'), 'nothing granted';
end $$;

\o
\echo '--- 6. Delegation: Admin can only pass on what Super Admin let them delegate'
\o /dev/null
:as_ad
do $$ declare r jsonb; begin
  r := public.set_user_permission('00000000-0000-0000-0000-0000000000a3','reports.view','grant');
  assert r->>'error' = 'OUTSIDE_DELEGATION_SCOPE', 'admin has no delegate right yet: '||r::text;
end $$;
:as_sa
do $$ declare r jsonb; begin
  r := public.save_user_permissions('00000000-0000-0000-0000-0000000000a2',
    '[{"perm":"permissions.delegate","effect":"grant"},{"perm":"reports.view","effect":"grant","can_delegate":true},{"perm":"reports.export","effect":"grant"}]');
  assert (r->>'ok')::boolean and (r->>'applied')::int = 3, r::text;
end $$;
:as_ad
do $$ declare r jsonb; begin
  r := public.set_user_permission('00000000-0000-0000-0000-0000000000a3','reports.view','grant');
  assert (r->>'ok')::boolean, 'delegable perm: '||r::text;
  r := public.set_user_permission('00000000-0000-0000-0000-0000000000a3','reports.export','grant');
  assert r->>'error' = 'OUTSIDE_DELEGATION_SCOPE', 'held but not delegable: '||r::text;
  r := public.set_user_permission('00000000-0000-0000-0000-0000000000a3','reports.view','grant', true);
  assert r->>'error' = 'OUTSIDE_DELEGATION_SCOPE', 'only Super Admin hands out re-delegation: '||r::text;
  r := public.set_user_permission('00000000-0000-0000-0000-0000000000b3','reports.view','grant');
  assert r->>'error' = 'OUTSIDE_DELEGATION_SCOPE', 'Maharashtra employee outside Gujarat scope: '||r::text;
  r := public.set_user_permission('00000000-0000-0000-0000-0000000000a1','reports.view','revoke');
  assert r->>'error' = 'OUTSIDE_DELEGATION_SCOPE', 'cannot touch a senior: '||r::text;
  -- batch is all-or-nothing
  r := public.save_user_permissions('00000000-0000-0000-0000-0000000000a3','[{"perm":"reports.view","effect":"revoke"},{"perm":"audit_logs.view","effect":"grant"}]');
  assert r->>'error' = 'OUTSIDE_DELEGATION_SCOPE', r::text;
end $$;
:as_db
do $$ begin
  assert (select effect from user_permission_overrides where user_id='00000000-0000-0000-0000-0000000000a3' and permission_key='reports.view') = 'grant',
    'failed batch rolled back the first change';
  assert public.has_perm('00000000-0000-0000-0000-0000000000a3','reports.view');
  assert not public.has_perm('00000000-0000-0000-0000-0000000000a3','reports.export');
  -- View never implies Delete/Approve/Manage
  assert not public.has_perm('00000000-0000-0000-0000-0000000000a3','employees.delete');
end $$;

\o
\echo '--- 7. Hierarchical data access'
\o /dev/null
:as_mg
do $$ begin
  assert (select count(*) from profiles) = 2, 'manager sees self + own team member (s1) only, got '||(select count(*) from profiles);
end $$;
:as_ad
do $$ begin
  assert not exists(select 1 from profiles where state='Maharashtra'), 'admin scoped to Gujarat';
  assert exists(select 1 from profiles where id='00000000-0000-0000-0000-0000000000b2'), 'admin sees Gujarat salesman';
  assert not exists(select 1 from profiles where id='00000000-0000-0000-0000-0000000000a1'), 'admin cannot see Super Admin';
end $$;
:as_s1
do $$ begin assert (select count(*) from profiles) = 1, 'salesman sees only self'; end $$;

\o
\echo '--- 8. Last Super Admin protection & immutable audit'
\o /dev/null
:as_sa
do $$ declare r jsonb; begin
  r := public.admin_set_status('00000000-0000-0000-0000-0000000000a1','SUSPENDED');
  assert r->>'error' = 'CANNOT_CHANGE_OWN_STATUS', r::text;
end $$;
:as_db
do $$ begin
  begin update audit_log set status='x'; assert false, 'audit must be immutable';
  exception when insufficient_privilege then null; end;
  begin delete from audit_log; assert false, 'audit must be immutable';
  exception when insufficient_privilege then null; end;
end $$;

\o
\echo '--- 9. Content setup'
\o /dev/null
:as_db
insert into programmes(id,title) values ('10000000-0000-0000-0000-000000000001','{"en":"Field Sales Foundation"}');
insert into sessions(id,programme_id,seq,title,video_ref,video_duration_sec,is_published) values
 ('20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001',1,'{"en":"Session 1"}','vid1',10,true),
 ('20000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001',2,'{"en":"Session 2"}','vid2',10,true);
insert into questions(session_id,lang,question,options,correct_index,explanation)
select s, 'hi', 'Q'||g||' of '||right(s::text,1), '["A","B","C","D"]', g % 4, 'because'
from unnest(array['20000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000002']::uuid[]) s, generate_series(1,15) g;
insert into assignments(id,session_id,title,instructions,mandatory) values
 ('30000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','{"en":"Visit 5 retailers"}','{"en":"Visit and report"}',true);

:as_sa
do $$ declare r jsonb; begin
  r := public.assign_training('00000000-0000-0000-0000-0000000000b1','10000000-0000-0000-0000-000000000001');
  assert (r->>'ok')::boolean, r::text; end $$;

\o
\echo '--- 10. Deadline starts at first login after assignment (server-side)'
\o /dev/null
:as_s1
select public.record_login('test','1.0') \g /dev/null
do $$ begin
  assert (select deadline_at - started_at from training_assignments) = interval '15 days', 'deadline 15 days';
  assert (select count(*) from questions) = 0, 'learner cannot read question bank / correct answers';
end $$;

\o
\echo '--- 11. No skipping, no exam before 100% video'
\o /dev/null
do $$ declare r jsonb; begin
  r := public.start_exam('20000000-0000-0000-0000-000000000002','hi');
  assert r->>'error' = 'SESSION_LOCKED', 'session 2 locked: '||r::text;
  begin perform public.start_exam('20000000-0000-0000-0000-000000000001','hi'); assert false;
  exception when others then assert sqlerrm='VIDEO_NOT_COMPLETED', sqlerrm; end;
end $$;
-- seeking straight to the end does not complete the video
select public.video_heartbeat('20000000-0000-0000-0000-000000000001', 0, 'playing') \g /dev/null
select public.video_heartbeat('20000000-0000-0000-0000-000000000001', 10, 'playing')->>'completed' as seek_completed \gset
\echo seek-to-end completed? :seek_completed
\o /dev/null

\o
\echo '--- SQL section done (exam flow continues in exam_flow_test.py)'
\o /dev/null
