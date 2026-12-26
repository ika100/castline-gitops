#!/usr/bin/env bash
# install.sh validates every setting before it installs anything (AC-001.15, AC-001.2). Runs the installer with broken
# settings and asserts its exit code, every fix line and that it never reached an install step. Needs no root: the
# "not root" problem is simply one more line in the output. Runs in ci-extra and in install-e2e.yml (as root there).
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
printf 'fake-claude-credential\n' > "$T/claude"
printf -- '-----BEGIN %s-----\nZmFrZQ==\n-----END %s-----\n' "PRIVATE KEY" "PRIVATE KEY" > "$T/app.pem"
printf 'SLACK_WEBHOOK_URL=https://hooks.slack.com/services/fake\n' > "$T/slack.env"

failures=0
# run <name> <expected exit> <expected line...> -- <install.sh args...>
run() {
  local name=$1 want_rc=$2; shift 2
  local expects=()
  while [ "$1" != "--" ]; do expects+=("$1"); shift; done
  shift
  local out rc=0
  out=$(sh "$ROOT/install.sh" "$@" 2>&1) || rc=$?
  local ok=1
  [ "$rc" = "$want_rc" ] || { echo "FAIL  $name: exit $rc, want $want_rc"; ok=0; }
  for e in "${expects[@]}"; do
    grep -qF -- "$e" <<<"$out" || { echo "FAIL  $name: missing line: $e"; ok=0; }
  done
  if grep -qiE 'installing k3s|installing Argo|writing the Secrets' <<<"$out"; then
    echo "FAIL  $name: it started installing"; ok=0
  fi
  if [ "$ok" = 1 ]; then echo "ok    $name"; else failures=$((failures + 1)); printf '%s\n' "$out" | sed 's/^/        /'; fi
}

# shellcheck disable=SC2054  # the commas belong to --repos
good=(--daily-budget-usd 30 --claude-auth subscription --claude-credential-file "$T/claude"
      --github-app-id 12345 --github-app-key-file "$T/app.pem" --system-repo ika100/castline-gitops
      --runs-repo ika100/castline-runs --repos ika100/castline-control,ika100/castline-worker
      --notify github)
without() {  # without <flag>: the good settings minus one flag and its value
  local skip=$1 i=0; WITHOUT=()
  while [ $i -lt ${#good[@]} ]; do
    if [ "${good[$i]}" = "$skip" ]; then i=$((i + 2)); continue; fi
    WITHOUT+=("${good[$i]}"); i=$((i + 1))
  done
}

run "no settings at all: every missing setting in one run" 1 \
  "the daily budget setting is missing (there is no default)" "fix: add --daily-budget-usd" \
  "the run store setting is missing" "the Claude auth mode is missing" \
  "the GitHub App id is missing" "the line repos are missing" "the notification channel is missing" \
  "nothing was installed." --
without --daily-budget-usd
run "no budget (AC-001.15)" 1 "the daily budget setting is missing (there is no default)" \
  "fix: add --daily-budget-usd <USD per day>, for example --daily-budget-usd 30" "nothing was installed." -- "${WITHOUT[@]}"
run "budget 0" 1 "the daily budget '0' is not a positive amount in USD" -- "${good[@]}" --daily-budget-usd 0
run "budget not a number" 1 "the daily budget 'lots' is not a positive amount in USD" -- "${good[@]}" --daily-budget-usd lots
without --runs-repo
run "no run store (AC-001.2)" 1 "the run store setting is missing (there is no default)" \
  "fix: create a private repo (gh repo create <owner/repo> --private)" -- "${WITHOUT[@]}"
run "run store is the system repo" 1 "the run store 'ika100/castline-gitops' is the system repo" -- "${good[@]}" --runs-repo ika100/castline-gitops
run "run store is a line repo" 1 "the run store 'ika100/castline-worker' is also a line repo" -- "${good[@]}" --runs-repo ika100/castline-worker
run "--state-repo is gone" 1 "unknown argument '--state-repo'" -- "${good[@]}" --state-repo ika100/x
run "unknown Claude auth mode" 1 "the Claude auth mode 'password' is unknown" -- "${good[@]}" --claude-auth password
run "missing credential file" 1 "the Claude credential file '$T/none' cannot be read or is empty" -- "${good[@]}" --claude-credential-file "$T/none"
run "App key is not a PEM key" 1 "holds no PEM private key" -- "${good[@]}" --github-app-key-file "$T/claude"
run "email notifications" 1 "--notify email is not supported in M1" -- "${good[@]}" --notify email
run "slack without webhook" 1 "--notify slack needs the webhook" -- "${good[@]}" --notify slack
run "unknown argument" 1 "unknown argument '--yes'" -- "${good[@]}" --yes
run "--flag=value form is read" 1 "the daily budget '-1' is not a positive amount" -- "${good[@]}" --daily-budget-usd=-1

if [ "$(id -u)" != 0 ]; then
  run "good settings, not root: refused before installing" 1 "the installer is not running as root" -- "${good[@]}"
  run "slack with webhook, not root: refused before installing" 1 "the installer is not running as root" -- "${good[@]}" --notify slack --notify-file "$T/slack.env"
fi

if [ "$failures" -gt 0 ]; then echo "$failures install validation test(s) failed"; exit 1; fi
echo "OK: install.sh refuses every broken setting before installing anything"
