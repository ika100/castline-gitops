#!/bin/sh
# Castline install (spec 001, plan: castline-gitops). One command on a fresh systemd Linux machine:
#
#   curl -fsSL https://raw.githubusercontent.com/<system-repo>/main/install.sh | sudo sh -s -- \
#     --claude-auth subscription|api-key [--daily-budget-usd <n>] --claude-credential-file <f> \
#     --github-app-id <id> --github-app-key-file <f> --system-repo <owner/repo> \
#     --runs-repo <owner/repo> --repos <owner/a,...> \
#     --notify github|slack [--notify-file <f>] [--ref <sha>]
#
# --daily-budget-usd is required with --claude-auth api-key and has no default; with --claude-auth subscription it is
# not needed, and one that is given is ignored with a warning (AC-001.23).
#
# It validates every setting before it installs anything, then installs k3s and Argo CD (both pinned by version and
# SHA-256), writes the Secrets of castline-dev, points Argo CD at the system repo, waits until control and 2 workers are
# ready (AC-001.1) and runs `castline check` (AC-001.22).
#
# Re-running it with other settings updates the Secrets and restarts control. It does not change the usage limit: the
# dispatcher takes that from .platform/dispatch.yml in the line repo (README.md, "Usage limit"). k3s and Argo CD are
# left as they are when the pinned versions already run. The worker bearer is kept.
set -eu

# ---- pins (change version and checksum together; see docs/project-notes.md) ----------------------------------------
K3S_VERSION="v1.37.4+k3s1"
# install.sh of that k3s tag: the script get.k3s.io serves, fetched from the tag so that its checksum stays valid
K3S_INSTALL_SH_SHA256="ed01f89fd977bf20ac1516bbebf8370bf3ddbaa55dac8aba610956a4c78cc00b"  # pragma: allowlist secret (a public checksum)
# the k3s binaries of that release (sha256sum-amd64.txt / sha256sum-arm64.txt of the GitHub release)
K3S_BIN_SHA256_AMD64="ad6b0a993104a25431e33689048daa021c446e0dbe084da22ab3efe4cea65107"  # pragma: allowlist secret (a public checksum)
K3S_BIN_SHA256_ARM64="01b36617b995c4f796072a711c52eb82631cb7340e0de07884b80ff6125118f0"  # pragma: allowlist secret (a public checksum)
ARGOCD_VERSION="v3.6.7"
ARGOCD_INSTALL_SHA256="d66136c93d0bb5af563e5dc784dfdf1276e13a2e2dbcd559454c84ebebcfbb04"  # pragma: allowlist secret (a public checksum)

NS="castline-dev"
TEMPLATE_REPO="ika100/castline-gitops"   # the repo URL the rendered Argo files carry
READY_TIMEOUT_S="${CASTLINE_READY_TIMEOUT_S:-1200}"
# CI hooks for the install e2e while the component images are not built yet (pending, see install-e2e.yml):
EXPECT_WORKERS="${CASTLINE_EXPECT_WORKERS:-2}"
SKIP_CHECK="${CASTLINE_INSTALL_SKIP_CHECK:-0}"

say() { printf 'castline install: %s\n' "$*"; }

usage() {
  sed -n '2,19p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//' || true
  echo "Settings: see the header above, or README.md of the system repo."
}

# ---- settings -------------------------------------------------------------------------------------------------------
BUDGET="" BUDGET_GIVEN="" CLAUDE_AUTH="" CLAUDE_FILE="" APP_ID="" APP_KEY_FILE="" SYSTEM_REPO="" RUNS_REPO=""
REPOS="" NOTIFY="" NOTIFY_FILE="" REF="main"
ARG_ERRORS=""

need_value() {   # need_value <flag> <remaining-arg-count>
  if [ "$2" -lt 2 ]; then
    ARG_ERRORS="${ARG_ERRORS}$1 needs a value|add a value after $1
"
    return 1
  fi
  return 0
}

while [ $# -gt 0 ]; do
  arg="$1"
  case "$arg" in
    --*=*) val="${arg#*=}"; arg="${arg%%=*}"; shift; set -- "$arg" "$val" "$@" ;;
  esac
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --daily-budget-usd) need_value "$1" $# && BUDGET="$2" && BUDGET_GIVEN=1 && shift ;;
    --claude-auth) need_value "$1" $# && CLAUDE_AUTH="$2" && shift ;;
    --claude-credential-file) need_value "$1" $# && CLAUDE_FILE="$2" && shift ;;
    --github-app-id) need_value "$1" $# && APP_ID="$2" && shift ;;
    --github-app-key-file) need_value "$1" $# && APP_KEY_FILE="$2" && shift ;;
    --system-repo) need_value "$1" $# && SYSTEM_REPO="$2" && shift ;;
    --runs-repo) need_value "$1" $# && RUNS_REPO="$2" && shift ;;
    --repos) need_value "$1" $# && REPOS="$2" && shift ;;
    --notify) need_value "$1" $# && NOTIFY="$2" && shift ;;
    --notify-file) need_value "$1" $# && NOTIFY_FILE="$2" && shift ;;
    --ref) need_value "$1" $# && REF="$2" && shift ;;
    *) ARG_ERRORS="${ARG_ERRORS}unknown argument '$1'|remove it; run with --help for the settings
" ;;
  esac
  shift
done

# Every problem is collected first and printed together, each with a one-line fix; nothing is installed before this.
PROBLEMS=""
problem() { PROBLEMS="${PROBLEMS}$1|$2
"; }

repo_ok() { printf '%s\n' "$1" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9._-]{1,100}$'; }
readable() { [ -n "$1" ] && [ -f "$1" ] && [ -r "$1" ] && [ -s "$1" ]; }

# the auth mode first: it decides whether a daily budget is needed (AC-001.23)
case "$CLAUDE_AUTH" in
  subscription)
    if [ -n "$BUDGET_GIVEN" ]; then say "the daily budget applies only to API-key installs and is ignored"; fi ;;
  api-key)
    if [ -z "$BUDGET" ]; then
      problem "the daily budget setting is missing (there is no default)" "add --daily-budget-usd <USD per day>, for example --daily-budget-usd 30"
    elif ! printf '%s\n' "$BUDGET" | grep -Eq '^[0-9]{1,6}(\.[0-9]{1,2})?$' || ! awk "BEGIN{exit !($BUDGET > 0)}"; then
      problem "the daily budget '$BUDGET' is not a positive amount in USD" "use a number above 0 with at most 2 decimals, for example --daily-budget-usd 30"
    fi ;;
  "") problem "the Claude auth mode is missing" "add --claude-auth subscription (a Claude subscription token) or --claude-auth api-key" ;;
  *) problem "the Claude auth mode '$CLAUDE_AUTH' is unknown" "use --claude-auth subscription or --claude-auth api-key" ;;
esac
if [ -z "$CLAUDE_FILE" ]; then
  problem "the Claude credential file is missing" "add --claude-credential-file <file holding the token or API key>"
elif ! readable "$CLAUDE_FILE"; then
  problem "the Claude credential file '$CLAUDE_FILE' cannot be read or is empty" "point --claude-credential-file at a readable, non-empty file"
fi

if [ -z "$APP_ID" ]; then
  problem "the GitHub App id is missing" "add --github-app-id <numeric App id from the App's settings page>"
elif ! printf '%s\n' "$APP_ID" | grep -Eq '^[0-9]{1,12}$'; then
  problem "the GitHub App id '$APP_ID' is not a number" "use the numeric App id from the App's settings page"
fi
if [ -z "$APP_KEY_FILE" ]; then
  problem "the GitHub App private key file is missing" "add --github-app-key-file <the .pem file downloaded from the App's settings>"
elif ! readable "$APP_KEY_FILE"; then
  problem "the GitHub App key file '$APP_KEY_FILE' cannot be read or is empty" "point --github-app-key-file at the downloaded .pem file"
elif ! grep -q 'PRIVATE KEY-----' "$APP_KEY_FILE"; then
  problem "the GitHub App key file '$APP_KEY_FILE' holds no PEM private key" "download a new private key from the App's settings and point --github-app-key-file at it"
fi

if [ -z "$SYSTEM_REPO" ]; then
  problem "the system repo is missing" "add --system-repo <owner/repo>, the repo this installer comes from"
elif ! repo_ok "$SYSTEM_REPO"; then
  problem "the system repo '$SYSTEM_REPO' is not owner/repo" "use --system-repo <owner/repo>"
fi

LINE_REPOS=""
if [ -z "$REPOS" ]; then
  problem "the line repos are missing" "add --repos <owner/a,owner/b>, the repos Castline builds"
else
  for r in $(printf '%s' "$REPOS" | tr ',' ' '); do
    if repo_ok "$r"; then LINE_REPOS="$LINE_REPOS $r"; else
      problem "the line repo '$r' is not owner/repo" "list the line repos as --repos owner/a,owner/b"
    fi
  done
fi

in_line() { for x in $LINE_REPOS; do [ "$x" = "$1" ] && return 0; done; return 1; }
check_store() {   # check_store <flag> <value> <what>
  if [ -z "$2" ]; then
    problem "the $3 setting is missing (there is no default)" "create a private repo (gh repo create <owner/repo> --private), add it to the App's installation, then add $1 <owner/repo>"
  elif ! repo_ok "$2"; then
    problem "the $3 '$2' is not owner/repo" "use $1 <owner/repo>"
  elif [ "$2" = "$SYSTEM_REPO" ]; then
    problem "the $3 '$2' is the system repo" "use a separate private repo: gh repo create <owner/repo> --private, then $1 <owner/repo>"
  elif in_line "$2"; then
    problem "the $3 '$2' is also a line repo" "use a separate private repo that is not in --repos"
  fi
}
check_store --runs-repo "$RUNS_REPO" "run store"

case "$NOTIFY" in
  github) ;;
  slack)
    if ! readable "$NOTIFY_FILE"; then
      problem "--notify slack needs the webhook" "add --notify-file <file with one line SLACK_WEBHOOK_URL=https://hooks.slack.com/...>"
    elif ! grep -Eq '^SLACK_WEBHOOK_URL=https://hooks\.slack\.com/' "$NOTIFY_FILE"; then
      problem "the notify file '$NOTIFY_FILE' has no SLACK_WEBHOOK_URL=https://hooks.slack.com/... line" "write the Slack webhook as SLACK_WEBHOOK_URL=https://hooks.slack.com/... into it"
    fi ;;
  email) problem "--notify email is not supported in M1 (the egress proxy carries HTTPS only, no SMTP)" "use --notify github or --notify slack" ;;
  "") problem "the notification channel is missing" "add --notify github (or --notify slack with --notify-file)" ;;
  *) problem "the notification channel '$NOTIFY' is unknown" "use --notify github or --notify slack" ;;
esac

if ! printf '%s\n' "$REF" | grep -Eq '^[A-Za-z0-9._/-]{1,100}$'; then
  problem "the ref '$REF' is not a branch, tag or commit" "use --ref <commit sha> or leave it out for main"
fi

# the machine
if [ "$(id -u)" != 0 ]; then
  problem "the installer is not running as root" "run it with sudo: curl -fsSL .../install.sh | sudo sh -s -- <settings>"
fi
if [ "$(uname -s)" != Linux ]; then
  problem "this machine runs $(uname -s), not Linux" "run the installer on a systemd Linux machine"
fi
if [ ! -d /run/systemd/system ]; then
  problem "systemd is not running on this machine" "use a Linux distribution that boots with systemd (k3s installs as a systemd service)"
fi
case "$(uname -m)" in
  x86_64|amd64) ARCH=amd64; K3S_BIN_SHA256="$K3S_BIN_SHA256_AMD64"; K3S_ASSET=k3s ;;
  aarch64|arm64) ARCH=arm64; K3S_BIN_SHA256="$K3S_BIN_SHA256_ARM64"; K3S_ASSET=k3s-arm64 ;;
  *) ARCH=""; K3S_BIN_SHA256=""; K3S_ASSET=""
     problem "the CPU architecture $(uname -m) is not supported" "use an amd64 or arm64 machine" ;;
esac
for tool in curl sha256sum awk sed grep od tr head install mktemp systemctl; do
  command -v "$tool" >/dev/null 2>&1 || problem "the command '$tool' is missing" "install it with the package manager (for example: apt-get install -y $tool)"
done

if [ -n "$ARG_ERRORS$PROBLEMS" ]; then
  printf '%s%s' "$ARG_ERRORS" "$PROBLEMS" | while IFS='|' read -r what fix; do
    [ -n "$what" ] || continue
    printf 'castline install: %s\n  fix: %s\n' "$what" "$fix" >&2
  done
  say "nothing was installed." >&2
  exit 1
fi

# ---- install --------------------------------------------------------------------------------------------------------
umask 077
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT INT TERM

fail() { printf 'castline install: %s\n  fix: %s\n' "$1" "$2" >&2; exit 1; }

fetch() {   # fetch <url> <file>
  curl -fsSL --proto '=https' --tlsv1.2 --retry 3 --retry-delay 2 -o "$2" "$1" \
    || fail "could not download $1" "check the machine's outbound HTTPS access and run the installer again"
}
verify() {  # verify <file> <sha256> <what>
  got=$(sha256sum "$1" | awk '{print $1}')
  [ "$got" = "$2" ] || fail "$3 has SHA-256 $got, expected $2" "do not run it; report this at https://github.com/$TEMPLATE_REPO/issues"
}
kc() { k3s kubectl "$@"; }

# k3s
if command -v k3s >/dev/null 2>&1 && k3s --version 2>/dev/null | grep -qF "$K3S_VERSION" && systemctl is-active --quiet k3s; then
  say "k3s $K3S_VERSION already runs"
else
  say "installing k3s $K3S_VERSION"
  fetch "https://raw.githubusercontent.com/k3s-io/k3s/${K3S_VERSION}/install.sh" "$WORK/k3s-install.sh"
  verify "$WORK/k3s-install.sh" "$K3S_INSTALL_SH_SHA256" "the k3s install script"
  tag_url=$(printf '%s' "$K3S_VERSION" | sed 's/+/%2B/')
  fetch "https://github.com/k3s-io/k3s/releases/download/${tag_url}/${K3S_ASSET}" "$WORK/k3s"
  verify "$WORK/k3s" "$K3S_BIN_SHA256" "the k3s binary ($ARCH)"
  install -m 0755 "$WORK/k3s" /usr/local/bin/k3s
  # flannel and the embedded kube-router network policy controller stay on (they enforce the NetworkPolicies)
  INSTALL_K3S_VERSION="$K3S_VERSION" INSTALL_K3S_SKIP_DOWNLOAD=true \
    INSTALL_K3S_EXEC="server --secrets-encryption --write-kubeconfig-mode 600" \
    sh "$WORK/k3s-install.sh"
fi

say "waiting for the k3s node"
i=0
until kc get nodes 2>/dev/null | grep -q ' Ready'; do
  i=$((i + 1)); [ "$i" -le 100 ] || fail "the k3s node did not become ready within 5 minutes" "check: journalctl -u k3s"
  sleep 3
done

# Argo CD
if kc -n argocd get deploy argocd-server -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null | grep -q ":${ARGOCD_VERSION}\$"; then
  say "Argo CD $ARGOCD_VERSION already runs"
else
  say "installing Argo CD $ARGOCD_VERSION"
  fetch "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml" "$WORK/argocd.yaml"
  verify "$WORK/argocd.yaml" "$ARGOCD_INSTALL_SHA256" "the Argo CD install.yaml"
  kc create namespace argocd --dry-run=client -o yaml | kc apply -f - >/dev/null
  kc apply -n argocd --server-side --force-conflicts -f "$WORK/argocd.yaml" >/dev/null
fi
for d in argocd-redis argocd-repo-server argocd-server argocd-applicationset-controller; do
  kc -n argocd rollout status "deploy/$d" --timeout=600s >/dev/null || fail "Argo CD ($d) did not become ready" "check: sudo k3s kubectl -n argocd get pods"
done
kc -n argocd rollout status statefulset/argocd-application-controller --timeout=600s >/dev/null \
  || fail "Argo CD (application controller) did not become ready" "check: sudo k3s kubectl -n argocd get pods"

# the namespace, before Argo CD creates any pod in it: no service-account token for control or the workers (AC-001.6)
kc create namespace "$NS" --dry-run=client -o yaml | kc apply -f - >/dev/null
kc label namespace "$NS" app.kubernetes.io/managed-by=gitops-app --overwrite >/dev/null
i=0
until kc -n "$NS" get serviceaccount default >/dev/null 2>&1; do
  i=$((i + 1)); [ "$i" -le 40 ] || fail "the default ServiceAccount of $NS did not appear" "check: sudo k3s kubectl -n $NS get serviceaccounts"
  sleep 3
done
kc -n "$NS" patch serviceaccount default -p '{"automountServiceAccountToken": false}' >/dev/null

# Secrets (values only from files, never as arguments)
oneline() { tr -d '\r\n' < "$1" > "$2"; }
apply_secret() { kc -n "$NS" create secret generic "$@" --dry-run=client -o yaml | kc apply -f - >/dev/null; }
say "writing the Secrets of $NS"

printf '%s' "$(printf '%s' "$LINE_REPOS" | sed 's/^ //; s/ /,/g')" > "$WORK/repos"
printf '%s' "$RUNS_REPO" > "$WORK/runs"
printf '%s' "$NOTIFY" > "$WORK/notify"
set -- castline-settings \
  --from-file=CASTLINE_REPOS="$WORK/repos" --from-file=CPLAT_RUNS_REPO="$WORK/runs" \
  --from-file=CASTLINE_NOTIFY="$WORK/notify"
if [ "$CLAUDE_AUTH" = api-key ]; then   # on a subscription the key is left out, so apply removes one from an earlier install
  printf '%s' "$BUDGET" > "$WORK/budget"
  set -- "$@" --from-file=CASTLINE_DAILY_BUDGET_USD="$WORK/budget"
fi
if [ "$NOTIFY" = slack ]; then
  sed -n 's/^SLACK_WEBHOOK_URL=//p' "$NOTIFY_FILE" | head -n 1 | tr -d '\r\n' > "$WORK/slack"
  set -- "$@" --from-file=SLACK_WEBHOOK_URL="$WORK/slack"
fi
apply_secret "$@"   # control only (system.yaml secretRefs)

printf '%s' "$CLAUDE_AUTH" > "$WORK/claude-auth"
oneline "$CLAUDE_FILE" "$WORK/claude"
if [ "$CLAUDE_AUTH" = subscription ]; then claude_key=CLAUDE_CODE_OAUTH_TOKEN; else claude_key=ANTHROPIC_API_KEY; fi
apply_secret castline-claude --from-file=CASTLINE_CLAUDE_AUTH="$WORK/claude-auth" --from-file="$claude_key=$WORK/claude"   # workers and control (the dispatcher's own model calls)

printf '%s' "$APP_ID" > "$WORK/app-id"
apply_secret castline-github-app --from-file=CASTLINE_GITHUB_APP_ID="$WORK/app-id" \
  --from-file=CASTLINE_GITHUB_APP_PRIVATE_KEY="$APP_KEY_FILE"   # control only

if kc -n "$NS" get secret castline-worker-auth >/dev/null 2>&1; then
  say "keeping the existing worker bearer (castline-worker-auth)"
else
  od -An -N32 -tx1 /dev/urandom | tr -d ' \n' > "$WORK/worker-auth"
  apply_secret castline-worker-auth --from-file=CASTLINE_WORKER_AUTH="$WORK/worker-auth"   # control and the workers
fi
if kc -n "$NS" get secret castline-item-key >/dev/null 2>&1; then
  say "keeping the existing item key (castline-item-key)"
else
  # the key of control's admission values (HMAC of the claim id): random once, never rewritten, control only
  od -An -N32 -tx1 /dev/urandom | tr -d ' \n' > "$WORK/item-key"
  apply_secret castline-item-key --from-file=CASTLINE_ITEM_KEY="$WORK/item-key"
fi

# Argo CD -> the system repo, its dev environment only: staging and prod run on the owner's own clusters, never on an
# installed server. Without --ref (or --ref main) the root Application follows main; with another ref the
# ApplicationSet of that ref is applied directly, pinned to it (a test install that does not follow main).
raw="https://raw.githubusercontent.com/${SYSTEM_REPO}/${REF}"
retarget() { sed "s#https://github.com/${TEMPLATE_REPO}#https://github.com/${SYSTEM_REPO}#g" "$1"; }
code=$(curl -sSL --proto '=https' --tlsv1.2 --retry 3 -o "$WORK/operators-root.yaml" -w '%{http_code}' "$raw/operators/root.yaml" || true)
if [ "$code" = 200 ]; then
  say "applying the cluster operators (operators/root.yaml)"
  if [ "$REF" = main ]; then retarget "$WORK/operators-root.yaml"; else
    retarget "$WORK/operators-root.yaml" | sed "s#targetRevision: main#targetRevision: ${REF}#"; fi | kc apply -n argocd -f - >/dev/null
  # the cluster operators of the system repo (External Secrets, platform 5.x); wait for its CRDs as scripts/bootstrap.sh does
  i=0
  until kc get crd clustersecretstores.external-secrets.io >/dev/null 2>&1; do
    i=$((i + 1))
    if [ "$i" -gt 200 ]; then
      why=$(kc -n argocd get application platform-operators -o jsonpath='{.status.conditions[*].message}' 2>/dev/null | cut -c1-600 || true)
      fail "the External Secrets CRDs did not appear within 10 minutes; Argo CD says: ${why:-nothing}" "check: sudo k3s kubectl -n argocd get applications, then run the install command again"
    fi
    # Argo CD caches a failed read of the repo: ask for a fresh one every minute
    if [ $((i % 20)) -eq 0 ]; then
      kc -n argocd annotate application platform-operators argocd.argoproj.io/refresh=hard --overwrite >/dev/null 2>&1 || true
    fi
    sleep 3
  done
elif [ "$code" != 404 ]; then
  fail "could not read $raw/operators/root.yaml (HTTP $code)" "check that $SYSTEM_REPO is public and --ref $REF exists"
fi
if [ "$REF" = main ]; then
  fetch "$raw/bootstrap/environments/castline-dev.yaml" "$WORK/root.yaml"
  retarget "$WORK/root.yaml" | kc apply -n argocd -f - >/dev/null
else
  fetch "$raw/applications/castline/applicationset-dev.yaml" "$WORK/appset.yaml"
  retarget "$WORK/appset.yaml" | sed "s#targetRevision: main#targetRevision: ${REF}#" | kc apply -n argocd -f - >/dev/null
fi

# a re-run with new settings: control reads castline-settings at start
if kc -n "$NS" get deploy castline-control >/dev/null 2>&1; then
  kc -n "$NS" rollout restart deploy/castline-control >/dev/null
fi

# the host command
fetch "$raw/bin/castline" "$WORK/castline"
install -m 0755 "$WORK/castline" /usr/local/bin/castline

say "waiting until control and $EXPECT_WORKERS workers are ready (up to $((READY_TIMEOUT_S / 60)) minutes)"
ready() { kc -n "$NS" get deploy "$1" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true; }
waited=0
while :; do
  c=$(ready castline-control); w=$(ready castline-worker)
  if [ "${c:-0}" -ge 1 ] && [ "${w:-0}" -ge "$EXPECT_WORKERS" ]; then break; fi
  if [ "$waited" -ge "$READY_TIMEOUT_S" ]; then
    kc -n "$NS" get pods >&2 || true
    # control answers castline check while it is not ready (a broken piece is often why): show every failing check
    # with its fix before giving up (AC-001.22)
    if [ "$SKIP_CHECK" != 1 ] && [ "$(kc -n "$NS" get pod -l app=castline-control \
         -o jsonpath='{.items[0].status.containerStatuses[0].started}' 2>/dev/null || true)" = true ]; then
      say "running castline check to show what is missing"
      /usr/local/bin/castline check >&2 || true
    fi
    fail "control (${c:-0}/1 ready) and the workers (${w:-0}/$EXPECT_WORKERS ready) did not become ready in time" \
      "check: sudo k3s kubectl -n $NS get pods, then sudo k3s kubectl -n argocd get applications"
  fi
  sleep 10; waited=$((waited + 10))
done
say "control and $EXPECT_WORKERS workers are ready"

if [ "$SKIP_CHECK" = 1 ]; then
  say "skipping castline check (CASTLINE_INSTALL_SKIP_CHECK=1)"
  exit 0
fi
say "running castline check"
# right after the pods are ready a worker may not have reported its checks yet: a failing check is asked again
# twice, 20 seconds apart, and only the last answer is shown and counts
tries=0
while :; do
  tries=$((tries + 1)); rc=0
  out=$(/usr/local/bin/castline check 2>&1) || rc=$?
  if [ "$rc" != 1 ] || [ "$tries" -ge 3 ]; then break; fi
  sleep 20
done
printf '%s\n' "$out"
exit "$rc"
