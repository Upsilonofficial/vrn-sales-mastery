#!/usr/bin/env bash
# Backup → restore → verify. Usage: verify_restore.sh <source-db-url> <scratch-db-url>
# The scratch database is DROPPED and recreated. Never point it at production.
set -euo pipefail
SRC="$1"; DST="$2"; OUT="${3:-backup_$(date +%Y%m%d_%H%M%S).dump}"
pg_dump --format=custom --no-owner --no-privileges --schema=public --schema=auth --file="$OUT" "$SRC"
echo "backup: $OUT ($(du -h "$OUT" | cut -f1)), sha256 $(sha256sum "$OUT" | cut -c1-16)"
pg_restore --list "$OUT" > /dev/null && echo "archive readable: yes"
psql -q "$DST" -c "drop schema if exists public cascade; drop schema if exists auth cascade; create schema public;" >/dev/null
pg_restore --no-owner --no-privileges --dbname="$DST" "$OUT" 2>&1 | grep -v -E "already exists|^$" || true
fail=0
for t in profiles audit_log exam_attempts session_progress skill_assessments security_alerts permissions role_permissions questions; do
  a=$(psql -tAq "$SRC" -c "select count(*) from public.$t"); b=$(psql -tAq "$DST" -c "select count(*) from public.$t")
  printf "%-22s source=%-6s restored=%-6s %s\n" "$t" "$a" "$b" "$([ "$a" = "$b" ] && echo OK || { fail=1; echo MISMATCH; })"
done
# functions and triggers came back, and the audit log is still immutable
psql -tAq "$DST" -c "select count(*) from pg_proc where pronamespace='public'::regnamespace" | xargs echo "functions restored:"
if psql -q "$DST" -c "update public.audit_log set status='x'" 2>/dev/null; then echo "audit immutability: BROKEN"; fail=1; else echo "audit immutability: intact"; fi
[ $fail = 0 ] && echo "RESTORE TEST PASSED" || { echo "RESTORE TEST FAILED"; exit 1; }
