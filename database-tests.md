# database-tests: success

- when: 2026-12-06T07:46:40Z
- commit: 470797e8fa68ecae43f97cab4cb12a0597310a67
- run: https://github.com/Upsilonofficial/vrn-sales-mastery/actions/runs/47624452526

```
--- 1. Registration flow & account states
--- 2. Pending users are locked out of internal features
--- 3. Super Admin approves, sets roles, assigns manager & scopes
--- 4. Self-escalation via direct UPDATE is neutralised and logged
--- 5. Salesman cannot grant permissions; denial persists in audit log
--- 6. Delegation: Admin can only pass on what Super Admin let them delegate
--- 7. Hierarchical data access
--- 8. Last Super Admin protection & immutable audit
--- 9. Content setup
--- 10. Deadline starts at first login after assignment (server-side)
--- 11. No skipping, no exam before 100% video
seek-to-end completed? false
--- SQL section done (exam flow continues in exam_flow_test.py)
--- 12. Video + exam flow
  ok - honest real-time viewing completes the video (100% buckets)
  ok - exactly 10 MCQs per attempt
  ok - no correct answers / explanations exposed before submission
  ok - refresh resumes the same attempt (no re-roll, no burned attempt)
  ok - 7/10 fails (needs 8/10 = 80%)
  ok - must rewatch, 2 attempts left
  ok - cannot retry without rewatching the full video
  ok - cannot resubmit an attempt
  ok - fresh randomised question set / order on each attempt
  ok - locked after 3 failed attempts
  ok - 4th attempt blocked until Admin approval
  ok - Manager without extra_attempts.approve cannot approve
  ok - Super Admin approves the 4th attempt
  ok - 4th attempt starts (video already rewatched this cycle)
  ok - 10/10 passes
  ok - Day 1/3/7/12 revision tasks scheduled
  ok - session 2 still locked: mandatory assignment awaits Manager approval
  ok - Manager approves the market assignment
  ok - session 2 unlocks after approval
  ok - complete attempt history kept
  ok - practice uses only practice pools (official questions never exposed)
  ok - practice does not consume attempts
  ok - admin metrics reflect state
  ok - activity events recorded (59 audit rows total)

ALL 24 EXAM-FLOW CHECKS PASSED
--- S16 security alerts
  ok - blocked escalation attempts became a HIGH alert
  ok - repeat attempts are grouped into one alert (occurrences counted)
  ok - Admin in scope was notified of the high-risk alert
  ok - no automatic punishment: employee still ACTIVE
  ok - salesman cannot read security alerts
  ok - Manager without alert permission cannot resolve
  ok - Admin adds an investigation note
  ok - Admin resolves the alert
  ok - notes history kept
  ok - 5 failed logins in 15 minutes raise a HIGH alert (works before login, as anon)
  ok - anonymous users cannot read alerts
--- S17 analytics + two statuses
  ok - editing a session stores the old version and bumps the version number
  ok - salesman passes the last session
  ok - exam result recorded under its skill category, source = exam
  ok - TRAINING CERTIFIED set automatically
  ok - passing exams alone does NOT make Market Ready
  ok - 30/60/90-day follow-ups scheduled from certification
  ok - Training Champion badge awarded (average best score 9+)
  ok - approved market assignment recorded separately (source = assignment)
  ok - salesman cannot make himself Market Ready
  ok - Manager must write a note
  ok - Manager evaluation saved
  ok - Manager grants MARKET READY with practical evidence
  ok - skill summary keeps exam / manager / assignment records separate per category
  ok - summary shows status and a focus recommendation
  ok - another salesman cannot read Ravi's analytics
--- S18 badges + leaderboard
  ok - Manager awards a monthly badge
  ok - same monthly badge cannot be given twice
  ok - salesman sees only his own team on the leaderboard
  ok - leaderboard shows badges next to improvement and assessment counts
--- S19 continuous learning
  ok - employee cannot sign off his own 90-day Manager review
  ok - Manager completes the 90-day review
--- S20 announcements + reminders
  ok - Manager without notifications.create cannot announce
  ok - Admin announcement reaches only people in scope (3 recipients)
  ok - salesman received the announcement
  ok - mark all as read
  ok - read/unread status works
  ok - daily reminder job runs (schedule with pg_cron)
  ok - employees cannot trigger the daily job
--- S21/S22 settings, rate limits, consent, private storage
  ok - Admin without system_settings.edit cannot switch on paid AI
  ok - paid AI stays disabled
  ok - heartbeat flood is rate-limited
  ok - rate limiting is logged (not rolled back)
  ok - cannot upload into another employee's folder
  ok - photo upload registered
  ok - audio recording needs privacy consent first
  ok - after consent, recording upload allowed
  ok - recordings get a retention expiry date
  ok - Manager can open his team member's assignment photo
  ok - another salesman cannot open it
  ok - status fields cannot be written by the client
  ok - Manager portal shows only his team with progress and Market Ready status
  ok - salesman cannot open the team overview
  ok - privacy status reports accepted consent
ALL 54 PHASE-2 CHECKS PASSED (incl. manager portal)
```
