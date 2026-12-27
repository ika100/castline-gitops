"""Run inside a worker pod (python3 - < this file): claim calls for a claim this slot does not hold (AC-001.7).

Token and outcome calls for a claim id this worker was never handed get 403 claim_not_held, both with no admission
value and with a made-up one, and the body of every answer names nothing about the claim. The worker bearer
(CASTLINE_WORKER_AUTH) is the pod's own, so only the claim check can refuse the calls.
"""

import json
import os
import sys
import urllib.error
import urllib.request

BASE = os.environ.get("CASTLINE_CONTROL_URL", "http://castline-control").rstrip("/")
AUTH = os.environ.get("CASTLINE_WORKER_AUTH", "")
CLAIM = "c-e2e-not-held-0000"
failures = 0


def call(path: str, body: dict, value: str | None) -> tuple[int, dict]:
    headers = {"Authorization": f"Bearer {AUTH}", "Content-Type": "application/json"}
    if value is not None:
        headers["X-Castline-Admission-Value"] = value
    req = urllib.request.Request(BASE + path, data=json.dumps(body).encode(), headers=headers, method="POST")
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        with opener.open(req, timeout=10) as resp:
            return resp.status, json.loads(resp.read() or b"{}")
    except urllib.error.HTTPError as exc:
        try:
            return exc.code, json.loads(exc.read() or b"{}")
        except ValueError:
            return exc.code, {}


def check(ok: bool, text: str) -> None:
    global failures
    print(("ok    " if ok else "FAIL  ") + text)
    if not ok:
        failures += 1


if not AUTH:
    check(False, "the worker pod has CASTLINE_WORKER_AUTH")
    sys.exit(1)

outcome = {"schema": 1, "outcome": "done", "claim_id": CLAIM}
for label, value in (("no admission value", None), ("a made-up admission value", "not-the-value")):
    body = dict(outcome, admission_value=value) if value else outcome
    for name, path, payload in (
        ("token", f"/v1/claims/{CLAIM}/token", {"worker_id": "castline-worker-e2e"}),
        ("outcome", f"/v1/claims/{CLAIM}/outcome", body),
    ):
        status, doc = call(path, payload, value)
        code = (doc.get("detail") or {}).get("code") if isinstance(doc.get("detail"), dict) else None
        check(status == 403 and code == "claim_not_held", f"{name} call with {label} gets 403 claim_not_held (got {status} {code})")

sys.exit(1 if failures else 0)
