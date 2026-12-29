#!/usr/bin/env bash
# Read-only: how much room the cluster of KUBE_CONTEXT has, and how each Castline environment there signs in to Claude
# (the kind only, never a credential). Usage: KUBE_CONTEXT=<context> devbox run cluster-room
set -euo pipefail
[ -n "${KUBE_CONTEXT:-}" ] || { echo "cluster-room: name the cluster: KUBE_CONTEXT=<context> devbox run cluster-room" >&2; exit 2; }
kc() { kubectl --context "$KUBE_CONTEXT" --request-timeout=30s "$@"; }
for node in $(kc get nodes -o jsonpath='{.items[*].metadata.name}'); do
  kc get --raw "/api/v1/nodes/$node/proxy/stats/summary" | python3 -I -c '
import json, sys
doc = json.load(sys.stdin)
n = doc["node"]
g = lambda b: f"{b / 2**30:.1f} GiB"
fs, img, mem = n["fs"], n.get("runtime", {}).get("imageFs") or n["fs"], n["memory"]
print("node " + n["nodeName"])
print("  disk (pods):   " + g(fs["availableBytes"]) + " free of " + g(fs["capacityBytes"]))
print("  disk (images): " + g(img["availableBytes"]) + " free of " + g(img["capacityBytes"]))
print("  memory:        " + g(mem["availableBytes"]) + " free, " + g(mem["workingSetBytes"]) + " in use")
print("  images take " + g(img.get("usedBytes", 0)) + "; the largest pods and volumes on the disk:")
use, shared = [], set()
for pod in doc.get("pods", []):
    ref = pod["podRef"]["namespace"] + "/" + pod["podRef"]["name"]
    use.append((pod.get("ephemeral-storage", {}).get("usedBytes", 0), "pod    " + ref))
    for v in pod.get("volume", []):
        if not v.get("pvcRef"):
            continue
        name = v["pvcRef"]["namespace"] + "/" + v["pvcRef"]["name"]
        if v.get("capacityBytes") == fs["capacityBytes"]:  # a folder on the disk of the node: it reports the whole disk
            shared.add(name)
        else:
            use.append((v.get("usedBytes", 0), "volume " + name))
for size, name in sorted(set(use), reverse=True)[:5]:
    print("    " + g(size).rjust(9) + "  " + name)
if shared:
    print("  volumes in folders of the node, size not known here: " + ", ".join(sorted(shared)))
'
  kc get node "$node" -o jsonpath='{"  cpu:           "}{.status.allocatable.cpu}{" cores, architecture "}{.status.nodeInfo.architecture}{", "}{.status.nodeInfo.kubeletVersion}{"\n"}'
done
for env in dev staging prod; do
  kind=$(kc -n "castline-$env" get secret castline-claude -o jsonpath='{.data.CASTLINE_CLAUDE_AUTH}' 2>/dev/null | base64 -d || true)
  [ -z "$kind" ] || echo "castline-$env signs in to Claude with: $kind"
done
