#!/usr/bin/env bash
# castline check with a broken piece (AC-001.2, plan "Broken installs"): the install names a run store the App is not
# installed on, so control cannot reach it. The install must end non-zero and print every failing check with its fix.
# Run as root with GH_TOKEN (an admin's token of the system repo), APP_ID and the App key and fake Claude credential in
# $RUNNER_TEMP/castline, as the install job writes them.
#   sudo --preserve-env=GH_TOKEN,APP_ID,RUNNER_TEMP bash tests/e2e/broken-check.sh <owner> <system repo> <ref>
set -uo pipefail
OWNER=$1 SYSTEM_REPO=$2 REF=$3
d="$RUNNER_TEMP/castline"
UNREACHABLE="$OWNER/castline-runs"   # a private repo of the owner that the e2e App is not installed on
[ -n "${GH_TOKEN:-}" ] || { echo "FAIL  needs GH_TOKEN (the secret CASTLINE_E2E_OWNER_TOKEN)"; exit 1; }

rc=0
out=$(CASTLINE_READY_TIMEOUT_S=300 sh install.sh \
  --daily-budget-usd 5 --claude-auth api-key --claude-credential-file "$d/claude" \
  --github-app-id "$APP_ID" --github-app-key-file "$d/app.pem" --system-repo "$SYSTEM_REPO" \
  --runs-repo "$UNREACHABLE" --repos "$OWNER/castline-e2e-line-ci" --notify github --ref "$REF" 2>&1) || rc=$?
printf '%s\n' "$out" | sed 's/^/    /'

failures=0
check() { if [ "$1" = 0 ]; then echo "ok    $2"; else echo "FAIL  $2"; failures=$((failures + 1)); fi; }
has() { grep -qF -- "$1" <<<"$out"; }
check "$([ "$rc" != 0 ] && echo 0 || echo 1)" "the install ends non-zero (got $rc)"
for line in \
  "fail  app installed on $UNREACHABLE" \
  "fix: install the GitHub App on $UNREACHABLE" \
  "fail  run store writable" \
  "fix: grant the App Contents: write on $UNREACHABLE"; do
  check "$(has "$line" && echo 0 || echo 1)" "castline check prints: $line"
done
check "$(has "all checks passed" && echo 1 || echo 0)" "castline check does not claim that all checks passed"
if [ "$failures" -gt 0 ]; then exit 1; fi
echo "OK: castline check names the unreachable run store with its fixes"
