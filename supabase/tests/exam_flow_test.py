"""Exam-engine flow test (runs after rbac_and_exam_tests.sql on the same DB).
Exercises the fixed rules: 100% video, 10 MCQs, 8/10 pass, 3 attempts, rewatch after failure,
lockout + Admin-approved 4th attempt, randomisation, no answer leakage, mandatory assignment gate."""
import json, sys, time, psycopg2
DSN = sys.argv[1] if len(sys.argv) > 1 else "host=/tmp port=5433 user=postgres dbname=vrn"
U = {"sa": "00000000-0000-0000-0000-0000000000a1", "mg": "00000000-0000-0000-0000-0000000000a3",
     "s1": "00000000-0000-0000-0000-0000000000b1"}
S1, S2 = "20000000-0000-0000-0000-000000000001", "20000000-0000-0000-0000-000000000002"
ASG = "30000000-0000-0000-0000-000000000001"
conn = psycopg2.connect(DSN); conn.autocommit = True; cur = conn.cursor()
ok = 0
def check(cond, msg):
    global ok
    if not cond: print("FAIL:", msg); sys.exit(1)
    ok += 1; print("  ok -", msg)
def act(who):
    cur.execute("reset role")
    claims = "" if who is None else json.dumps({"sub": U[who], "iat": 9999999999})
    cur.execute("select set_config('request.jwt.claims', %s, false)", (claims,))
    if who: cur.execute("set role authenticated")
def q(sql, *a):
    cur.execute(sql, a)
    if not cur.description: return None
    row = cur.fetchone(); return row[0] if row else None
def try_q(sql, *a):
    try: return q(sql, *a), None
    except psycopg2.Error as e: return None, e.pgerror.split("\n")[0]
def watch():
    act("s1")
    for pos in (0, 5, 10):
        r = q("select public.video_heartbeat(%s, %s, 'playing')", S1, pos)
        if pos < 10: time.sleep(2.1)
    return r
def correct_answers(attempt_id):
    act(None)
    ids, orders = None, None
    cur.execute("select question_ids::text[], option_orders from exam_attempts where id=%s", (attempt_id,))
    ids, orders = cur.fetchone()
    ans = []
    for i, qid in enumerate(ids):
        ci = q("select correct_index from questions where id=%s", qid)
        ans.append(orders[i].index(ci))
    return ans
def wrong_answers(attempt_id):
    return [(a + 1) % 4 for a in correct_answers(attempt_id)]

print("--- 12. Video + exam flow")
r = watch(); check(r["completed"] is True, "honest real-time viewing completes the video (100% buckets)")

act("s1"); ex = q("select public.start_exam(%s,'hi')", S1)
check(len(ex["questions"]) == 10, "exactly 10 MCQs per attempt")
blob = json.dumps(ex)
check("correct" not in blob and "explanation" not in blob, "no correct answers / explanations exposed before submission")
again = q("select public.start_exam(%s,'hi')", S1)
check(again["attempt_id"] == ex["attempt_id"], "refresh resumes the same attempt (no re-roll, no burned attempt)")
first_set = [x["id"] for x in ex["questions"]]

wa = wrong_answers(ex["attempt_id"]); wa[:7] = correct_answers(ex["attempt_id"])[:7]   # 7/10
act("s1"); res = q("select public.submit_exam(%s, %s)", ex["attempt_id"], wa)
check(res["correct"] == 7 and res["passed"] is False, "7/10 fails (needs 8/10 = 80%)")
check(res["must_rewatch"] and res["attempts_left"] == 2, "must rewatch, 2 attempts left")
_, err = try_q("select public.start_exam(%s,'hi')", S1)
check(err and "VIDEO_NOT_COMPLETED" in err, "cannot retry without rewatching the full video")
act("s1"); _, err = try_q("select public.submit_exam(%s, %s)", ex["attempt_id"], wa)
check(err and "ALREADY_SUBMITTED" in err, "cannot resubmit an attempt")

for n in (2, 3):
    watch(); act("s1"); ex = q("select public.start_exam(%s,'hi')", S1)
    if n == 2:
        second_set = [x["id"] for x in ex["questions"]]
        check(second_set != first_set, "fresh randomised question set / order on each attempt")
    wa = wrong_answers(ex["attempt_id"]); act("s1"); res = q("select public.submit_exam(%s, %s)", ex["attempt_id"], wa)
check(res["locked_out"] is True and res["attempts_left"] == 0, "locked after 3 failed attempts")
watch(); act("s1"); _, err = try_q("select public.start_exam(%s,'hi')", S1)
check(err and "NEEDS_ADMIN_APPROVAL" in err, "4th attempt blocked until Admin approval")

act("s1"); q("select public.request_extra_attempt(%s, 'please')", S1)
act("mg"); rid = None
act(None); rid = q("select id from extra_attempt_requests where status='pending'")
act("mg"); r = q("select public.decide_extra_attempt(%s, true)", rid)
check(r.get("error") == "NOT_AUTHORIZED", "Manager without extra_attempts.approve cannot approve")
act("sa"); r = q("select public.decide_extra_attempt(%s, true)", rid)
check(r["ok"], "Super Admin approves the 4th attempt")

act("s1"); ex = q("select public.start_exam(%s,'hi')", S1)
check(ex["attempt_no"] == 4, "4th attempt starts (video already rewatched this cycle)")
ca = correct_answers(ex["attempt_id"]); act("s1"); res = q("select public.submit_exam(%s, %s)", ex["attempt_id"], ca)
check(res["passed"] and res["correct"] == 10, "10/10 passes")
act(None)
check(q("select count(*) from revision_tasks where session_id=%s", S1) == 4, "Day 1/3/7/12 revision tasks scheduled")
check(q("select unlocked_at is null from session_progress where session_id=%s", S2) in (None, True),
      "session 2 still locked: mandatory assignment awaits Manager approval")

act("s1"); sid = q("select public.submit_assignment(%s, 'Visited 5 retailers in Surat', '[]')", ASG)
act("mg"); r = q("select public.review_assignment(%s, 'approved', 'Good work')", sid)
check(r["ok"], "Manager approves the market assignment")
act(None)
check(q("select unlocked_at is not null from session_progress where session_id=%s", S2), "session 2 unlocks after approval")
check(q("select count(*) from exam_attempts") == 4, "complete attempt history kept")

act("s1"); prac = q("select public.practice_questions(%s,'hi',5)", S1)
check(prac == [], "practice uses only practice pools (official questions never exposed)")
act(None)
check(q("select attempts_used from session_progress where session_id=%s", S1) == 4, "practice does not consume attempts")

act("sa"); m = q("select public.admin_metrics()")
check(m["completed"] == 0 and m["in_progress"] == 1 and m["high_risk_alerts_open"] >= 1, "admin metrics reflect state")
act(None); n = q("select count(*) from audit_log")
check(q("select count(*) from audit_log where event_type in ('video_started','video_completed','exam_started','exam_failed','exam_passed','session_unlocked','assignment_submitted','assignment_reviewed')") >= 8,
      "activity events recorded (%d audit rows total)" % n)
print(f"\nALL {ok} EXAM-FLOW CHECKS PASSED")
