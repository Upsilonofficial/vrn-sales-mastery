#!/usr/bin/env bash
# Usage: report.sh <name> <status> <file-with-details>. Writes <name>.md on the ci-status branch.
set -e
NAME="$1"; STATUS="$2"; DETAILS="$3"; ST=$(mktemp -d)
git config --global user.name "vrn-bot"; git config --global user.email "vrn-bot@users.noreply.github.com"
URL="https://x-access-token:${GITHUB_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
if ! git clone -q --depth 1 --branch ci-status "$URL" $ST 2>/dev/null; then
  mkdir -p $ST && git -C $ST init -q && git -C $ST checkout -q -b ci-status && git -C $ST remote add origin "$URL"
fi
{ echo "# $NAME: $STATUS"; echo; echo "- when: $(date -u +%FT%TZ)"; echo "- commit: ${GITHUB_SHA}"
  echo "- run: ${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"; echo; echo '```'; tail -c 6000 "$DETAILS" 2>/dev/null || true; echo '```'; } > "$ST/$NAME.md"
cd $ST && git add -A && git commit -qm "$NAME: $STATUS"
for i in 1 2 3; do git push -q origin ci-status && exit 0; git pull -q --rebase origin ci-status || true; sleep 3; done
echo "status report could not be pushed (non-fatal)"
