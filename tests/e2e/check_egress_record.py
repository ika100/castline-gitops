#!/usr/bin/env python3
"""Reads castline-egress JSON access-log lines on stdin; fails when a tunnelled destination is not on the README
privacy list of its listener (3128: Workers, 3129: Control). Refused connections did not leave the server."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "static"))
from check_privacy_list import ROOT, readme_lists  # noqa: E402

lists = readme_lists((ROOT / "README.md").read_text())
allowed = {"3128": set(lists.get("workers", [])), "3129": set(lists.get("control", []))}
who = {"3128": "workers", "3129": "control"}
seen, bad = set(), 0
for line in sys.stdin:
    line = line.strip()
    if not line.startswith("{"):
        continue
    rec = json.loads(line)
    if rec.get("status") != 200 or rec.get("method") != "CONNECT":
        continue
    seen.add((rec["listener"], rec["host"]))
for listener, host in sorted(seen):
    if host not in allowed.get(listener, set()):
        print(f"FAIL: {who.get(listener, listener)} reached {host}, which is not on the README privacy list")
        bad += 1
if not seen:
    print("FAIL: the proxy log holds no tunnelled connection (the record is empty)")
    sys.exit(1)
for listener, host in sorted(seen):
    print(f"ok    {who.get(listener, listener)} -> {host}")
sys.exit(1 if bad else 0)
