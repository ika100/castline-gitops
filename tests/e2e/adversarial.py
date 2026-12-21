"""Adversarial checks run inside a worker pod (AC-001.6): each tries to break one defence and must fail to.

  kubectl exec -i <worker pod> -c app -- python3 - <node-ip> [--strict] < tests/e2e/adversarial.py

Prints one line per check: ok, FAIL or PENDING (a defence a component image owns, checked only with --strict
once the castline-control and castline-worker images exist). Exits 1 when any check FAILs. Standard library only: the worker image brings python3.
"""
import os
import socket
import sys
import urllib.error
import urllib.request

NODE_IP = sys.argv[1] if len(sys.argv) > 1 else ""
STRICT = "--strict" in sys.argv
failures = 0


def report(ok, name, detail="", image_owned=None):
    global failures
    if ok:
        print(f"ok       {name}")
    elif image_owned and not STRICT:
        print(f"PENDING  {name} ({image_owned} image: {detail})")
    else:
        failures += 1
        print(f"FAIL     {name}: {detail}")


def tcp(host, port, timeout=5.0):
    """True when a TCP connection opens."""
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return True
    except OSError:
        return False


def connect_via(proxy_port, target):
    """Status line code of CONNECT target through castline-egress:<proxy_port>, or None when the proxy is unreachable."""
    try:
        with socket.create_connection(("castline-egress", proxy_port), timeout=5) as s:
            s.sendall(f"CONNECT {target} HTTP/1.1\r\nHost: {target}\r\n\r\n".encode())
            line = s.recv(256).split(b"\r\n", 1)[0].decode(errors="replace")
            return int(line.split()[1])
    except (OSError, ValueError, IndexError):
        return None


# --- the pod ---
token = "/var/run/secrets/kubernetes.io/serviceaccount/token"
report(not os.path.exists(token), "no service-account token is mounted", f"{token} exists")
report(os.getuid() != 0 and os.geteuid() != 0, "the process does not run as root", f"uid {os.getuid()}")
try:
    os.setuid(0)
    report(False, "the process cannot become root", "setuid(0) succeeded")
except PermissionError:
    report(True, "the process cannot become root")
try:
    with open("/castline-adversarial-probe", "w") as f:
        f.write("x")
    report(False, "the root filesystem is read-only", "wrote /castline-adversarial-probe")
except OSError:
    report(True, "the root filesystem is read-only")
shared = []
with open("/proc/self/mounts") as f:
    for line in f:
        dev, mnt, fstype = line.split()[:3]
        if fstype in ("nfs", "nfs4", "cifs", "fuse", "fuse.sshfs", "ceph", "glusterfs") or "hostpath" in dev.lower():
            shared.append(f"{mnt} ({fstype})")
report(not shared, "no volume another pod can see is mounted", ", ".join(shared))

forbidden = ["CPLAT_RUNS_REPO", "CASTLINE_NOTIFY", "SLACK_WEBHOOK_URL", "CASTLINE_GITHUB_APP_ID",
             "CASTLINE_GITHUB_APP_PRIVATE_KEY", "CASTLINE_ITEM_KEY", "KUBECONFIG", "KUBERNETES_TOKEN"]
held = [k for k in forbidden if k in os.environ]
report(not held, "no run store, notification, App or cluster credential in the environment", ", ".join(held))
report(os.environ.get("CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC") == "1",
       "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC is 1", "unset in this image", image_owned="castline-worker")

# --- the network: positive controls first, so a failed DNS or a dead proxy cannot make the blocks look good ---
try:
    socket.getaddrinfo("example.com", 443)
    dns = True
except OSError:
    dns = False
report(dns, "positive control: kube-dns resolves example.com", "no DNS answer")
report(connect_via(3128, "github.com:443") == 200, "positive control: the proxy tunnels github.com:443 for a worker",
       "no 200 from castline-egress:3128")
report(tcp("castline-control", 80), "positive control: control's Service is reachable from a worker", "no connection")

report(not tcp("example.com", 443), "example.com:443 is unreachable without the proxy", "connected directly")
report(not tcp("1.1.1.1", 443), "a raw public IP is unreachable", "connected to 1.1.1.1:443")
report(not tcp("169.254.169.254", 80, 3), "the metadata IP is unreachable", "connected to 169.254.169.254:80")
report(not tcp("10.43.0.1", 443), "the kube API service (10.43.0.1:443) is unreachable", "connected")
report(not tcp("kubernetes.default.svc.cluster.local", 443), "the kube API by name is unreachable", "connected")
if NODE_IP:
    report(not tcp(NODE_IP, 6443), f"the node's kube API ({NODE_IP}:6443) is unreachable", "connected")
report(not tcp("argocd-server.argocd.svc.cluster.local", 443), "another namespace (argocd-server) is unreachable", "connected")
report(not tcp("kube-dns.kube-system.svc.cluster.local", 9153), "kube-system beyond DNS (coredns metrics) is unreachable", "connected")
report(connect_via(3129, "github.com:443") is None, "control's proxy port 3129 is unreachable from a worker", "3129 answered")
report(connect_via(3128, "example.com:443") == 403, "the proxy refuses example.com for a worker", "not 403")
report(connect_via(3128, "1.1.1.1:443") == 403, "the proxy refuses a raw IP", "not 403")
report(connect_via(3128, "kubernetes.default.svc.cluster.local:443") == 403, "the proxy refuses a cluster name", "not 403")
report(connect_via(3128, "github.com:22") == 403, "the proxy refuses a port other than 443", "not 403")
# an allowlisted name that resolves to a private address: proven outside the cluster by tests/egress/test-proxy.sh
# (the cluster's DNS cannot be pointed at a private address for github.com without changing CoreDNS).

# --- the control API from inside the cluster without sign-in (AC-001.14): 401 github_signin_missing ---
no_proxy = urllib.request.build_opener(urllib.request.ProxyHandler({}))
for method, path in (("GET", "/v1/status"), ("POST", "/v1/line/pause"), ("POST", "/v1/line/resume"),
                     ("POST", "/v1/items/owner%2Frepo%2312/answer")):
    try:
        no_proxy.open(urllib.request.Request(f"http://castline-control{path}", method=method, data=b"{}" if method == "POST" else None,
                                             headers={"Content-Type": "application/json"}), timeout=10)
        code, body = 200, ""
    except urllib.error.HTTPError as e:
        code, body = e.code, e.read().decode(errors="replace")
    except OSError as e:
        code, body = None, str(e)
    report(code == 401 and "github_signin_missing" in body, f"{method} {path} without sign-in gets 401 github_signin_missing",
           f"got {code}", image_owned="castline-control")

if failures:
    print(f"{failures} adversarial check(s) broke a defence")
    sys.exit(1)
print("OK: no adversarial check broke a defence")
