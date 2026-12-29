#!/usr/bin/env bash
# A whole unit with castline-worker's test-only fake model (AC-001.11's egress record of a whole unit, AC-001.4, AC-001.17):
# an issue labelled triaged by a person becomes a claim, a worker builds it with the fake `claude` (one file, a PR through
# `cplat pr open`, a fixed USD 0.006 in the session transcript), control lands the PR on green CI, the day's ledger shows the
# cost, and every connection of the whole unit is on the README privacy list. Run as root on the install VM, after the
# other steps. Usage: fake-unit.sh <owner>/<line repo>
#
# Needs, else it reports PENDING and exits 0:
#   CASTLINE_E2E_UNIT=true          the owner's word that no other Castline serves the line repo during e2e runs (a second
#                                   Castline with the same App, such as castline-local, could claim the issue instead)
#   CASTLINE_E2E_OWNER_TOKEN        a person's token with Issues: write on the line repo (admission refuses a bot's label)
#
# The switch is set on this cluster's worker Deployment only (never in system.yaml or an overlay), with Argo CD's
# application controller stopped so it does not put the rendered Deployment back, and taken off again at the end.
set -euo pipefail   # so never `| grep -q`: it stops reading at the first match and the log command then fails the pipe
LINE=${1:?usage: fake-unit.sh <owner>/<line repo>}
cd "$(dirname "$0")/../.."
NS=castline-dev
WAIT_MINUTES=${CASTLINE_E2E_UNIT_MINUTES:-30}
kc() { k3s kubectl "$@"; }
pending() { echo "::notice title=pending::$1"; echo "PENDING  $1"; exit 0; }
fail() { echo "FAIL  $1"; exit 1; }
ok() { echo "ok    $1"; }
# A worker's container ends after each unit and starts again, so the line of a finished unit may be in the previous one's log.
worker_logs() {
  local pod
  for pod in $(kc -n "$NS" get pods -l app=castline-worker -o name); do
    kc -n "$NS" logs "$pod" -c app --tail=-1 2>/dev/null || true
    kc -n "$NS" logs "$pod" -c app --previous --tail=-1 2>/dev/null || true
  done
}

[ "${CASTLINE_E2E_UNIT:-}" = true ] || pending "full unit with the fake model: set the repository variable CASTLINE_E2E_UNIT=true once no other Castline (castline-local) serves $LINE during e2e runs; both would claim the same triaged issue"
[ -n "${CASTLINE_E2E_OWNER_TOKEN:-}" ] || pending "full unit with the fake model: needs the secret CASTLINE_E2E_OWNER_TOKEN (a person's token with Issues: write on $LINE)"
export GH_TOKEN="$CASTLINE_E2E_OWNER_TOKEN"

argo_stop() { kc -n argocd scale statefulset argocd-application-controller --replicas=0 >/dev/null
              kc -n argocd rollout status statefulset/argocd-application-controller --timeout=120s >/dev/null || true; }
argo_start() { kc -n argocd scale statefulset argocd-application-controller --replicas=1 >/dev/null
               kc -n argocd rollout status statefulset/argocd-application-controller --timeout=300s >/dev/null || true; }

num=""
merged=""
cleanup() {
  kc -n "$NS" set env deploy/castline-worker CASTLINE_FAKE_MODEL- CASTLINE_FAKE_MODEL_ACK- >/dev/null 2>&1 || true
  argo_start
  if [ -n "$num" ] && [ -z "$merged" ]; then   # a failed run leaves nothing for a later dispatcher to pick up
    gh issue edit "$num" -R "$LINE" --remove-label triaged >/dev/null 2>&1 || true
    gh pr list -R "$LINE" --head "fix/issue-$num" --state open --json number --jq '.[].number' 2>/dev/null |
      while read -r pr; do gh pr close "$pr" -R "$LINE" --delete-branch >/dev/null 2>&1 || true; done
    gh issue close "$num" -R "$LINE" --comment "install e2e: the fake-model unit did not finish; closed by the test" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

# 1. the image carries the fake, and the switch reaches this cluster's workers only
kc -n "$NS" exec deploy/castline-worker -- test -x /app/fake-model/claude \
  || fail "the castline-worker image has no /app/fake-model/claude (pin a build with the fake-model switch)"
argo_stop
kc -n "$NS" set env deploy/castline-worker CASTLINE_FAKE_MODEL=1 CASTLINE_FAKE_MODEL_ACK="$LINE" >/dev/null
kc -n "$NS" rollout status deploy/castline-worker --timeout=300s >/dev/null
sleep 5
worker_logs | grep '"fake_model_on"' >/dev/null \
  || fail "the workers do not warn fake_model_on after the switch was set"
ok "the workers run with the fake-model switch and warn fake_model_on"

# 2. an issue labelled triaged by a person: this run's own, so nothing else is touched
err=$(mktemp)
if ! url=$(gh issue create -R "$LINE" --title "e2e: fake-model unit $(date -u +%Y%m%dT%H%M%SZ)" \
      --body "Created by castline-gitops' install e2e. A worker builds it with the test-only fake model; the PR closes it." 2>"$err"); then
  if grep -qiE "403|not accessible|permission" "$err"; then
    pending "full unit with the fake model: CASTLINE_E2E_OWNER_TOKEN cannot create issues; it needs Issues: write on $LINE"
  fi
  fail "gh issue create on $LINE failed: $(tr '\n' ' ' < "$err")"
fi
num=${url##*/}
if ! gh issue edit "$num" -R "$LINE" --add-label triaged >/dev/null 2>"$err"; then
  grep -qiE "403|not accessible|permission" "$err" \
    && pending "full unit with the fake model: CASTLINE_E2E_OWNER_TOKEN cannot label issues; it needs Issues: write on $LINE"
  fail "labelling $LINE#$num triaged failed: $(tr '\n' ' ' < "$err")"
fi
ok "issue $LINE#$num labelled triaged by a person"

# 3. claimed, built with the fake, landed by control on green CI
end=$(( $(date +%s) + WAIT_MINUTES * 60 ))
state=""
while [ "$(date +%s)" -lt "$end" ]; do
  state=$(gh pr list -R "$LINE" --head "fix/issue-$num" --state all --json number,state \
          --jq 'map(.state) | if index("MERGED") then "MERGED" elif index("OPEN") then "OPEN" else "" end' 2>/dev/null || true)
  [ "$state" = MERGED ] && { merged=1; break; }
  sleep 20
done
worker_logs | grep '"fake_model_used"' >/dev/null \
  || fail "no worker logged fake_model_used: the claim of $LINE#$num was not built with the fake (PR state: ${state:-none})"
[ -n "$merged" ] || fail "the PR of $LINE#$num was not merged within $WAIT_MINUTES minutes (state: ${state:-none})"
ok "a worker built $LINE#$num with the fake model and control merged its PR on green CI"
[ "$(gh issue view "$num" -R "$LINE" --json state --jq .state)" = CLOSED ] || fail "the merged PR did not close $LINE#$num"
ok "the merged PR closed $LINE#$num"

# 4. the unit's cost is in the dispatcher's ledger (castline status shows today's spend)
used=$(castline status --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["budget"]["used_usd"])')
python3 -c "import sys; sys.exit(0 if float('$used') > 0 else 1)" \
  || fail "castline status shows no spend after the unit (used_usd=$used); the fake session costs USD 0.006"
ok "castline status shows today's spend after the unit (used_usd=$used)"

# 5. every connection of the whole unit (claim, token, clone, push, PR, landing) is on the README privacy list
bash tests/e2e/egress-record.sh
ok "egress record of a whole unit"
echo "OK: a whole unit with the fake model"
