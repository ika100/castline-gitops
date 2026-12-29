#!/usr/bin/env bash
# CI only: keeps GitHub reachable from the install VM once k3s runs. Some GitHub-hosted runners answer api.github.com with
# 127.0.0.2, where a proxy of GitHub's listens on port 443 (actions/runner-images#15583). k3s's host port 443 (Traefik)
# takes connections to every address of the machine, 127.0.0.2 too, so `curl` and `gh` in later steps met Traefik's
# certificate instead (three failed runs on 2026-12-29). This rule leaves 127.0.0.2 to the proxy; nothing of Castline
# uses that address, and the pods resolve names without it.
# Run as root after the install. Usage: runner-proxy.sh
set -eu
PROXY=127.0.0.2
rules=0
for ipt in iptables-nft iptables-legacy iptables; do   # whichever of them k3s wrote its host port rules with
  command -v "$ipt" >/dev/null 2>&1 || continue
  case "$("$ipt" -t nat -S OUTPUT 2>/dev/null)" in *CNI-HOSTPORT-DNAT*) ;; *) continue ;; esac
  "$ipt" -t nat -C OUTPUT -d "$PROXY/32" -j ACCEPT 2>/dev/null || "$ipt" -t nat -I OUTPUT 1 -d "$PROXY/32" -j ACCEPT
  rules=$((rules + 1))
done
[ "$rules" -gt 0 ] || { echo "FAIL  found no host port rules of k3s, so $PROXY could not be left to the runner's proxy"; exit 1; }
echo "ok    $PROXY is left to the runner's proxy (api.github.com is $(getent ahosts api.github.com 2>/dev/null | awk '{print $1}' | sort -u | tr '\n' ' ')here)"
