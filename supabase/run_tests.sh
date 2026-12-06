#!/usr/bin/env bash
# Applies migrations to a throwaway local database and runs all tests.
set -e
cd "$(dirname "$0")"
P="psql -h ${PGHOST:-/tmp} -p ${PGPORT:-5433} -U postgres -v ON_ERROR_STOP=1 -q"
$P -c "drop database if exists vrn_test" -c "create database vrn_test" 2>&1 | grep -v NOTICE || true
for f in local/00_supabase_stub.sql $(ls migrations/*.sql | grep -v 0006_daily_jobs_cron); do $P -d vrn_test -f "$f" 2>&1 | grep -v NOTICE || true; done
$P -d vrn_test -f tests/rbac_and_exam_tests.sql 2>&1 | grep -v -E "^$|NOTICE"
python3 tests/exam_flow_test.py "host=${PGHOST:-/tmp} port=${PGPORT:-5433} user=postgres dbname=vrn_test"
python3 tests/phase2_test.py "host=${PGHOST:-/tmp} port=${PGPORT:-5433} user=postgres dbname=vrn_test"
