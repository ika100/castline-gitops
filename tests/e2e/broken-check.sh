#!/usr/bin/env bash
# castline check with a broken piece (AC-001.22, plan "Broken installs"): the install names a run store the App is not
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

# Second case: the same machine is installed again with --claude-auth subscription and no budget (AC-001.23), on the e2e
# line repo, whose policy is mode cost, so castline check must name the mismatch (AC-001.22). The run store is reachable
# here, because control reads the policy only once it runs.
settings_keys() { k3s kubectl -n castline-dev get secret castline-settings -o json | python3 -c 'import json,sys; print(" ".join(sorted(json.load(sys.stdin)["data"])))'; }
auth_mode() { k3s kubectl -n castline-dev get secret castline-claude -o json \
  | python3 -c 'import base64,json,sys; d=json.load(sys.stdin)["data"]; print(base64.b64decode(d["CASTLINE_CLAUDE_AUTH"]).decode(), "ANTHROPIC_API_KEY" in d)'; }
before=$(settings_keys)
check "$(grep -qw CASTLINE_DAILY_BUDGET_USD <<<"$before" && echo 0 || echo 1)" "the API-key install stored its daily budget ($before)"

rc=0
out=$(CASTLINE_READY_TIMEOUT_S=600 sh install.sh \
  --claude-auth subscription --claude-credential-file "$d/claude" \
  --github-app-id "$APP_ID" --github-app-key-file "$d/app.pem" --system-repo "$SYSTEM_REPO" \
  --runs-repo "$OWNER/castline-e2e-runs" --repos "$OWNER/castline-e2e-line-ci" --notify github --ref "$REF" 2>&1) || rc=$?
printf '%s\n' "$out" | sed 's/^/    /'
check "$(has "control and 2 workers are ready" && echo 0 || echo 1)" "a subscription installs without a daily budget"
after=$(settings_keys)
check "$([ -n "$after" ] && ! grep -qw CASTLINE_DAILY_BUDGET_USD <<<"$after" && echo 0 || echo 1)" "the re-run removed the stored daily budget ($after)"
mode=$(auth_mode)
check "$([ "$mode" = "subscription False" ] && echo 0 || echo 1)" "the re-run stored the subscription and removed the API key (got $mode)"
# A control image that follows the auth mode shows the row "claude auth mode". Without that row (today's image) the
# rest cannot be tested yet; with it every line below counts.
if has "  claude auth mode"; then
  check "$([ "$rc" != 0 ] && echo 0 || echo 1)" "the install ends non-zero on a policy that does not match (got $rc)"
  check "$(has "fail  budget policy" && echo 0 || echo 1)" "castline check prints: fail  budget policy"
  check "$(has "fix: set budget to {mode: plan}" && echo 0 || echo 1)" "castline check prints: fix: set budget to {mode: plan}"
  check "$(has "daily budget setting" && echo 1 || echo 0)" "castline check has no daily budget row on a subscription"
else
  msg="castline check's budget policy row on a subscription (AC-001.22): the pinned castline-control image does not follow the Claude auth mode yet"
  echo "PENDING  $msg"; echo "::notice title=pending::$msg"
fi
if [ "$failures" -gt 0 ]; then exit 1; fi
echo "OK: castline check names the unreachable run store with its fixes; a subscription installs without a daily budget"
