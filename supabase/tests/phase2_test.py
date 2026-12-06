"""Phase-2 tests: security alerts (S16), analytics & statuses (S17), badges/leaderboard (S18),
continuous learning (S19), announcements (S20), versions/settings (S21), rate limits, consent,
private storage (S22). Runs after rbac_and_exam_tests.sql + exam_flow_test.py on the same DB."""
import json, sys, time, psycopg2
DSN = sys.argv[1] if len(sys.argv) > 1 else "host=/tmp port=5433 user=postgres dbname=vrn_test"
U = {"sa": "00000000-0000-0000-0000-0000000000a1", "ad": "00000000-0000-0000-0000-0000000000a2",
     "mg": "00000000-0000-0000-0000-0000000000a3", "s1": "00000000-0000-0000-0000-0000000000b1",
     "s2": "00000000-0000-0000-0000-0000000000b2"}
S2 = "20000000-0000-0000-0000-000000000002"
conn = psycopg2.connect(DSN); conn.autocommit = True; cur = conn.cursor()
ok = 0
def check(cond, msg):
    global ok
    if not cond: print("FAIL:", msg); sys.exit(1)
    ok += 1; print("  ok -", msg)
def act(who):
    cur.execute("reset role")
    if who == "anon":
        cur.execute("select set_config('request.jwt.claims', '', false)"); cur.execute("set role anon"); return
    cur.execute("select set_config('request.jwt.claims', %s, false)", ("" if who is None else json.dumps({"sub": U[who], "iat": 9999999999}),))
    if who: cur.execute("set role authenticated")
def q(sql, *a):
    cur.execute(sql, a)
    if not cur.description: return None
    r = cur.fetchone(); return r[0] if r else None
def err(sql, *a):
    try: q(sql, *a); return None
    except psycopg2.Error as e: return e.pgerror.split("\n")[0]

print("--- S16 security alerts")
act(None)
check(q("select risk from security_alerts where kind='privilege_escalation' and subject_id=%s", U["s1"]) == "HIGH",
      "blocked escalation attempts became a HIGH alert")
check(q("select occurrences from security_alerts where kind='privilege_escalation' and subject_id=%s", U["s1"]) > 1,
      "repeat attempts are grouped into one alert (occurrences counted)")
check(q("select count(*) from notifications where user_id=%s and kind='security'", U["ad"]) >= 1,
      "Admin in scope was notified of the high-risk alert")
check(q("select status from profiles where id=%s", U["s1"]) == "ACTIVE", "no automatic punishment: employee still ACTIVE")
act("s1"); check(q("select count(*) from security_alerts") == 0, "salesman cannot read security alerts")
act(None); aid = q("select id from security_alerts where kind='privilege_escalation' and subject_id=%s", U["s1"])
act("mg"); r = q("select public.alert_action(%s,'resolve','looks fine')", aid)
check(r.get("error") == "NOT_AUTHORIZED", "Manager without alert permission cannot resolve")
act("ad"); r = q("select public.alert_action(%s,'investigate','Called Ravi; he was exploring the app')", aid)
check(r["ok"], "Admin adds an investigation note")
r = q("select public.alert_action(%s,'resolve','No misuse')", aid); check(r["ok"], "Admin resolves the alert")
act(None); check(q("select jsonb_array_length(notes) from security_alerts where id=%s", aid) == 2, "notes history kept")
act("anon")
for _ in range(5): q("select public.report_failed_login('s2@vrn.test')")
act(None)
check(q("select risk from security_alerts where kind='repeated_failed_logins' and subject_id=%s", U["s2"]) == "HIGH",
      "5 failed logins in 15 minutes raise a HIGH alert (works before login, as anon)")
act("anon"); check(err("select count(*) from security_alerts") is not None or q("select count(*) from security_alerts") == 0,
                   "anonymous users cannot read alerts")

print("--- S17 analytics + two statuses")
act(None); q("update sessions set skill_category='objection_handling' where id=%s", S2)
check(q("select version from sessions where id=%s", S2) == 2 and q("select count(*) from content_versions where row_id=%s", S2) == 1,
      "editing a session stores the old version and bumps the version number")
act("s1")
for pos in (0, 5, 10):
    q("select public.video_heartbeat(%s, %s, 'playing')", S2, pos)
    if pos < 10: time.sleep(2.1)
ex = q("select public.start_exam(%s,'hi')", S2)
act(None)
cur.execute("select question_ids::text[], option_orders from exam_attempts where id=%s", (ex["attempt_id"],)); ids, orders = cur.fetchone()
ans = [orders[i].index(q("select correct_index from questions where id=%s", qid)) for i, qid in enumerate(ids)]
act("s1"); res = q("select public.submit_exam(%s,%s)", ex["attempt_id"], ans)
check(res["passed"], "salesman passes the last session")
act(None)
check(q("select score from skill_assessments where user_id=%s and source='exam' and category='objection_handling'", U["s1"]) == 100,
      "exam result recorded under its skill category, source = exam")
check(q("select training_certified_at is not null from profiles where id=%s", U["s1"]), "TRAINING CERTIFIED set automatically")
check(q("select market_ready_at is null from profiles where id=%s", U["s1"]), "passing exams alone does NOT make Market Ready")
check(q("select count(*) from followup_tasks where user_id=%s", U["s1"]) == 3, "30/60/90-day follow-ups scheduled from certification")
check(q("select count(*) from user_achievements where user_id=%s and badge='training_champion'", U["s1"]) == 1,
      "Training Champion badge awarded (average best score 9+)")
check(q("select count(*) from skill_assessments where user_id=%s and source='assignment'", U["s1"]) == 1,
      "approved market assignment recorded separately (source = assignment)")
act("s1"); r = q("select public.set_market_ready(%s, true, 'me')", U["s1"])
check(r.get("error") == "NOT_AUTHORIZED", "salesman cannot make himself Market Ready")
act("mg"); e = err("select public.set_market_ready(%s, true, '')", U["s1"])
check(e and "NOTE_REQUIRED" in e, "Manager must write a note")
r = q("select public.manager_evaluate(%s,'presentation',80,'Clear demo at Ghod Dod Road store')", U["s1"]); check(r["ok"], "Manager evaluation saved")
r = q("select public.set_market_ready(%s, true, 'Handled 3 objections well in the market')", U["s1"])
check(r["ok"], "Manager grants MARKET READY with practical evidence")
act("s1"); s = q("select public.skill_summary(%s)", U["s1"])
cats = {c["category"]: c["sources"] for c in s["categories"]}
check("exam" in cats["objection_handling"] and "manager" in cats["presentation"] and "assignment" in cats["market_execution"],
      "skill summary keeps exam / manager / assignment records separate per category")
check(s["market_ready_at"] is not None and s["focus"] is not None, "summary shows status and a focus recommendation")
act("s2"); check(err("select public.skill_summary(%s)", U["s1"]) is not None, "another salesman cannot read Ravi's analytics")

print("--- S18 badges + leaderboard")
act("mg"); r = q("select public.award_achievement(%s,'best_presentation','Best store demo this month')", U["s1"]); check(r["ok"], "Manager awards a monthly badge")
r = q("select public.award_achievement(%s,'best_presentation','again')", U["s1"]); check(r.get("error") == "ALREADY_AWARDED", "same monthly badge cannot be given twice")
act("s1"); cur.execute("select user_id::text, improvement, assessments, badges from public.monthly_leaderboard()"); rows = cur.fetchall()
check(len(rows) >= 1 and all(r[0] in (U["s1"],) for r in rows), "salesman sees only his own team on the leaderboard")
check(rows[0][3] >= 2, "leaderboard shows badges next to improvement and assessment counts")

print("--- S19 continuous learning")
act(None); t90 = q("select t.id from followup_tasks t join followup_rules r on r.id=t.rule_id where r.kind='manager_review_90' and t.user_id=%s", U["s1"])
act("s1"); r = q("select public.complete_followup(%s,'done')", t90); check(r.get("error") == "NOT_AUTHORIZED", "employee cannot sign off his own 90-day Manager review")
act("mg"); r = q("select public.complete_followup(%s,'Good progress')", t90); check(r["ok"], "Manager completes the 90-day review")

print("--- S20 announcements + reminders")
act("mg"); r = q("select public.create_announcement('Diwali stock','New stock arrives Monday','{\"all\":true}')")
check(r.get("error") == "NOT_AUTHORIZED", "Manager without notifications.create cannot announce")
act("ad"); r = q("select public.create_announcement('Diwali stock','New stock arrives Monday','{\"states\":[\"Gujarat\"]}','important')")
check(r["ok"] and r["recipients"] == 3, f"Admin announcement reaches only people in scope ({r.get('recipients')} recipients)")
act("s1"); unread = q("select count(*) from notifications where read_at is null")
check(unread > 0 and q("select count(*) from notifications where kind='announcement'") == 1, "salesman received the announcement")
check(q("select public.mark_notifications_read()") == unread, "mark all as read")
check(q("select count(*) from notifications where read_at is null") == 0, "read/unread status works")
act(None); r = q("select public.run_daily_jobs()"); check("deadline_reminders" in r, "daily reminder job runs (schedule with pg_cron)")
act("s1"); check(err("select public.run_daily_jobs()") is not None, "employees cannot trigger the daily job")

print("--- S21/S22 settings, rate limits, consent, private storage")
act("ad"); r = q("select public.set_setting('roleplay_ai_enabled','true')"); check(r.get("error") == "NOT_AUTHORIZED", "Admin without system_settings.edit cannot switch on paid AI")
act(None); check(q("select value from system_settings where key='roleplay_ai_enabled'") is False, "paid AI stays disabled")
act("s1"); last = None
for _ in range(125): last = q("select public.video_heartbeat(%s, 1, 'paused')", S2)
check(last.get("error") == "RATE_LIMITED", "heartbeat flood is rate-limited")
act(None); check(q("select count(*) from audit_log where event_type='rate_limited'") >= 1, "rate limiting is logged (not rolled back)")
act("s1"); e = err("insert into storage.objects(bucket_id,name) values ('submissions', %s)", U["s2"] + "/x.jpg")
check(e is not None, "cannot upload into another employee's folder")
q("insert into storage.objects(bucket_id,name) values ('submissions', %s)", U["s1"] + "/shop.jpg")
r = q("select public.register_upload(%s,'photo',120000,'assignment')", U["s1"] + "/shop.jpg"); check(r["ok"], "photo upload registered")
e = err("select public.register_upload(%s,'audio',90000,'roleplay')", U["s1"] + "/talk.webm")
check(e and "RECORDING_CONSENT_REQUIRED" in e, "audio recording needs privacy consent first")
q("select public.accept_privacy('recording')")
r = q("select public.register_upload(%s,'audio',90000,'roleplay')", U["s1"] + "/talk.webm"); check(r["ok"], "after consent, recording upload allowed")
act(None); check(q("select expires_at is not null from media_files where path=%s", U["s1"] + "/talk.webm"), "recordings get a retention expiry date")
act("mg"); check(q("select count(*) from storage.objects where name=%s", U["s1"] + "/shop.jpg") == 1, "Manager can open his team member's assignment photo")
act("s2"); check(q("select count(*) from storage.objects where name like %s", U["s1"] + "/%") == 0, "another salesman cannot open it")
act("s1"); check(err("update profiles set market_ready_at = now() where id = %s", U["s1"]) is not None, "status fields cannot be written by the client")
act("mg"); cur.execute("select full_name, passed, total, market_ready_at is not null from public.team_overview()"); rows = cur.fetchall()
check(len(rows) == 1 and rows[0][0] == "Ravi K Sales" and rows[0][3], "Manager portal shows only his team with progress and Market Ready status")
act("s1"); check(err("select * from public.team_overview()") is not None, "salesman cannot open the team overview")
check(q("select public.my_privacy_status()")["recording"] is True, "privacy status reports accepted consent")
print(f"ALL {ok} PHASE-2 CHECKS PASSED (incl. manager portal)")
