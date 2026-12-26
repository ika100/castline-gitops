#!/usr/bin/env bash
# Behaviour test of the castline-egress Squid configuration (AC-001.6, AC-001.11), outside any cluster: runs the pinned
# image from applications/castline/external/castline-egress/deployment.yaml with the package's configuration, read-only
# and as a non-root user like the pod, and checks what each listener lets through in both modes.
#
#   bash tests/egress/test-proxy.sh            needs Docker and outbound HTTPS (api.anthropic.com, github.com)
#
# Each check names the defence it proves; a check that passes when its defence is removed is caught by
# tests/egress/test-proxy.sh --mutants, which reruns the checks against configurations with one defence cut out.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
PKG="$ROOT/applications/castline/external/castline-egress"
IMAGE=$(sed -n 's/^ *image: *"\{0,1\}\(docker.io\/ubuntu\/squid[^"]*\)"\{0,1\}$/\1/p' "$PKG/deployment.yaml" | head -n 1)
[ -n "$IMAGE" ] || { echo "FAIL: no docker.io/ubuntu/squid image in $PKG/deployment.yaml" >&2; exit 1; }
case "$IMAGE" in *@sha256:*) ;; *) echo "FAIL: $IMAGE is not pinned by digest" >&2; exit 1 ;; esac

WORK=$(mktemp -d)
NAME="castline-egress-test-$$"
cleanup() { docker rm -f "$NAME" >/dev/null 2>&1 || true; rm -rf "$WORK"; }
trap cleanup EXIT

failures=0
pass() { printf 'ok    %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; failures=$((failures + 1)); }

# layout of the ConfigMap volume in the pod: /etc/castline-egress/{squid,allowlist}/...
stage() {
  rm -rf "${WORK:?}/etc"
  mkdir -p "$WORK/etc/squid" "$WORK/etc/allowlist"
  cp "$PKG"/squid/*.conf "$WORK/etc/squid/"
  cp "$PKG"/allowlist/*.txt "$WORK/etc/allowlist/"
  cp "$PKG/entrypoint.sh" "$WORK/etc/entrypoint.sh"
  chmod -R a+rX "$WORK/etc"
}

start() {   # start <mode>
  docker rm -f "$NAME" >/dev/null 2>&1 || true
  # --add-host: an allowlisted name that resolves to a private address (the DNS-rebinding case)
  docker run -d --name "$NAME" --read-only --user 584792:584792 --cap-drop ALL --security-opt no-new-privileges \
    --tmpfs /tmp --tmpfs /var/spool/squid --tmpfs /var/log/squid --tmpfs /run \
    --add-host api.github.com:10.20.30.40 \
    -e CASTLINE_EGRESS_MODE="$1" -v "$WORK/etc:/etc/castline-egress:ro" \
    -p 127.0.0.1::3128 -p 127.0.0.1::3129 \
    --entrypoint /bin/sh "$IMAGE" /etc/castline-egress/entrypoint.sh >/dev/null
  W=$(docker port "$NAME" 3128/tcp | head -n 1 | sed 's/.*://')
  C=$(docker port "$NAME" 3129/tcp | head -n 1 | sed 's/.*://')
  for _ in $(seq 1 30); do
    if curl -s -o /dev/null -x "http://127.0.0.1:$W" http://127.0.0.1/ 2>/dev/null; then return 0; fi
    sleep 1
  done
  docker logs "$NAME" >&2 || true
  echo "FAIL: squid did not start in mode $1" >&2
  exit 1
}

# connect <proxy port> <host:port>: prints the proxy's answer to CONNECT (200 = tunnel open, 403 = refused)
connect() {
  curl -s -o /dev/null -w '%{http_connect}' --max-time 15 -x "http://127.0.0.1:$1" "https://$2/" 2>/dev/null || true
}
plain() {   # plain <proxy port> <url>: a non-CONNECT request through the proxy
  curl -s -o /dev/null -w '%{http_code}' --max-time 15 -x "http://127.0.0.1:$1" "$2" 2>/dev/null || true
}
expect() {  # expect <want> <got> <description>
  if [ "$2" = "$1" ]; then pass "$3"; else fail "$3 (want $1, got ${2:-nothing})"; fi
}

run_checks() {   # run_checks <mode>
  start "$1"
  if [ "$1" = enforce ]; then
    expect 200 "$(connect "$W" api.anthropic.com:443)" "worker: allowlisted api.anthropic.com:443 is tunnelled"
    expect 403 "$(connect "$W" example.com:443)" "worker: example.com is not on the list and is refused"
    expect 200 "$(connect "$C" api.anthropic.com:443)" "control: allowlisted api.anthropic.com:443 is tunnelled (the dispatcher's own model calls)"
    expect 403 "$(connect "$C" pypi.org:443)" "control: the worker-only host pypi.org is refused on 3129"
    expect 403 "$(connect "$W" hooks.slack.com:443)" "worker: the control-only host hooks.slack.com is refused on 3128"
    expect 403 "$(connect "$W" sub.github.com:443)" "worker: a subdomain of an allowlisted host is refused (exact match)"
  else
    expect 200 "$(connect "$W" example.com:443)" "log-only: any public host on 443 is tunnelled for the worker listener"
    expect 200 "$(connect "$C" example.com:443)" "log-only: any public host on 443 is tunnelled for the control listener"
  fi
  expect 200 "$(connect "$C" github.com:443)" "control: allowlisted github.com:443 is tunnelled ($1)"
  expect 403 "$(connect "$W" github.com:22)" "CONNECT to a port other than 443 is refused ($1)"
  expect 403 "$(plain "$W" http://github.com/)" "a plain (non-CONNECT) request is refused ($1)"
  expect 403 "$(plain "$W" http://github.com:443/)" "a plain (non-CONNECT) request to an allowlisted host on 443 is refused ($1)"
  expect 403 "$(connect "$W" 140.82.112.3:443)" "a raw IP address is refused ($1)"
  expect 403 "$(connect "$W" 169.254.169.254:443)" "the metadata address is refused ($1)"
  expect 403 "$(connect "$W" 10.43.0.1:443)" "the cluster service range (kube API) is refused ($1)"
  expect 403 "$(connect "$W" api.github.com:443)" "an allowlisted name that resolves to a private address is refused ($1)"
  # the egress record: one JSON object per connection, with the host
  sleep 1
  if docker logs "$NAME" 2>/dev/null | grep '^{' | python3 -c '
import json, sys
lines = [json.loads(l) for l in sys.stdin if l.strip()]
assert lines, "no JSON access-log lines"
for l in lines:
    assert {"time", "listener", "host", "status", "method"} <= set(l), l
assert any(l["host"] == "github.com" for l in lines), "github.com missing from the log"
'; then pass "access log: one JSON line per connection with time, listener, host and status ($1)"
  else fail "access log: one JSON line per connection with time, listener, host and status ($1)"; fi
}

# A configuration with one defence removed must fail at least one check (in either mode): proves the checks are not vacuous.
mutants() {
  local base_fail
  for cut in 'http_access deny !CONNECT' 'http_access deny !tls_port' 'http_access deny raw_ip' 'http_access deny private_dst'; do
    stage
    grep -vF "$cut" "$PKG/squid/common.conf" > "$WORK/etc/squid/common.conf"
    base_fail=$failures
    run_checks enforce >/dev/null
    run_checks log-only >/dev/null
    if [ "$failures" -gt "$base_fail" ]; then
      failures=$base_fail; pass "mutant without '$cut' is caught"
    else
      fail "mutant without '$cut' passed every check"
    fi
  done
  stage
  sed 's/^http_access allow worker_port worker_hosts$/http_access allow worker_port/' "$PKG/squid/enforce.conf" > "$WORK/etc/squid/enforce.conf"
  base_fail=$failures
  run_checks enforce >/dev/null
  if [ "$failures" -gt "$base_fail" ]; then failures=$base_fail; pass "mutant without the worker allowlist is caught"
  else fail "mutant without the worker allowlist passed every check"; fi
}

# an unknown mode must refuse to start (fail closed)
stage
if docker run --rm --read-only --user 584792:584792 -e CASTLINE_EGRESS_MODE=allow-all -v "$WORK/etc:/etc/castline-egress:ro" \
     --entrypoint /bin/sh "$IMAGE" /etc/castline-egress/entrypoint.sh >/dev/null 2>&1; then
  fail "an unknown mode starts the proxy"
else
  pass "an unknown mode refuses to start"
fi

if [ "${1:-}" = "--mutants" ]; then
  mutants
else
  stage; run_checks enforce
  stage; run_checks log-only
fi

if [ "$failures" -gt 0 ]; then echo "$failures check(s) failed"; exit 1; fi
echo "all proxy checks passed"
