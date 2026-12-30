# Castline M1 threat model

Spec 001 (M1: one owner's server), AC-001.7 and AC-001.6. This is the model the tests check; each defence names the
test that tries to break it. "Pending" marks a test that is written into `install-e2e.yml` but can only run once the
sdlc-foundry release with specs 262 to 265 and the castline-control and castline-worker images exist.

## What runs where

One k3s machine, namespace `castline-dev`:

- **control** (castline-control): the sdlc-foundry dispatcher and Castline's guard around it. It holds the GitHub App
  key, the run store setting, the admission key and the notification channel. The dispatcher's own state (claims,
  leases, today's cost ledger, pause, holds) sits on control's PersistentVolumeClaim, so a replaced control pod keeps
  it; issue text comes again from the frozen issue-text comments on GitHub, run records from the run store. ClusterIP only; its NetworkPolicy lets in
  only worker pods on 8080 and lets out only DNS and the proxy's port 3129.
- **2 workers** (castline-worker): each builds one claimed unit per container life with Claude Code. They hold only
  the Claude credential, the worker bearer and, while building, one unit token. Their NetworkPolicy lets out only DNS,
  the proxy's port 3128 and control on 8080, and lets nothing in.
- **castline-egress**: the Squid proxy. CONNECT to port 443 of allowlisted hosts only, one list per port (3128 workers,
  3129 control), private, link-local and cluster ranges and raw IPs refused, one JSON log line per connection. Its
  NetworkPolicy lets it reach only DNS and public addresses on 443.

Install-time Secrets (`install.sh`, never in git): `castline-settings` (daily budget on an API-key install, line repos, run store, notification
channel; control only), `castline-github-app` (control only), `castline-claude` (workers and control),
`castline-worker-auth` (control and workers), plus `castline-item-key`, written once by install.sh from random bytes and kept on a re-run (control only).

## The attackers

1. **Hostile issue text.** Anyone can open an issue on a public line repo. Its text reaches a worker's model as the
   unit's task, so it can try to steer Claude Code: run commands, read the environment, exfiltrate, push to main,
   change CI, touch other repos or the cluster.
2. **A stolen worker token.** A unit token, the worker bearer or the Claude credential leaks from a worker (through
   hostile text, a malicious dependency, a log).
3. **A stranger who wants work started.** A user without write access labels an issue or edits it after triage.

## What they could do, and what stops them

| Threat | Defence | Test |
|---|---|---|
| Hostile text starts a unit | Control admits an item only for a spec approved on main or a triage label applied by a user GitHub reports with write, maintain or admin (AC-001.3); everything else is declined and takes no slot | castline-control tests (admission) |
| Text edited after triage | At triage control's GitHub App writes the issue text with its SHA-256 as a comment on the issue itself, signed with control's key (the issue author cannot edit it; an edit by anyone with write access breaks the signature and also raises the hold; freeze comments not written by the App are ignored); the claim carries that frozen text; a mismatch with the live issue raises the hold "issue edited after triage"; no worker reads the live issue | castline-control and castline-worker tests |
| Push to main | Unit tokens never bypass branch protection; a PR with green CI is the only path to main | install-e2e threat-model step (pending) |
| Change CI to exfiltrate secrets | Unit tokens carry no `workflows` permission, so a push that touches `.github/workflows/` is refused; CODEOWNERS makes the owner's review mandatory for CI files | install-e2e threat-model step (pending): workflow push refused, CODEOWNERS and branch protection checked on the line repos |
| Write to another repo | Each unit token names exactly that unit's repos; never the run store or the system repo | install-e2e threat-model step (pending) |
| Act on another slot's unit | Token and outcome calls need the claim's admission value, computed from the claim id with `castline-item-key`, a key only control holds (nothing is stored); a missing or other value gets 403 `claim_not_held` | install-e2e threat-model step (pending), castline-control tests |
| Read the cluster | No service-account token in worker or control pods (`automountServiceAccountToken: false` on the namespace's default ServiceAccount), no Role; NetworkPolicy blocks the kube API (10.43.0.1:443, node :6443) | `tests/static/check_manifests.py`; `tests/e2e/adversarial.sh` (+ `--mutants`) |
| Become root, escape to the node | Non-root uid 10001, `runAsNonRoot`, no privilege escalation, all capabilities dropped, read-only root filesystem, seccomp RuntimeDefault | same |
| Leave something for the next unit or another pod | Only emptyDir volumes (`/tmp`, `/work`, `/nix`); one unit per container life; the worker wipes its worktree before claiming and before exiting, and makes `/nix` its image's store again at every container start: links to the read-only image, fresh copies, and large sources kept only while their digest is the image's | static and adversarial tests; the wipe itself: castline-worker tests and the adversarial worktree check (pending on the worker image) |
| Steal run store, notification, admission key or App credentials | They live only in Secrets mounted into control; a worker's pod spec names only `castline-claude` and `castline-worker-auth` | static check + adversarial environment check |
| Exfiltrate to an attacker's server | Worker egress only through the proxy; only allowlisted hosts on 443; raw IPs, metadata IP, private and cluster ranges refused, also when an allowlisted name resolves to one; every connection logged | `tests/egress/test-proxy.sh` (+ `--mutants`), adversarial network checks, egress record |
| Reach control's owner API | Not exposed outside the cluster; inside, status, pause, resume and answer need a GitHub token of an admin of the system repo (401 / 403) | `tests/e2e/control-reach.sh`; 401 from a worker pod (pending on the control image) |

## Residual risks

### The Claude credential (A4)

The Claude subscription token or API key has to be inside each worker, because Claude Code calls Anthropic from
there, and inside control, because the sdlc-foundry dispatcher makes its own model calls (the premise check before it
hands out an item; decided 2026-12-26). Hostile text that gets code execution in a worker can read it; control never
runs a unit, so there it is exposed only to whoever already runs code in control. What limits the damage:

- The proxy lets it travel only to the allowlisted hosts. But `github.com` and `api.github.com` are on that list, so a
  credential can still leave through GitHub (a comment, a gist, a commit on the unit's branch). GitHub secret scanning
  and push protection (checked by `castline check`) catch known token formats on push, not every channel.
- The credential cannot reach the cluster, the run store or other repos; it can only spend model usage. Usage by
  work that Castline starts is bounded by the line repo's budget policy (next section); usage by a thief elsewhere is not.

**Rotate** when you suspect a leak, and on a schedule (at least every 90 days, or at the expiry `castline status` shows):

1. Create a new token (`claude setup-token` for a subscription) or API key (Anthropic console) and revoke the old one.
2. Re-run the install command with `--claude-credential-file <new file>` (and the same other settings). It replaces
   `castline-claude`; restart control and the workers so they read it: `sudo k3s kubectl -n castline-dev rollout restart deploy/castline-control deploy/castline-worker`.
3. `sudo castline check` confirms each worker's credential check.

The planned later option is a model proxy in control, so no worker holds the credential at all.

### The usage limit is a file in the line repo

The dispatcher takes its limit from `budget` in `.platform/dispatch.yml` on the line repo's main: a daily USD budget
(`mode: cost`, for an API key) or the stops of the Claude plan (`mode: plan`, for a subscription). A unit can propose a
change to that file like to any other, so hostile text could try to raise the limit.

- **Today:** a merged change to the file takes effect, and nothing compares it with the install. Give the file to the
  owner in the line repo's `.github/CODEOWNERS` (`/.platform/ @<owner>`), with code owner review required on main, so
  that no unit can merge such a change alone.
- **Pending (castline-control's part of spec 001, AC-001.17 and AC-001.18):** control compares the policy with the
  install's auth mode and daily budget and hands out no unit while they disagree. A unit that changes the budget policy
  then stops the line instead of raising the spend. The case in `tests/e2e/broken-check.sh` reports PENDING until that
  control image is pinned.

### Control's App token: the strongest credential on the server

Control holds the GitHub App private key and mints the dispatcher's own installation token, refreshed hourly. That
token needs write on the line repos (contents, pull requests and issues, including writing issue comments) to land the
units' pull requests, commit the owner's answers to unit branches, label escalations and write the frozen issue-text
comment at triage, and contents write on the run store. It is the most powerful credential on the server: whoever runs
code in control can write to every line repo (still bound by branch protection, so not to main without green CI and
the owner's CODEOWNERS review on CI files), rewrite the frozen issue-text comments and the run records, and, with
`castline-item-key` next to it, compute admission values. Defences: control builds nothing and runs no unit; its only model calls are the dispatcher's own premise checks; it takes no input from issue text except
the frozen copy it hashes; it is not exposed outside the cluster; its egress reaches only GitHub and Anthropic (and Slack when
chosen); it has no Kubernetes API rights. Rotate the App key by generating a new key in the App's settings, re-running
the install command with `--github-app-key-file`, then deleting the old key.

### Unit tokens carry `actions: write`; a workflow change always escalates

Unit tokens have `actions: write` because `cplat pr wait` reruns stuck or flaky CI runs. They have no `workflows` and
no `administration` permission. So a unit that needs to change a workflow file (for example a `/platform:update` that
updates `.github/workflows/`) cannot push it: it always escalates to the owner, who makes that change. `actions: write`
lets a stolen unit token rerun or cancel workflow runs of the unit's repos for at most one hour; it cannot change what
a workflow does.

### Others

- **The worker bearer** (`castline-worker-auth`) is shared by both workers. A thief inside the cluster could call
  control's worker API, but every claim-scoped call also needs that claim's admission value, so it learns nothing
  about another unit and can only take a claim as an ordinary slot would. Rotate: delete the Secret and re-run the
  install command (it creates a new one), then restart control and the workers.
- **Allowlisted package registries** can serve malicious packages to a build. The unit's sandbox (above) bounds what
  such a package can reach; it can still spend the unit's token for an hour on the unit's repos.
- **DNS rebinding through Squid**: Squid checks the destination address it resolved; a name that resolves to a public
  address at check time and a private one at connect time is not covered beyond Squid's own DNS cache; the proxy's
  NetworkPolicy refuses private ranges as the second layer.
- **The install** trusts GitHub (k3s, Argo CD and this repo are fetched over HTTPS); k3s and Argo CD are pinned by
  version and SHA-256 in `install.sh`, the proxy image by digest.
