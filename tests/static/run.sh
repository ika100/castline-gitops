#!/usr/bin/env bash
# Static tests of spec 001 that need no cluster (the `ci-extra` recipe; CI job ci-extra, required on main):
#   ShellCheck of the installer, the host command and the test scripts; the README privacy list against the proxy
#   allowlists; the pod and network defences in the built manifests, each with its mutant; install.sh's validation.
set -euo pipefail
cd "$(dirname "$0")/../.."

echo "== shellcheck"
shellcheck -s sh install.sh bin/castline
shellcheck -s bash tests/static/*.sh tests/egress/*.sh tests/e2e/*.sh tests/env/*.sh scripts/worker-logs.sh scripts/env-setup.sh scripts/drill.sh
echo "OK: shellcheck"

echo "== README privacy list = proxy allowlists"
python3 tests/static/check_privacy_list.py

echo "== pod and network defences"
bash scripts/uv-script.sh --quiet tests/static/check_manifests.py

echo "== an installed server gets the dev environment only"
while read -r f; do
  case "$f" in
    operators/root.yaml|bootstrap/environments/castline-dev.yaml|applications/castline/applicationset-dev.yaml) [ -f "$f" ] || { echo "FAIL  install.sh reads $f, which does not exist"; exit 1; } ;;
    *) echo "FAIL  install.sh applies $f, which may bring staging or prod to an installed server"; exit 1 ;;
  esac
done < <(grep -o 'raw/[a-z/.-]*[.]yaml' install.sh | cut -d/ -f2-)
if grep -E 'castline-(staging|prod)' applications/castline/applicationset-dev.yaml bootstrap/environments/castline-dev.yaml; then echo "FAIL  the dev files name another environment"; exit 1; fi
echo "OK: dev only"

echo "== install.sh validation"
bash tests/static/test-install-validation.sh
