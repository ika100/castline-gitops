#!/usr/bin/env bash
# The egress record (AC-001.11): every destination the proxy let through is on the README privacy list. Run as root on
# the install VM after the other e2e steps (which make the connections it checks).
set -euo pipefail
cd "$(dirname "$0")/../.."
k3s kubectl -n castline-dev logs deploy/castline-egress --tail=-1 | python3 tests/e2e/check_egress_record.py
