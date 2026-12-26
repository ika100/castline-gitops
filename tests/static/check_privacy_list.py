#!/usr/bin/env python3
"""The README privacy list and the egress proxy's allowlists must name the same hosts (AC-001.11, A12).

  python3 tests/static/check_privacy_list.py

README.md has a section "## Privacy: what leaves the server" with the subsections "### Workers" and "### Control"; each
bullet there names one host in backticks. They must equal applications/castline/external/castline-egress/allowlist/
worker.txt and control.txt (one host per line, # comments). Exit 1 with every difference when they do not.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ALLOW = ROOT / "applications/castline/external/castline-egress/allowlist"
HOST = re.compile(r"^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$")


def allowlist(name: str) -> list[str]:
    hosts = [ln.strip() for ln in (ALLOW / name).read_text().splitlines()]
    return [h for h in hosts if h and not h.startswith("#")]


def readme_lists(text: str) -> dict[str, list[str]]:
    section = re.search(r"^## Privacy: what leaves the server\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    if not section:
        raise SystemExit("FAIL: README.md has no '## Privacy: what leaves the server' section")
    out: dict[str, list[str]] = {}
    current = None
    for line in section.group(1).splitlines():
        head = re.match(r"^### (Workers|Control)\b", line)
        if head:
            current = head.group(1).lower()
            out[current] = []
        elif line.startswith("### "):
            current = None
        elif current and re.match(r"^\s*[-*] ", line):
            m = re.match(r"^\s*[-*] `([^`]+)`", line)
            if not m:
                raise SystemExit(f"FAIL: README.md privacy list: a bullet must start with the host in backticks: {line!r}")
            out[current].append(m.group(1))
    return out


def main() -> int:
    lists = readme_lists((ROOT / "README.md").read_text())
    bad = 0
    for who, fname in (("workers", "worker.txt"), ("control", "control.txt")):
        proxy = allowlist(fname)
        readme = lists.get(who)
        if readme is None:
            print(f"FAIL: README.md privacy list has no '### {who.capitalize()}' subsection")
            bad += 1
            continue
        for h in proxy + readme:
            if not HOST.match(h):
                print(f"FAIL: '{h}' is not a plain host name")
                bad += 1
        for dup in sorted({h for h in proxy if proxy.count(h) > 1} | {h for h in readme if readme.count(h) > 1}):
            print(f"FAIL: {who}: '{dup}' is listed twice")
            bad += 1
        for h in sorted(set(proxy) - set(readme)):
            print(f"FAIL: {who}: '{h}' is on the proxy allowlist ({fname}) but not in the README privacy list")
            bad += 1
        for h in sorted(set(readme) - set(proxy)):
            print(f"FAIL: {who}: '{h}' is in the README privacy list but not on the proxy allowlist ({fname})")
            bad += 1
    if bad:
        return 1
    print(f"OK: README privacy list matches the proxy allowlists ({len(allowlist('worker.txt'))} worker, "
          f"{len(allowlist('control.txt'))} control hosts)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
