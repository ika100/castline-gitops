#!/usr/bin/env bash
# CI only: k3s on a GitHub-hosted runner takes Argo CD's Redis image from mirror.gcr.io first. public.ecr.aws limits
# anonymous downloads per address and the runners share theirs: on 2026-12-31 two installs in a row failed with
# `toomanyrequests: Data limit exceeded`. The mirror serves the same official image; when it fails, containerd falls back
# to public.ecr.aws. install.sh does not do this on an owner's machine. Run as root, before k3s starts for the first time.
set -euo pipefail
command -v k3s >/dev/null 2>&1 && { echo "FAIL  k3s is already installed: the mirror would not take effect"; exit 1; }
install -d -m 0755 /etc/rancher/k3s
cat > /etc/rancher/k3s/registries.yaml <<'YAML'
mirrors:
  public.ecr.aws:
    endpoint:
      - "https://mirror.gcr.io"
    rewrite:
      "^docker/library/(.*)": "library/$1"
YAML
echo "ok    public.ecr.aws/docker/library is read from mirror.gcr.io first"
