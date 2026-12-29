#!/usr/bin/env bash
# scripts/env-setup.sh against two throwaway k3d clusters (needs Docker; `devbox run env-setup-test`): one that enforces
# NetworkPolicies and one that does not. Argo CD is only its CRDs here: the test looks at what the script applies.
set -euo pipefail
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
GOOD=castline-envtest BAD=castline-envtest-nopolicy
export KUBECONFIG="$T/kubeconfig"   # never the owner's own
cleanup() { k3d cluster delete $GOOD $BAD >/dev/null 2>&1 || true; rm -rf "$T"; }
trap cleanup EXIT
fail() { echo "FAIL  $1"; [ ! -f "$T/out" ] || sed 's/^/      /' "$T/out"; exit 1; }
ok() { echo "ok    $1"; }
image=$(sed -n 's/^k3s_pinned=.*:-\(rancher[^}"]*\).*/\1/p' scripts/local-cluster.sh | head -n 1)

openssl genrsa -out "$T/app.pem" 2048 2>/dev/null
echo "test-key" >"$T/claude"
base=(--runs-repo o/runs --claude-auth api-key --claude-credential-file "$T/claude" --daily-budget-usd 30 --github-app-id 1 --github-app-key-file "$T/app.pem")
setup() { CASTLINE_ENV_SETUP_OFFLINE=1 CASTLINE_ENV_SETUP_YES=$2 KUBE_CONTEXT=k3d-$1 bash scripts/env-setup.sh "$2" "${@:3}" >"$T/out" 2>&1; }
refused() { grep -qF "$1" "$T/out" || fail "the refusal does not say: $1"; }
cluster() {   # cluster <name> [k3d arguments]
  k3d cluster create "$1" ${image:+--image "$image"} --no-lb --k3s-arg '--disable=traefik@server:0' "${@:2}" --wait --timeout 180s >/dev/null 2>&1 || fail "k3d cluster $1"
  local c=k3d-$1 kind plural
  kubectl --context "$c" create namespace argocd >/dev/null
  for kind in Application ApplicationSet; do
    plural=$(tr '[:upper:]' '[:lower:]' <<<"$kind")s
    kubectl --context "$c" apply -f - >/dev/null <<Y
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata: {name: $plural.argoproj.io}
spec:
  group: argoproj.io
  scope: Namespaced
  names: {kind: $kind, plural: $plural, singular: ${plural%s}}
  versions: [{name: v1alpha1, served: true, storage: true, schema: {openAPIV3Schema: {type: object, x-kubernetes-preserve-unknown-fields: true}}}]
Y
  done
  kubectl --context "$c" wait --for=condition=Established crd/applications.argoproj.io crd/applicationsets.argoproj.io --timeout=60s >/dev/null
}
get() { kubectl --context "k3d-$GOOD" "$@"; }

echo "== the kind of Claude credential, before any cluster is touched"
printf 'sk-ant-%s-test' oat01 >"$T/oauth"; printf 'sk-ant-%s-test' api03 >"$T/apikey"
if setup none prod --repos o/line "${base[@]}" --claude-credential-file "$T/oauth"; then fail "a subscription token passed as an API key"; fi
refused "holds a subscription token, not an API key"
if setup none prod --repos o/line "${base[@]}" --claude-auth subscription --claude-credential-file "$T/apikey"; then fail "an API key passed as a subscription token"; fi
refused "holds an API key, not a subscription token"
if grep -q 'sk-ant-' "$T/out"; then fail "the refusal shows the credential"; fi
ok "a credential of the other kind is refused"

echo "== a cluster that enforces NetworkPolicies"
cluster $GOOD
if CASTLINE_MIN_DISK_GIB=999999 setup $GOOD prod --repos o/line "${base[@]}"; then fail "a node without room was accepted"; fi
refused "no node has 999999 GiB of free disk"
if get get namespace castline-prod >/dev/null 2>&1; then fail "a refused setup created the namespace"; fi
ok "a node without room is refused before anything is written"
setup $GOOD prod --repos o/line "${base[@]}" || fail "prod setup"
ok "prod is set up"
[ "$(get -n castline-prod get secret castline-settings -o jsonpath='{.data.CASTLINE_REPOS}' | base64 -d)" = o/line ] || fail "CASTLINE_REPOS"
[ "$(get -n castline-prod get secret castline-claude -o jsonpath='{.data.ANTHROPIC_API_KEY}' | base64 -d)" = test-key ] || fail "ANTHROPIC_API_KEY"
[ "$(get -n castline-prod get serviceaccount default -o jsonpath='{.automountServiceAccountToken}')" = false ] || fail "the default ServiceAccount mounts its token"
ok "the Secrets and the token-less ServiceAccount are there"
[ "$(get -n argocd get applications -o name)" = application.argoproj.io/castline-prod-root ] || fail "Applications: $(get -n argocd get applications -o name)"
ok "Argo CD follows prod only"
if grep -qF test-key "$T/out"; then fail "the output shows the credential"; fi
key=$(get -n castline-prod get secret castline-item-key -o jsonpath='{.data}')
setup $GOOD prod --repos o/line,o/two "${base[@]}" || fail "second run"
[ "$key" = "$(get -n castline-prod get secret castline-item-key -o jsonpath='{.data}')" ] || fail "a second run changed the item key"
ok "a second run changes the settings and keeps the random keys"
if setup $GOOD staging --repos o/two "${base[@]}"; then fail "staging took prod's line repo"; fi
refused "castline-prod on this cluster already serves o/two"
if get get namespace castline-staging >/dev/null 2>&1; then fail "a refused setup created the namespace"; fi
ok "a line repo of another environment is refused before anything is written"
get apply -n argocd -f bootstrap/castline-root.yaml >/dev/null
get apply -n argocd -f applications/castline/applicationset-dev.yaml >/dev/null
setup $GOOD staging --repos o/three "${base[@]}" || fail "staging setup"
[ "$(get -n argocd get applications -o name | sort | tr '\n' ' ')" = "application.argoproj.io/castline-dev-root application.argoproj.io/castline-prod-root application.argoproj.io/castline-staging-root " ] || fail "Applications: $(get -n argocd get applications -o name)"
get -n argocd get applicationset castline-dev >/dev/null || fail "the dev ApplicationSet is gone"
ok "the combined root gives way to one root per environment, and dev keeps its ApplicationSet"
if get get namespace castline-policy-probe -o jsonpath='{.status.phase}' 2>/dev/null | grep -q Active; then fail "the probe namespace is left behind"; fi
ok "the probe is cleaned up"

echo "== a cluster that does not enforce them"
cluster $BAD --k3s-arg '--disable-network-policy@server:0'
if setup $BAD prod --repos o/line "${base[@]}"; then fail "a cluster without NetworkPolicies was accepted"; fi
refused "this cluster does not enforce NetworkPolicies"
if kubectl --context k3d-$BAD get namespace castline-prod >/dev/null 2>&1; then fail "it wrote the namespace anyway"; fi
ok "refused, and nothing was written"
echo "OK: env-setup"
