#!/usr/bin/env bash
# All CI logic for VRN Sales Mastery. Called by the single workflow .github/workflows/vrn-ci.yml
# (the workflow file itself stays tiny so it never needs editing).
# Steps: import bundle (once) -> database tests -> apply migrations -> Android APK + Release; daily: backup.
set -uo pipefail
cd "$GITHUB_WORKSPACE"
git config --global user.name vrn-bot; git config --global user.email vrn-bot@users.noreply.github.com
sec() { printenv "$1" || true; }   # secrets are passed one by one as env vars by vrn-ci.yml
L=/tmp/ci; mkdir -p $L; FAIL=0
report() { [ -n "${GH_TOKEN:-}" ] || return 0; GITHUB_TOKEN="$GH_TOKEN" bash ci/report.sh "$1" "$2" "$3" || true; }
# annotations are visible on the public run page without signing in
annotate() { python3 -c 'import sys;t=open(sys.argv[3]).read()[-2500:];t=t.replace("%","%25").replace("\r","%0D").replace("\n","%0A");print("::%s title=%s::%s"%(sys.argv[1],sys.argv[2],t))' "$1" "$2" "$3"; }
run() { # run <name> <function>
  echo "::group::$1"; ( "$2" ) > "$L/$1.txt" 2>&1; local st=$?; cat "$L/$1.txt"; echo "::endgroup::"
  if [ $st = 0 ]; then annotate notice "$1 ok" "$L/$1.txt"; report "$1" success "$L/$1.txt"
  else annotate error "$1 failed" "$L/$1.txt"; report "$1" failure "$L/$1.txt"; FAIL=1; fi
  return $st
}
echo "::notice title=run.sh started::event=${EVENT:-?} sha=${GITHUB_SHA:-?}"
# use the tools preinstalled on GitHub's ubuntu runner (no setup-* actions needed)
if [ -n "${JAVA_HOME_21_X64:-}" ]; then export JAVA_HOME="$JAVA_HOME_21_X64"; export PATH="$JAVA_HOME/bin:$PATH"; fi
export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}}"; export ANDROID_SDK_ROOT="$ANDROID_HOME"
echo "::notice title=tools::node $(node -v 2>&1) | $(java -version 2>&1 | head -1) | android sdk $( [ -d "$ANDROID_HOME" ] && echo found || echo MISSING )"

gen_sql() {
  { echo "-- VRN Sales Mastery: all migrations in order. Paste into Supabase SQL Editor once and press Run."
    for f in supabase/migrations/*.sql; do echo; echo "-- ===== $f ====="; cat "$f"; done; } > supabase/ALL_MIGRATIONS.sql
}

do_import() {
  set -e
  cat bootstrap/source.b64.* | base64 -d > /tmp/source.txz
  echo "$(cat bootstrap/source.sha256)  /tmp/source.txz" | sha256sum -c -
  tar -xJf /tmp/source.txz -C .
  git rm -rq bootstrap
  gen_sql
  git add -A
  git commit -qm "Import VRN Sales Mastery source (unpacked from bundle)"
  git push -q
  echo "imported: $(git ls-files | wc -l) files"
}

do_tests() {
  set -e
  pip install -q psycopg2-binary
  PGHOST=localhost PGPORT=5432 ./supabase/run_tests.sh
}

do_migrate() {
  set -e
  local DB; DB=$(sec SUPABASE_DB_URL)
  if [ -z "$DB" ]; then echo "SKIPPED: no SUPABASE_DB_URL secret (live DB is managed through the Supabase connector)"; return 0; fi
  psql "$DB" -v ON_ERROR_STOP=1 -qc "create table if not exists public.schema_migrations(name text primary key, applied_at timestamptz default now()); alter table public.schema_migrations enable row level security;"
  for f in supabase/migrations/*.sql; do
    n=$(basename "$f")
    if [ "$(psql "$DB" -tAc "select 1 from public.schema_migrations where name='$n'")" = "1" ]; then echo "skip $n"; continue; fi
    echo "apply $n"; psql "$DB" -v ON_ERROR_STOP=1 -1 -q -f "$f"; psql "$DB" -qc "insert into public.schema_migrations(name) values ('$n')"
  done
}

do_apk() {
  set -e
  export VITE_SUPABASE_URL=https://ornwxdveaevijpiuuaff.supabase.co
  # an empty env var would override web/.env.production in Vite, so drop it when the secret is not set
  if [ -z "${VITE_SUPABASE_ANON_KEY:-}" ]; then unset VITE_SUPABASE_ANON_KEY; fi
  cd web
  npm install --no-audit --no-fund 2>&1 | tail -3
  npx tsc -b
  npx vite build 2>&1 | tail -3
  npx cap add android 2>&1 | tail -3
  node scripts/prepare-android.mjs
  npx cap sync android 2>&1 | tail -3
  cd android
  ./gradlew assembleDebug --no-daemon -q 2>&1 | tail -20
  local KS; KS=$(sec ANDROID_KEYSTORE_BASE64)
  if [ -n "$KS" ]; then
    echo "$KS" | base64 -d > "$RUNNER_TEMP/release.jks"
    VRN_KEYSTORE_PATH="$RUNNER_TEMP/release.jks" VRN_KEYSTORE_PASSWORD=$(sec ANDROID_KEYSTORE_PASSWORD) \
    VRN_KEY_ALIAS=$(sec ANDROID_KEY_ALIAS) VRN_KEY_PASSWORD=$(sec ANDROID_KEY_PASSWORD) ./gradlew assembleRelease --no-daemon -q
    rm -f "$RUNNER_TEMP/release.jks"
  else echo "No signing secrets: signed release APK skipped (debug APK only)"; fi
  local V="v0.2.${GITHUB_RUN_NUMBER}"; mkdir -p /tmp/out
  cp app/build/outputs/apk/debug/app-debug.apk "/tmp/out/vrn-sales-mastery-${V}-debug.apk"
  [ -f app/build/outputs/apk/release/app-release.apk ] && cp app/build/outputs/apk/release/app-release.apk "/tmp/out/vrn-sales-mastery-${V}.apk"
  ls -la /tmp/out
  gh release create "$V" /tmp/out/*.apk --repo "$GITHUB_REPOSITORY" --title "VRN Sales Mastery $V" --prerelease \
    --notes "Built from ${GITHUB_SHA::7}. Debug APK for internal testing. Install: open this page on the phone, tap the .apk, allow installing from this source. Not yet tested on real devices."
  echo "release: ${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/releases/tag/${V}"
}

do_backup() {
  set -e
  local DB PASS; DB=$(sec SUPABASE_DB_URL); PASS=$(sec BACKUP_PASSPHRASE)
  if [ -z "$DB" ] || [ -z "$PASS" ]; then echo "SKIPPED: needs SUPABASE_DB_URL and BACKUP_PASSPHRASE secrets"; return 0; fi
  psql "postgresql://postgres:postgres@localhost:5432/postgres" -f supabase/local/00_supabase_stub.sql -q
  bash ./ops/verify_restore.sh "$DB" "postgresql://postgres:postgres@localhost:5432/postgres" vrn.dump
  mkdir -p "$GITHUB_WORKSPACE/backup-out"
  gpg --batch --yes --pinentry-mode loopback --passphrase "$PASS" --symmetric --cipher-algo AES256 -o "$GITHUB_WORKSPACE/backup-out/vrn-$(date +%F).dump.gpg" vrn.dump
  rm vrn.dump; echo "encrypted backup ready (uploaded as workflow artifact)"
}

do_site() {
  # publishes the web app (Admin / Manager / Salesman portals) + the latest APK to the gh-pages branch (GitHub Pages)
  set -e
  rm -rf /tmp/site && cp -r web/dist /tmp/site
  cp /tmp/out/*-debug.apk /tmp/site/vrn-sales-mastery.apk
  touch /tmp/site/.nojekyll
  cd /tmp/site && git init -q && git checkout -q -b gh-pages && git add -A && git commit -qm "Site build ${GITHUB_SHA::7}"
  git push -qf "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" gh-pages
  local O="${GITHUB_REPOSITORY_OWNER,,}" R="${GITHUB_REPOSITORY#*/}"
  echo "web app: https://${O}.github.io/${R}/"
  echo "apk:     https://${O}.github.io/${R}/vrn-sales-mastery.apk"
}

# ---------- decide what to run ----------
ALL=0
if [ -d bootstrap ] && ls bootstrap/source.b64.* >/dev/null 2>&1; then
  run import do_import; [ $? = 0 ] || exit 1
  ALL=1
fi
if [ "${EVENT:-push}" = "schedule" ]; then run backup do_backup; exit $FAIL; fi
[ "${EVENT:-push}" = "workflow_dispatch" ] && ALL=1
CHANGED=$(git diff --name-only HEAD~1 HEAD 2>/dev/null || echo "")
echo "changed: $CHANGED"
has() { [ $ALL = 1 ] || echo "$CHANGED" | grep -qE "$1"; }

if has '^supabase/|^ci/|^\.github/'; then run database-tests do_tests; fi
if has '^supabase/migrations/' && [ $FAIL = 0 ]; then run db-migrate do_migrate; fi
if has '^web/|^ci/|^\.github/'; then run android-apk do_apk && run website do_site; fi
exit $FAIL
