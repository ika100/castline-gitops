#!/usr/bin/env bash
# The `castline` host command on the install VM (AC-001.16, AC-001.14). Run as root.
#   strict (once the castline-control image ships castline-ctl): an answer for an item that waits for no answer prints
#   control's not_waiting message and exits 2. Until then only the command's own behaviour is checked.
set -euo pipefail
STRICT=${1:-}
failures=0
check() { if [ "$1" = 0 ]; then echo "ok    $2"; else echo "FAIL  $2"; failures=$((failures + 1)); fi; }
holds() { if "$@"; then echo 0; else echo 1; fi; }

check "$(holds [ -x /usr/local/bin/castline ])" "install.sh installed /usr/local/bin/castline"
rc=0; out=$(env -u GH_TOKEN SUDO_USER=nobody castline status 2>&1) || rc=$?
if [ "$rc" = 2 ] && grep -q "no GitHub sign-in found" <<<"$out"; then check 0 "without a GitHub sign-in it refuses with exit 2 (got $rc: $out)"; else check 1 "without a GitHub sign-in it refuses with exit 2 (got $rc: $out)"; fi
rc=0; castline answer >/dev/null 2>&1 || rc=$?
check "$(holds [ "$rc" = 2 ])" "answer without item and text is a usage error (exit 2, got $rc)"
rc=0; out=$(GH_TOKEN=fake castline answer owner/repo#1 "$(head -c 4001 /dev/zero | tr '\0' a)" 2>&1) || rc=$?
if [ "$rc" = 2 ] && grep -q "longer than 4000" <<<"$out"; then check 0 "an answer over 4000 characters is refused before it reaches control"; else check 1 "an answer over 4000 characters is refused before it reaches control"; fi
if [ "$STRICT" = --strict ]; then
  [ -n "${CASTLINE_E2E_OWNER_TOKEN:-}" ] || { echo "FAIL  strict needs the secret CASTLINE_E2E_OWNER_TOKEN (an admin's token, metadata read on the system repo)"; exit 1; }
  [ -n "${CASTLINE_E2E_IDLE_ITEM:-}" ] || { echo "FAIL  strict needs the variable CASTLINE_E2E_IDLE_ITEM (owner/repo#n of the e2e line repo)"; exit 1; }
  rc=0; out=$(GH_TOKEN="$CASTLINE_E2E_OWNER_TOKEN" castline answer "$CASTLINE_E2E_IDLE_ITEM" "an answer" 2>&1) || rc=$?
  if [ "$rc" = 2 ] && grep -q "waits for no answer" <<<"$out"; then check 0 "an answer for an item that waits for none prints not_waiting and exits 2 ($rc: $out)"; else check 1 "an answer for an item that waits for none prints not_waiting and exits 2 ($rc: $out)"; fi
else
  echo "PENDING  answer for an item that waits for no answer (needs castline-ctl in the castline-control image)"
fi
if [ "$failures" -gt 0 ]; then exit 1; fi
echo "OK: host command"
