#!/usr/bin/env python3
# /// script
# dependencies = ["pyyaml"]
# ///
"""Static checks of the pod and network defences of spec 001 on the built dev manifests (AC-001.6, AC-001.14).

  bash scripts/uv-script.sh tests/static/check_manifests.py      (inside devbox: needs kustomize)

Builds overlays/dev/{castline-worker,castline-control,castline-egress} with kustomize and checks each defence. Every check
is paired with a mutant: the same manifests with that one defence removed must make the check fail, so a check that
can no longer see its defence is caught here (the cluster-side adversarial tests of install-e2e.yml try to break the
same defences in a running pod).
"""
import copy
import ipaddress
import subprocess
import sys
from pathlib import Path
from typing import Callable

import yaml

ROOT = Path(__file__).resolve().parents[2]
OVERLAYS = ROOT / "applications/castline/overlays/dev"
SQUID_IMAGE = "docker.io/ubuntu/squid:7.2-26.04_stable@sha256:ce85cbfd7261f87b3679b2972e65e275cbf32676219b3bd01ba4039f1fb6fd44"
WORKER_SECRETS = {"castline-claude", "castline-worker-auth"}
CONTROL_SECRETS = {"castline-settings", "castline-github-app", "castline-worker-auth", "castline-item-key", "castline-claude"}
# credentials a worker must never hold (AC-001.6): run store, notification, App key, item key, cluster
FORBIDDEN_WORKER_ENV = ("CPLAT_RUNS_REPO", "CASTLINE_NOTIFY", "SLACK_WEBHOOK_URL",
                        "CASTLINE_GITHUB_APP_PRIVATE_KEY", "CASTLINE_GITHUB_APP_ID", "CASTLINE_ITEM_KEY", "KUBECONFIG")
PRIVATE = [ipaddress.ip_network(n) for n in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "169.254.0.0/16",
                                             "127.0.0.0/8", "100.64.0.0/10")]

Docs = list[dict]


def build(name: str) -> Docs:
    out = subprocess.run(["kustomize", "build", str(OVERLAYS / name)], check=True, capture_output=True, text=True).stdout
    return [d for d in yaml.safe_load_all(out) if isinstance(d, dict)]


def find(docs: Docs, kind: str, name: str | None = None) -> dict | None:
    for d in docs:
        if d.get("kind") == kind and (name is None or d["metadata"]["name"] == name):
            return d
    return None


def pod(docs: Docs, name: str) -> dict:
    dep = find(docs, "Deployment", name)
    assert dep, f"no Deployment {name}"
    return dep["spec"]["template"]["spec"]


def default_sa(docs: Docs) -> dict:
    sa = find(docs, "ServiceAccount", "default")
    assert sa, "no default ServiceAccount in castline-egress"
    return sa


# ---- checks: each returns a list of problems -------------------------------------------------------------------------

def no_sa_token(name: str) -> Callable[[Docs], list[str]]:
    def check(docs: Docs) -> list[str]:
        p = pod(docs, name)
        sa_name = p.get("serviceAccountName", "default")
        if p.get("automountServiceAccountToken") is True:
            return [f"{name}: the pod mounts a service-account token"]
        if p.get("automountServiceAccountToken") is False:
            return []
        if sa_name != "default":
            return [f"{name}: uses ServiceAccount {sa_name}, not the token-less default"]
        if default_sa(docs).get("automountServiceAccountToken") is not False:
            return [f"{name}: the default ServiceAccount mounts a token (automountServiceAccountToken is not false)"]
        return []
    return check


def non_root(name: str) -> Callable[[Docs], list[str]]:
    def check(docs: Docs) -> list[str]:
        p = pod(docs, name)
        bad = []
        if p.get("securityContext", {}).get("runAsNonRoot") is not True:
            bad.append(f"{name}: pod runAsNonRoot is not true")
        for c in p["containers"]:
            sc = c.get("securityContext", {})
            if sc.get("runAsUser") in (None, 0):
                bad.append(f"{name}/{c['name']}: no numeric non-root runAsUser")
            if sc.get("allowPrivilegeEscalation") is not False:
                bad.append(f"{name}/{c['name']}: allowPrivilegeEscalation is not false")
            if sc.get("readOnlyRootFilesystem") is not True:
                bad.append(f"{name}/{c['name']}: the root filesystem is writable")
            if "ALL" not in sc.get("capabilities", {}).get("drop", []):
                bad.append(f"{name}/{c['name']}: capabilities are not dropped")
        return bad
    return check


def only_emptydir(name: str) -> Callable[[Docs], list[str]]:
    def check(docs: Docs) -> list[str]:
        p = pod(docs, name)
        bad = [f"{name}: volume {v['name']} is not an emptyDir (another pod could see it)"
               for v in p.get("volumes", []) if set(v) != {"name", "emptyDir"}]
        if p.get("hostNetwork") or p.get("hostPID") or p.get("hostIPC"):
            bad.append(f"{name}: shares a host namespace")
        return bad
    return check


def secrets_only(name: str, allowed: set[str]) -> Callable[[Docs], list[str]]:
    def check(docs: Docs) -> list[str]:
        bad = []
        for c in pod(docs, name)["containers"]:
            for ef in c.get("envFrom", []):
                ref = (ef.get("secretRef") or ef.get("configMapRef") or {}).get("name")
                if ref not in allowed:
                    bad.append(f"{name}: reads Secret {ref}, which it must not hold")
            for e in c.get("env", []):
                ref = ((e.get("valueFrom") or {}).get("secretKeyRef") or {}).get("name")
                if ref and ref not in allowed:
                    bad.append(f"{name}: env {e['name']} reads Secret {ref}")
        return bad
    return check


def worker_env_clean(docs: Docs) -> list[str]:
    names = {e["name"] for c in pod(docs, "castline-worker")["containers"] for e in c.get("env", [])}
    return [f"castline-worker: env {n} is a credential a worker must not hold" for n in sorted(names & set(FORBIDDEN_WORKER_ENV))]


def control_not_exposed(docs: Docs) -> list[str]:
    bad = [f"castline-control: {d['kind']} {d['metadata']['name']} exposes control"
           for d in docs if d.get("kind") in ("HTTPRoute", "Ingress", "Gateway")]
    svc = find(docs, "Service", "castline-control")
    if not svc or svc["spec"].get("type", "ClusterIP") != "ClusterIP":
        bad.append("castline-control: the Service is not ClusterIP")
    return bad


def item_key_written(docs: Docs) -> list[str]:
    """install.sh writes castline-item-key (CASTLINE_ITEM_KEY) once from random bytes and keeps it on a re-run."""
    script = find(docs, "InstallScript")
    text = script["text"] if script else ""
    if "apply_secret castline-item-key --from-file=CASTLINE_ITEM_KEY=" not in text \
            or 'get secret castline-item-key' not in text or "/dev/urandom" not in text:
        return ["install.sh: castline-item-key (CASTLINE_ITEM_KEY) is not written once from random bytes"]
    return []


def control_state_persists(docs: Docs) -> list[str]:
    """The dispatcher's state dir is on a PersistentVolumeClaim, so a replaced control pod keeps it (AC-001.5, AC-001.10)."""
    dep = find(docs, "Deployment", "castline-control")
    if not dep:
        return ["castline-control: no Deployment"]
    p = dep["spec"]["template"]["spec"]
    mounts = {m["mountPath"]: m["name"] for c in p["containers"] for m in c.get("volumeMounts", [])}
    vol = next((v for v in p.get("volumes", []) if v["name"] == mounts.get("/var/lib/castline")), None)
    claim = (vol or {}).get("persistentVolumeClaim", {}).get("claimName")
    bad = []
    if not claim or not find(docs, "PersistentVolumeClaim", claim):
        bad.append("castline-control: /var/lib/castline is not on a PersistentVolumeClaim of the package")
    if dep["spec"].get("strategy", {}).get("type") != "Recreate":
        bad.append("castline-control: strategy is not Recreate (two pods would share the ReadWriteOnce state)")
    if p.get("securityContext", {}).get("fsGroup") != 10001:
        bad.append("castline-control: fsGroup is not 10001 (uid 10001 cannot write its state)")
    return bad


def policy(docs: Docs, name: str) -> dict:
    np = find(docs, "NetworkPolicy", name)
    assert np, f"no NetworkPolicy {name}"
    return np


def rule_ports(rules: list[dict]) -> set[tuple[str, int]]:
    """(peer, port) pairs a list of rules allows; peer is app=<x>, dns, cidr:<cidr> or ANY."""
    out = set()
    for r in rules:
        peers = r.get("to", r.get("from"))
        ports = [p["port"] for p in r.get("ports", [])] or ["*"]
        if not peers:
            out |= {("ANY", p) for p in ports}
            continue
        for peer in peers:
            if "ipBlock" in peer:
                label = "cidr:" + peer["ipBlock"]["cidr"]
            elif peer.get("podSelector", {}).get("matchLabels", {}).get("k8s-app") == "kube-dns":
                label = "dns"
            elif "namespaceSelector" in peer and "podSelector" not in peer:
                label = "namespace"
            else:
                label = "app=" + str(peer.get("podSelector", {}).get("matchLabels", {}).get("app"))
            out |= {(label, p) for p in ports}
    return out


def default_deny(name: str, app: str) -> Callable[[Docs], list[str]]:
    def check(docs: Docs) -> list[str]:
        np = policy(docs, name)
        bad = []
        if np["spec"].get("podSelector", {}).get("matchLabels", {}).get("app") != app:
            bad.append(f"NetworkPolicy {name} does not select app={app}")
        if set(np["spec"].get("policyTypes", [])) != {"Ingress", "Egress"}:
            bad.append(f"NetworkPolicy {name} does not deny both ingress and egress by default")
        return bad
    return check


def worker_egress(docs: Docs) -> list[str]:
    got = rule_ports(policy(docs, "castline-worker")["spec"].get("egress", []))
    want = {("dns", 53), ("app=castline-egress", 3128), ("app=castline-control", 8080)}
    bad = [f"worker egress allows {p} beyond kube-dns, castline-egress:3128 and control:8080" for p in sorted(got - want, key=str)]
    bad += [f"worker egress lacks {p}" for p in sorted(want - got, key=str)]
    if policy(docs, "castline-worker")["spec"].get("ingress"):
        bad.append("worker ingress is not empty")
    return bad


def control_policy(docs: Docs) -> list[str]:
    spec = policy(docs, "castline-control")["spec"]
    got_e, got_i = rule_ports(spec.get("egress", [])), rule_ports(spec.get("ingress", []))
    want_e, want_i = {("dns", 53), ("app=castline-egress", 3129)}, {("app=castline-worker", 8080)}
    return ([f"control egress allows {p} beyond kube-dns and castline-egress:3129" for p in sorted(got_e - want_e, key=str)]
            + [f"control egress lacks {p}" for p in sorted(want_e - got_e, key=str)]
            + [f"control ingress allows {p} beyond worker pods on 8080" for p in sorted(got_i - want_i, key=str)]
            + [f"control ingress lacks {p}" for p in sorted(want_i - got_i, key=str)])


def proxy_policy(docs: Docs) -> list[str]:
    spec = policy(docs, "castline-egress")["spec"]
    bad = []
    got_i = rule_ports(spec.get("ingress", []))
    want_i = {("app=castline-worker", 3128), ("app=castline-control", 3129)}
    bad += [f"proxy ingress allows {p} beyond workers:3128 and control:3129" for p in sorted(got_i - want_i, key=str)]
    bad += [f"proxy ingress lacks {p}" for p in sorted(want_i - got_i, key=str)]
    for r in spec.get("egress", []):
        for peer in r.get("to", [{}]):
            if "ipBlock" not in peer:
                continue
            ports = {p["port"] for p in r.get("ports", [])}
            if ports != {443}:
                bad.append(f"proxy egress to {peer['ipBlock']['cidr']} allows ports {sorted(ports) or 'all'}, not only 443")
            except_ = [ipaddress.ip_network(c) for c in peer["ipBlock"].get("except", [])]
            for net in PRIVATE:
                if not any(net.subnet_of(e) for e in except_):
                    bad.append(f"proxy egress does not exclude {net}")
    return bad


def proxy_pinned(docs: Docs) -> list[str]:
    images = [c["image"] for c in pod(docs, "castline-egress")["containers"]]
    return [] if images == [SQUID_IMAGE] else [f"castline-egress image {images} is not the pinned {SQUID_IMAGE}"]


def proxy_mode(docs: Docs) -> list[str]:
    cms = [d for d in docs if d.get("kind") == "ConfigMap" and d["metadata"]["name"].startswith("castline-egress")]
    if len(cms) != 1:
        return ["castline-egress: expected one ConfigMap"]
    mode = cms[0]["data"].get("mode")
    return [] if mode in ("enforce", "log-only") else [f"castline-egress: mode {mode!r} is neither enforce nor log-only"]


# ---- mutants: (description, check, function that removes the defence) ------------------------------------------------

def mut_pod(name: str, fn: Callable[[dict], None]) -> Callable[[Docs], Docs]:
    def m(docs: Docs) -> Docs:
        docs = copy.deepcopy(docs)
        fn(pod(docs, name))
        return docs
    return m


def mut_doc(kind: str, name: str, fn: Callable[[dict], None]) -> Callable[[Docs], Docs]:
    def m(docs: Docs) -> Docs:
        docs = copy.deepcopy(docs)
        doc = find(docs, kind, name)
        assert doc, f"no {kind} {name}"
        fn(doc)
        return docs
    return m


def set_(d: dict, k: str, v) -> None:
    d[k] = v


def first_container(fn: Callable[[dict], None]) -> Callable[[dict], None]:
    return lambda p: fn(p["containers"][0])


def add_egress(np: dict, port: int) -> None:
    np["spec"]["egress"].append({"to": [{"ipBlock": {"cidr": "0.0.0.0/0"}}], "ports": [{"protocol": "TCP", "port": port}]})


def main() -> int:
    worker, control, egress = build("castline-worker"), build("castline-control"), build("castline-egress")
    control = control + [{"kind": "InstallScript", "metadata": {"name": "install.sh"}, "text": (ROOT / "install.sh").read_text()}]
    # the default ServiceAccount and the NetworkPolicies live in the egress package but apply to the whole namespace
    ns = egress
    W = lambda: worker + ns    # noqa: E731
    C = lambda: control + ns   # noqa: E731
    cases: list[tuple[str, Callable[[Docs], list[str]], Callable[[], Docs], Callable[[Docs], Docs]]] = [
        ("worker: no service-account token", no_sa_token("castline-worker"), W,
         mut_doc("ServiceAccount", "default", lambda sa: sa.pop("automountServiceAccountToken"))),
        ("worker: runs as non-root, read-only, no privilege escalation", non_root("castline-worker"), W,
         mut_pod("castline-worker", first_container(lambda c: c["securityContext"].pop("runAsUser")))),
        ("worker: only emptyDir volumes, no host namespaces", only_emptydir("castline-worker"), W,
         mut_pod("castline-worker", lambda p: p["volumes"].append({"name": "shared", "hostPath": {"path": "/srv"}}))),
        ("worker: only the Claude credential and the worker bearer", secrets_only("castline-worker", WORKER_SECRETS), W,
         mut_pod("castline-worker", first_container(lambda c: c["envFrom"].append({"secretRef": {"name": "castline-settings"}})))),
        ("worker: no run store, notification or App credential in env", worker_env_clean, W,
         mut_pod("castline-worker", first_container(lambda c: c["env"].append({"name": "CPLAT_RUNS_REPO", "value": "o/r"})))),
        ("control: no service-account token", no_sa_token("castline-control"), C,
         mut_pod("castline-control", lambda p: set_(p, "automountServiceAccountToken", True))),
        ("control: runs as non-root, read-only", non_root("castline-control"), C,
         mut_pod("castline-control", first_container(lambda c: set_(c["securityContext"], "readOnlyRootFilesystem", False)))),
        ("control: only its own Secrets", secrets_only("castline-control", CONTROL_SECRETS), C,
         mut_pod("castline-control", first_container(lambda c: c["envFrom"].append({"secretRef": {"name": "castline-unknown"}})))),
        ("control: not exposed outside the cluster (AC-001.14)", control_not_exposed, C,
         lambda d: d + [{"kind": "HTTPRoute", "metadata": {"name": "castline-control"}}]),
        ("control: install.sh writes castline-item-key once", item_key_written, C,
         mut_doc("InstallScript", "install.sh", lambda d: set_(d, "text", d["text"].replace("castline-item-key", "x")))),
        ("control: dispatcher state on a PersistentVolumeClaim, Recreate, fsGroup 10001", control_state_persists, C,
         mut_pod("castline-control", lambda p: [v.update({"emptyDir": {}}) or v.pop("persistentVolumeClaim")
                                                for v in p["volumes"] if "persistentVolumeClaim" in v])),
        ("worker NetworkPolicy: default deny", default_deny("castline-worker", "castline-worker"), W,
         mut_doc("NetworkPolicy", "castline-worker", lambda np: set_(np["spec"], "policyTypes", ["Ingress"]))),
        ("worker NetworkPolicy: egress only to kube-dns, proxy 3128, control 8080", worker_egress, W,
         mut_doc("NetworkPolicy", "castline-worker", lambda np: add_egress(np, 443))),
        ("control NetworkPolicy: default deny", default_deny("castline-control", "castline-control"), C,
         mut_doc("NetworkPolicy", "castline-control", lambda np: set_(np["spec"], "policyTypes", ["Egress"]))),
        ("control NetworkPolicy: egress kube-dns and proxy 3129, ingress workers on 8080", control_policy, C,
         mut_doc("NetworkPolicy", "castline-control", lambda np: np["spec"]["ingress"][0].pop("from"))),
        ("proxy NetworkPolicy: default deny", default_deny("castline-egress", "castline-egress"), lambda: egress,
         mut_doc("NetworkPolicy", "castline-egress", lambda np: set_(np["spec"], "policyTypes", ["Ingress"]))),
        ("proxy NetworkPolicy: 3128 workers, 3129 control, egress public 443 only", proxy_policy, lambda: egress,
         mut_doc("NetworkPolicy", "castline-egress", lambda np: np["spec"]["egress"][1]["to"][0]["ipBlock"].pop("except"))),
        ("proxy: runs as non-root, read-only", non_root("castline-egress"), lambda: egress,
         mut_pod("castline-egress", lambda p: p["securityContext"].pop("runAsNonRoot"))),
        ("proxy: only emptyDir and its ConfigMap", lambda d: only_emptydir("castline-egress")(
            [*(x for x in d if x.get("kind") != "Deployment"), _without_config(d)]), lambda: egress,
         mut_pod("castline-egress", lambda p: p["volumes"].append({"name": "host", "hostPath": {"path": "/"}}))),
        ("proxy: image pinned by digest (the overlay tag does not replace it)", proxy_pinned, lambda: egress,
         mut_pod("castline-egress", first_container(lambda c: set_(c, "image", "docker.io/ubuntu/squid:latest")))),
        ("proxy: mode is enforce or log-only", proxy_mode, lambda: egress,
         lambda d: [_set_mode(x, "allow-all") for x in copy.deepcopy(d)]),
    ]
    failures = 0
    for desc, check, docs, mutate in cases:
        problems = check(docs())
        if problems:
            failures += 1
            print(f"FAIL  {desc}")
            for p in problems:
                print(f"        {p}")
            continue
        if not check(mutate(docs())):
            failures += 1
            print(f"FAIL  {desc}: the check still passes with the defence removed")
            continue
        print(f"ok    {desc} (and its mutant is caught)")
    if failures:
        print(f"{failures} check(s) failed")
        return 1
    print("OK: every pod and network defence is in the manifests, and every check catches its mutant")
    return 0


def _without_config(docs: Docs) -> dict:
    """The proxy Deployment without its read-only ConfigMap volume (the one non-emptyDir volume it may have)."""
    dep = copy.deepcopy(find(docs, "Deployment", "castline-egress"))
    vols = dep["spec"]["template"]["spec"]["volumes"]
    dep["spec"]["template"]["spec"]["volumes"] = [v for v in vols if not (v["name"] == "config" and "configMap" in v)]
    return dep


def _set_mode(doc: dict, mode: str) -> dict:
    if doc.get("kind") == "ConfigMap" and doc["metadata"]["name"].startswith("castline-egress"):
        doc["data"]["mode"] = mode
    return doc


if __name__ == "__main__":
    sys.exit(main())
