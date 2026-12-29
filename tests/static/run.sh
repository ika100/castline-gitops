#!/usr/bin/env bash
# Static tests of spec 001 that need no cluster (the `ci-extra` recipe; CI job ci-extra, required on main):
#   ShellCheck of the installer, the host command and the test scripts; the README privacy list against the proxy
#   allowlists; the pod and network defences in the built manifests, each with its mutant; install.sh's validation.
set -euo pipefail
cd "$(dirname "$0")/../.."

echo "== shellcheck"
shellcheck -s sh install.sh bin/castline
shellcheck -s bash tests/static/*.sh tests/egress/*.sh tests/e2e/*.sh scripts/worker-logs.sh
echo "OK: shellcheck"

echo "== README privacy list = proxy allowlists"
python3 tests/static/check_privacy_list.py

echo "== pod and network defences"
bash scripts/uv-script.sh --quiet tests/static/check_manifests.py

echo "== install.sh validation"
bash tests/static/test-install-validation.sh
