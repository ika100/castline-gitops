#!/usr/bin/env bash
# Set up one environment of the owner's own Castline on its cluster (human only, once per environment; run it again to
# change a setting). It touches nothing but the namespace castline-<env> and that environment's root Application:
#
#   KUBE_CONTEXT=<context> devbox run env-setup -- <staging|prod|dev> --repos <owner/a,...> --runs-repo <owner/repo> \
#     --claude-auth api-key|subscription --claude-credential-file <f> [--daily-budget-usd <n>] \
#     --github-app-id <id> --github-app-key-file <f>
#
# 1. checks the settings, the free disk space, and that the cluster enforces NetworkPolicies: without them a worker,
#    which reads text written by strangers, could reach the owner's home network;
# 2. writes the Secrets of castline-<env> (values only from files);
# 3. applies bootstrap/environments/castline-<env>.yaml, so Argo CD follows main.
#
# Not `devbox run bootstrap` on a shared cluster: that applies every environment and takes over External Secrets.
# Each environment needs line repos of its own: two Castlines on one line repo claim each other's issues. It also needs a
# GitHub App of its own: an App has one hourly API allowance, and three Castlines used it up (2026-12-29).
# install.sh does the same for a fresh machine of its own (k3s and Argo CD included), always as dev.
set -euo pipefail
cd "$(dirname "$0")/.."

PROBE_IMAGE="docker.io/library/busybox:1.37.0"
die() { echo "env-setup: $1" >&2; [ -z "${2:-}" ] || echo "  fix: $2" >&2; exit 1; }
usage() { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; }

ENVIRONMENT=${1:-}
case "$ENVIRONMENT" in
  dev|staging|prod) shift ;;
  -h|--help|"") usage; exit 0 ;;
  *) die "unknown environment '$ENVIRONMENT'" "dev, staging or prod" ;;
esac
REPOS="" RUNS_REPO="" CLAUDE_AUTH="" CLAUDE_FILE="" BUDGET="" APP_ID="" APP_KEY_FILE=""
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || die "$1 needs a value"
  case "$1" in
    --repos) REPOS=$2 ;;
    --runs-repo) RUNS_REPO=$2 ;;
    --claude-auth) CLAUDE_AUTH=$2 ;;
    --claude-credential-file) CLAUDE_FILE=$2 ;;
    --daily-budget-usd) BUDGET=$2 ;;
    --github-app-id) APP_ID=$2 ;;
    --github-app-key-file) APP_KEY_FILE=$2 ;;
    *) die "unknown argument '$1'" "run it with --help" ;;
  esac
  shift 2
done

# ---- settings (nothing is written before all of them are right)
[ -n "${KUBE_CONTEXT:-}" ] || die "KUBE_CONTEXT is not set" "name the cluster: KUBE_CONTEXT=<context> devbox run env-setup -- $ENVIRONMENT ..."
slug='^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
[[ $RUNS_REPO =~ $slug ]] || die "--runs-repo '$RUNS_REPO' is not <owner>/<repo>"
[ -n "$REPOS" ] || die "--repos is missing"
IFS=, read -r -a LINE_REPOS <<<"$REPOS"
for repo in "${LINE_REPOS[@]}"; do
  [[ $repo =~ $slug ]] || die "line repo '$repo' is not <owner>/<repo>"
  [ "$repo" != "$RUNS_REPO" ] || die "the run store '$repo' is also a line repo" "use a private repo of its own"
done
[[ $APP_ID =~ ^[0-9]+$ ]] || die "--github-app-id '$APP_ID' is not a number"
grep -q 'PRIVATE KEY-----' "$APP_KEY_FILE" 2>/dev/null || die "the App key file '$APP_KEY_FILE' holds no PEM private key"
[ -s "$CLAUDE_FILE" ] || die "the Claude credential file '$CLAUDE_FILE' cannot be read or is empty"
case "$CLAUDE_AUTH" in
  api-key)
    [[ $BUDGET =~ ^[0-9]+(\.[0-9]+)?$ ]] || die "--daily-budget-usd '$BUDGET' is not an amount" "required with --claude-auth api-key"
    claude_key=ANTHROPIC_API_KEY ;;
  subscription) BUDGET="" claude_key=CLAUDE_CODE_OAUTH_TOKEN ;;
  *) die "--claude-auth '$CLAUDE_AUTH' is unknown" "api-key or subscription" ;;
esac
# a credential of the other kind is accepted by the cluster and then fails every sign-in
if [ "$CLAUDE_AUTH" = api-key ] && grep -q '^[[:space:]]*sk-ant-oat' "$CLAUDE_FILE"; then
  die "'$CLAUDE_FILE' holds a subscription token, not an API key" "create an API key in the Claude Console, or use --claude-auth subscription"
elif [ "$CLAUDE_AUTH" = subscription ] && grep -q '^[[:space:]]*sk-ant-api' "$CLAUDE_FILE"; then
  die "'$CLAUDE_FILE' holds an API key, not a subscription token" "run claude setup-token for a token, or use --claude-auth api-key"
fi

# the dispatcher obeys the line repo's own file: it needs a USD amount on a subscription too, until mode plan works on a
# server (sdlc-foundry#1795), and with an API key a different amount here would only mislead
if [ "${CASTLINE_ENV_SETUP_OFFLINE:-}" != 1 ]; then
  for repo in "${LINE_REPOS[@]}"; do
    policy=$(gh api -H 'Accept: application/vnd.github.raw' "repos/$repo/contents/.platform/dispatch.yml" 2>/dev/null) \
      || die "$repo has no .platform/dispatch.yml on its main branch" "control refuses every claim without it: add slots and budget"
    limit=$(sed -n 's/^ *usd_per_day: *\([0-9.]*\).*/\1/p' <<<"$policy" | head -n 1)
    [ -n "$limit" ] || die "$repo sets no budget.usd_per_day in .platform/dispatch.yml" "add budget: {mode: cost, usd_per_day: <n>}"
    [ -z "$BUDGET" ] || [ "$limit" = "$BUDGET" ] || die "$repo allows USD $limit per day, --daily-budget-usd says $BUDGET" "make both the same; the dispatcher obeys the file in the line repo"
  done
fi

NS=castline-$ENVIRONMENT
ROOT_FILE=bootstrap/environments/$NS.yaml
[ -f "$ROOT_FILE" ] || die "$ROOT_FILE is missing" "run it in an up-to-date checkout of main"
k() { kubectl --context "$KUBE_CONTEXT" --request-timeout=60s "$@"; }
k get namespace argocd >/dev/null || die "context $KUBE_CONTEXT does not answer or has no namespace argocd"
k get crd applications.argoproj.io >/dev/null 2>&1 || die "Argo CD is not installed on $KUBE_CONTEXT"
for other in dev staging prod; do
  [ "$other" != "$ENVIRONMENT" ] || continue
  theirs=$(k -n "castline-$other" get secret castline-settings -o jsonpath='{.data.CASTLINE_REPOS}' 2>/dev/null | base64 -d || true)
  for repo in "${LINE_REPOS[@]}"; do
    case ",$theirs," in *",$repo,"*) die "castline-$other on this cluster already serves $repo" "give $ENVIRONMENT a line repo of its own" ;; esac
  done
done

# room: the images take about 7 GiB and each worker unpacks 3.4 GiB. On a full disk Kubernetes evicts pods, also those of
# other systems on the cluster. An environment that already runs has its room and is only set up again.
MIN_DISK_GIB=${CASTLINE_MIN_DISK_GIB:-15}
if ! k -n "$NS" get deploy castline-worker >/dev/null 2>&1; then
  roomiest=0
  for node in $(k get nodes -o jsonpath='{.items[*].metadata.name}'); do
    free=$(k get --raw "/api/v1/nodes/$node/proxy/stats/summary" \
      | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["node"]["fs"]["availableBytes"] // 2**30)') \
      || die "could not read the free disk space of node $node"
    [ "$free" -le "$roomiest" ] || roomiest=$free
  done
  [ "$roomiest" -ge "$MIN_DISK_GIB" ] || die "no node has $MIN_DISK_GIB GiB of free disk (the most: $roomiest GiB). Nothing was installed" \
    "make room or give the node a bigger disk; look again with: KUBE_CONTEXT=$KUBE_CONTEXT devbox run cluster-room"
fi

echo "Environment $ENVIRONMENT (namespace $NS) on the cluster of context $KUBE_CONTEXT"
echo "  line repos: $REPOS · run store: $RUNS_REPO · Claude: $CLAUDE_AUTH${BUDGET:+, USD $BUDGET per day}"
if [ "${CASTLINE_ENV_SETUP_YES:-}" != "$ENVIRONMENT" ]; then
  read -r -p "Type the environment's name to go on: " answer
  [ "$answer" = "$ENVIRONMENT" ] || die "stopped, nothing was changed"
fi

WORK=$(mktemp -d); chmod 700 "$WORK"
PROBE=castline-policy-probe
cleanup() { rm -rf "$WORK"; k delete namespace "$PROBE" --ignore-not-found --wait=false >/dev/null 2>&1 || true; }
trap cleanup EXIT

# Kubernetes creates a namespace's default ServiceAccount a moment later, and refuses every pod before that
wait_sa() {
  for _ in $(seq 1 60); do k -n "$1" get serviceaccount default >/dev/null 2>&1 && return 0; sleep 1; done
  die "the namespace $1 got no default ServiceAccount within a minute"
}

# ---- the cluster enforces NetworkPolicies: a pod reaches the API server, then no longer once a deny-all policy exists
echo "Checking that the cluster enforces NetworkPolicies (up to 3 minutes)"
k delete namespace "$PROBE" --ignore-not-found --timeout=60s >/dev/null 2>&1 || true
k create namespace "$PROBE" >/dev/null
wait_sa "$PROBE"
k apply -f - >/dev/null <<Y
apiVersion: v1
kind: Pod
metadata: {name: probe, namespace: $PROBE}
spec:
  automountServiceAccountToken: false
  terminationGracePeriodSeconds: 0
  securityContext: {runAsNonRoot: true, runAsUser: 10001, seccompProfile: {type: RuntimeDefault}}
  containers:
  - name: probe
    image: $PROBE_IMAGE
    command: [sh, -c, 'while :; do if nc -z -w 2 "\$KUBERNETES_SERVICE_HOST" "\$KUBERNETES_SERVICE_PORT"; then echo open; else echo closed; fi; sleep 1; done']
    securityContext: {allowPrivilegeEscalation: false, readOnlyRootFilesystem: true, capabilities: {drop: [ALL]}}
Y
probe_says() {   # probe_says <open|closed>: the last three answers all say so, within 90 s
  local last
  for _ in $(seq 1 45); do
    last=$(k -n "$PROBE" logs probe --tail=3 2>/dev/null | sort -u || true)
    [ "$last" = "$1" ] && [ "$(k -n "$PROBE" logs probe --tail=3 2>/dev/null | wc -l)" -ge 3 ] && return 0
    sleep 2
  done
  return 1
}
probe_says open || die "the probe pod could not reach the API server without a policy, so the test says nothing" "check: the image $PROBE_IMAGE can be pulled on this cluster"
k apply -f - >/dev/null <<Y
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: deny-all, namespace: $PROBE}
spec: {podSelector: {}, policyTypes: [Ingress, Egress]}
Y
probe_says closed || die "this cluster does not enforce NetworkPolicies: a worker could reach everything on its network. Nothing was installed" \
  "use a network plugin that enforces them (k3s: do not start it with --disable-network-policy)"
echo "OK: NetworkPolicies are enforced"

# ---- namespace and Secrets, before Argo CD creates any pod there
k create namespace "$NS" --dry-run=client -o yaml | k apply -f - >/dev/null
k label namespace "$NS" app.kubernetes.io/managed-by=gitops-app --overwrite >/dev/null
wait_sa "$NS"
k -n "$NS" patch serviceaccount default -p '{"automountServiceAccountToken": false}' >/dev/null
put() { k -n "$NS" create secret generic "$@" --dry-run=client -o yaml | k apply -f - >/dev/null; }
printf '%s' "$REPOS" >"$WORK/repos"; printf '%s' "$RUNS_REPO" >"$WORK/runs"; printf github >"$WORK/notify"
settings=(--from-file=CASTLINE_REPOS="$WORK/repos" --from-file=CPLAT_RUNS_REPO="$WORK/runs" --from-file=CASTLINE_NOTIFY="$WORK/notify")
if [ -n "$BUDGET" ]; then printf '%s' "$BUDGET" >"$WORK/budget"; settings+=(--from-file=CASTLINE_DAILY_BUDGET_USD="$WORK/budget"); fi
put castline-settings "${settings[@]}"
printf '%s' "$CLAUDE_AUTH" >"$WORK/auth"; tr -d '\r\n' <"$CLAUDE_FILE" >"$WORK/claude"
put castline-claude --from-file=CASTLINE_CLAUDE_AUTH="$WORK/auth" --from-file="$claude_key=$WORK/claude"
printf '%s' "$APP_ID" >"$WORK/app-id"
put castline-github-app --from-file=CASTLINE_GITHUB_APP_ID="$WORK/app-id" --from-file=CASTLINE_GITHUB_APP_PRIVATE_KEY="$APP_KEY_FILE"
once() {   # once <secret> <key>: random, written once and never changed
  if k -n "$NS" get secret "$1" >/dev/null 2>&1; then echo "keeping the existing $1"; return; fi
  od -An -N32 -tx1 /dev/urandom | tr -d ' \n' >"$WORK/random"
  put "$1" --from-file="$2=$WORK/random"
}
once castline-worker-auth CASTLINE_WORKER_AUTH
once castline-item-key CASTLINE_ITEM_KEY
echo "OK: Secrets of $NS written"

# ---- Argo CD follows main for this environment only
if k -n argocd get application castline-root >/dev/null 2>&1; then
  # the combined root of `cluster-up` brings every environment, prod too; its ApplicationSets stay and move to the new roots
  echo "replacing the combined root Application castline-root by one per environment"
  k -n argocd patch application castline-root --type=merge -p '{"metadata":{"finalizers":null}}' >/dev/null
  k -n argocd delete application castline-root --cascade=orphan >/dev/null
  if k -n argocd get applicationset castline-dev >/dev/null 2>&1; then k apply -n argocd -f bootstrap/environments/castline-dev.yaml >/dev/null; fi
fi
k apply -n argocd -f "$ROOT_FILE" >/dev/null
if k -n "$NS" get deploy castline-control >/dev/null 2>&1; then k -n "$NS" rollout restart deploy/castline-control deploy/castline-worker >/dev/null; fi
echo "OK: Argo CD follows $ROOT_FILE. Castline starts there once $ENVIRONMENT has pinned versions."
echo "Next: KUBE_CONTEXT=$KUBE_CONTEXT CASTLINE_NAMESPACE=$NS bin/castline check"
