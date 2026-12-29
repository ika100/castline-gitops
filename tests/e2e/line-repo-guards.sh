#!/usr/bin/env bash
# The line repo's own guards that the threat model relies on (AC-001.7), from what GitHub shows any reader: main is
# protected and requires the CI check `test`, and CODEOWNERS gives the owner the CI files (/.github/), so a unit can
# never change them alone. That the protection also requires the code owner's review needs Administration: read,
# which no e2e token has; the install check's "branch protection on main" row covers it with the App's token.
#   bash tests/e2e/line-repo-guards.sh <owner/line repo> <owner login>
set -euo pipefail
REPO=$1 OWNER=$2
failures=0
check() { if [ "$1" = 0 ]; then echo "ok    $2"; else echo "FAIL  $2"; failures=$((failures + 1)); fi; }
# GITHUB_TOKEN (the workflow's own, read-only) only lifts the rate limit: shared CI runners are often over the anonymous one
auth=()
if [ -n "${GITHUB_TOKEN:-}" ]; then auth=(-H "Authorization: Bearer $GITHUB_TOKEN"); fi
branch=$(curl -fsSL --retry 3 ${auth[@]+"${auth[@]}"} "https://api.github.com/repos/$REPO/branches/main")
read -r protected checks < <(python3 -c '
import json, sys
d = json.load(sys.stdin)
p = d.get("protection") or {}
print(str(d.get("protected")).lower(), ",".join((p.get("required_status_checks") or {}).get("contexts") or []) or "-")
' <<<"$branch")
check "$([ "$protected" = true ] && echo 0 || echo 1)" "main of $REPO is protected"
check "$(grep -qw test <<<"${checks//,/ }" && echo 0 || echo 1)" "main of $REPO requires the CI check test (got $checks)"
owners=$(curl -fsSL --retry 3 "https://raw.githubusercontent.com/$REPO/main/.github/CODEOWNERS" || true)
check "$(grep -Eq "^/?\.github/?[[:space:]]+.*@$OWNER([[:space:]]|$)" <<<"$owners" && echo 0 || echo 1)" \
  "CODEOWNERS of $REPO gives /.github/ to @$OWNER"
if [ "$failures" -gt 0 ]; then exit 1; fi
echo "OK: the line repo's protection and CODEOWNERS are in place"
