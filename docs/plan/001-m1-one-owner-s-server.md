---
plan_id: 001-m1-one-owner-s-server
spec: 001-m1-one-owner-s-server
feature: "M1: one owner's server: control runs the line, two isolated worker slots, one-command k3s install, tested threat model"
gitops_app: ika100/castline-gitops
status: draft
repos:
  - id: castline-gitops
    shape: system
    summary: Install, isolation and proof for the owner's server
    acs: [AC-001.1, AC-001.2, AC-001.6, AC-001.7, AC-001.11, AC-001.13, AC-001.14, AC-001.15]
    order: before-merge
    gitops:
      - {replicas: 2, component: castline-worker, instance: dev}
      - {env: {CASTLINE_CONTROL_URL: 'http://castline-control', HTTPS_PROXY: 'http://castline-egress:3128', NO_PROXY: 'castline-control,localhost,127.0.0.1'}, component: castline-worker}
      - {env: {CASTLINE_SYSTEM_REPO: 'ika100/castline-gitops', HTTPS_PROXY: 'http://castline-egress:3128', NO_PROXY: 'localhost,127.0.0.1'}, component: castline-control}
    arguments: |
      Beyond these operations the entry PR carries hand-written files (see the castline-gitops section of the body):
      install.sh and the `castline` host wrapper; external/castline-egress (Squid allowlist proxy, NetworkPolicies of
      workers, control and the proxy); system.yaml: worker pod hardening, secretRefs castline-settings (incl. the state repo),
      castline-claude, castline-github-app, castline-worker-auth, castline-egress registered as external component;
      docs/threat-model.md; README privacy list; .github/workflows/install-e2e.yml with the adversarial,
      threat-model and egress-record tests; docs/journey/ (record written after the build).
    depends_on: []
    done: false
  - id: castline-control
    shape: service-python
    summary: Control runs the line, leases units, mints unit tokens, status and line control
    acs: [AC-001.2, AC-001.3, AC-001.4, AC-001.5, AC-001.7, AC-001.8, AC-001.9, AC-001.10, AC-001.12, AC-001.14]
    criteria:
      - "Given a repo on the line, when control decides whether to create a unit, then it creates one only for a spec approved on main or for a triage label applied by a user whose permission GitHub reports as write, maintain or admin; a label applied by anyone else creates no unit and changes no state (system AC-001.3)"
      - "Given a unit created from an issue, when the issue's title or body changes after triage, then the unit is held with the reason \"issue edited after triage\", and every claim response carries only the text frozen at triage with its SHA-256, never the live issue (system AC-001.3)"
      - "Given ready units and the line state running, when a worker calls POST /v1/units/claim, then control answers 200 with one unit, a lease id, a random lease secret generated for that lease alone (control keeps only its SHA-256) and the pinned sdlc-foundry version, or 204 when no unit is ready; a worker that already holds an active lease gets 409 with code lease_held and no second unit (system AC-001.4)"
      - "Given an active lease, when no heartbeat arrives for 5 minutes, then control ends the lease and hands the unit out once more; when the second lease of that unit also ends without an outcome, control holds the unit with the reason \"worker lost twice\"; a heartbeat or outcome on an ended lease gets 409 with code lease_ended (system AC-001.5)"
      - "Given every unit record, lease grant (with the lease secret's hash), lease end and hold written to the private state repo of the install setting before control answered, when control is killed and restarts, then it rebuilds leases, slots and holds from that repo, GitHub and `cplat runs --json`, needs no write access to the system repo, re-adopts a lease whose worker heartbeats within 5 minutes of the restart, and never hands a started unit to a second worker while its lease lives (system AC-001.5)"
      - "Given a worker holding a lease, when it calls POST /v1/leases/{lease_id}/token with that lease's secret, then control answers 201 with a GitHub App installation token for exactly that unit's repos (never the state repo or the system repo), contents and pull requests write, checks, actions, statuses and metadata read, no workflows and no administration permission, valid at most 1 hour; a heartbeat, token or outcome call with a missing or wrong lease secret, or for a lease that has ended, gets 403 with code lease_not_held and no token (system AC-001.7)"
      - "Given a running server, when a signed-in admin calls GET /v1/status or runs `castline-ctl status` with or without `--json`, then it shows the line state, each slot as idle or its unit and since when, every held unit with its reason, today's spend against the daily budget in USD, and every credential that expires within 14 days with its date or \"expiry unknown\" (system AC-001.8, AC-001.9)"
      - "Given building slots, when an admin calls POST /v1/line/pause, then claims get 204 and heartbeats answer stop with reason paused; on POST /v1/line/drain heartbeats answer continue, claims get 204 and the state turns drained when the last lease ends; on POST /v1/line/resume units held \"paused\" and ready units are handed out again, without counting as a new attempt (system AC-001.9)"
      - "Given a daily budget in USD, when today's cost (UTC) read from `cplat dispatch report --json` reaches it, then claims get 204, heartbeats answer stop with reason \"budget reached\", the units end held and never failed, exactly one budget notification goes out that day, and the line resumes at 00:00 UTC or when control starts with a higher budget (system AC-001.10)"
      - "Given a hold that control decides (paused, budget reached, worker lost twice, issue edited after triage), when it happens, then control sends sdlc-foundry's existing held notification through the owner's configured channel naming the unit and the reason; a claim, a start or a merged outcome sends none, and control sends no other notification kind (system AC-001.12)"
      - "Given the four calls status, pause, drain and resume, when a caller sends no GitHub bearer token it gets 401 naming the missing GitHub sign-in, and with a token of a user without admin on the system repo 403 naming the missing admin right on that repo, both leaving the line state unchanged; a signed-in admin of the system repo is served (system AC-001.14)"
      - "Given `castline-ctl check`, when it runs, then it lists in one run every failing check (GitHub App key, App installed on each line repo, the state repo existing, private and reachable by the App with contents write, branch protection on main, secret scanning and push protection, daily budget setting, and each worker's reported Claude credential and allowlisted-host checks), each with a one-line fix, and exits 1; with every check passing it prints \"all checks passed\" and exits 0 (system AC-001.2)"
    arguments: |
      Builds only after sdlc-foundry specs 262 and 263 are released; pin that release in the image. Talks to
      sdlc-foundry only through the six public `cplat ... --json` outputs of spec 263 and its plugins (no event
      stream exists before M2). No Kubernetes API rights. `castline-ctl` ships in the control image and calls
      http://localhost:8080 inside the pod; the owner reaches it with the host wrapper (kubectl exec).
    depends_on: []
    done: false
  - id: castline-worker
    shape: service-python
    summary: Worker slot builds one leased unit per container life, isolated and heartbeating
    acs: [AC-001.1, AC-001.2, AC-001.3, AC-001.4, AC-001.5, AC-001.6, AC-001.7, AC-001.8, AC-001.9, AC-001.10, AC-001.11, AC-001.12]
    criteria:
      - "Given a started worker container, when control answers its first claim, then the worker reports ready only after that call succeeded, builds at most one unit per container life with the sdlc-foundry release pinned in its image, and exits after reporting merged, escalated or held so that the next unit gets a fresh container (system AC-001.1, AC-001.4)"
      - "Given a unit in progress, when 30 seconds pass, then the worker sends a heartbeat with its current step; when no heartbeat has been acknowledged for 4 minutes, it stops the build at once and exits without an outcome, so that control's 5-minute expiry never finds it still building (system AC-001.5)"
      - "Given a heartbeat answer stop with reason paused or \"budget reached\", when the build reaches its next step, then the worker stops it, reports outcome held with that reason and exits; an answer continue lets the build finish (system AC-001.9, AC-001.10)"
      - "Given a unit token that expires in less than 10 minutes, when the build still runs, then the worker gets a fresh one from POST /v1/leases/{lease_id}/token and the build continues with it; every heartbeat, token and outcome call carries the lease secret of the claim, which the worker keeps only in memory; the worker hands the build only the issue text frozen in the claim and never calls GitHub for the live issue (system AC-001.3, AC-001.7)"
      - "Given a worker container, when it is inspected, then it runs as uid 10001 and never as root, finds no service-account token under /var/run/secrets/kubernetes.io/serviceaccount, holds no cluster or prod credential in its environment, and wipes its worktree before it exits; a test fails for each of these when the defence is removed (system AC-001.6)"
      - "Given the worker's outbound calls, when it reaches Anthropic, GitHub or a package registry, then every call goes through HTTPS_PROXY and none goes to the Castline project (system AC-001.6, AC-001.11)"
      - "Given each claim call, when the worker sends it, then it reports its pod-local checks (Claude credential present for the auth mode setting, an HTTPS request through the proxy to api.anthropic.com and to github.com) each as ok or fail with a one-line fix, and the Claude credential's expiry date or null when it cannot read one (system AC-001.2, AC-001.8)"
      - "Given a unit held or escalated inside its sdlc-foundry run, when the run ends, then sdlc-foundry's own notification goes out through the channel the worker passes on from the install settings, and the worker sends no notification of its own (system AC-001.12)"
    arguments: |
      Builds only after sdlc-foundry specs 262 and 263 are released; pin that release in the image. Runs
      sdlc-foundry headless (`cplat headless`, credentials only from the environment). The pod manifest, NetworkPolicy
      and the adversarial cluster tests are castline-gitops's; this repo's tests cover what the process itself does.
    depends_on: []
    done: false
gitops_pin:
  - service: castline-control
    overlay: dev
    apply_after: merge_of_all
    note: control and worker only work together (the claim/heartbeat contract); dev changes once, in the spec's joint dev PR
  - service: castline-worker
    overlay: dev
    apply_after: merge_of_all
    note: two replicas from the entry; pinned with control so that no worker runs against an old control
---

## Blocking dependencies

- **sdlc-foundry specs 262 and 263 must be released first.** Both component repos pin that release in their image. Building waits for it; `/system:ship` must not start the component repos before the release exists. Spec 262 has no event stream (M2), so M1 reads only the six public outputs of spec 263 (`next`, `needs`, `dispatch status`, `dispatch plan`, `dispatch report`, `runs`).
- **Held notifications that control raises itself.** Control raises some holds itself (worker lost twice, issue edited after triage). Their notification needs a public sdlc-foundry way to send its held notification for a unit through the owner's channel. Neither 262 nor 263 names one. Before castline-control starts, check whether the release has one; if not, that is a platform request, and Castline does not build its own notifier (AC-001.12).
- **The system repo entry is more than data.** `cplat system ship entry apply` runs only the three `gitops:` operations above. AC-001.1, .6, .7, .11, .14 and .15 also need hand-written files in this repo: the installer, an external kustomize package, system.yaml keys that no operation sets (secretRefs, pod hardening, an external component), docs and a CI workflow. These are built and reviewed like code in one feature PR on castline-gitops (`feature/001-m1-system-repo`), which merges before the joint dev PR lands. AC-001.13, the journey, comes only after everything has merged.

## castline-gitops — Install, isolation and proof for the owner's server

**Shape:** `system` · **Criteria:** AC-001.1, AC-001.2, AC-001.6, AC-001.7, AC-001.11, AC-001.13, AC-001.14, AC-001.15 · **Depends on:** []

The system repo owns everything that is cluster, network or install: control and workers only build images.

**k3s install method (decided):** `install.sh` runs the official k3s install script from `https://get.k3s.io`, pinned through `INSTALL_K3S_VERSION` to one k3s release. Before running it, `install.sh` checks the script's SHA-256 against the value it carries. k3s keeps its defaults: flannel, plus the embedded kube-router network policy controller, which enforces the NetworkPolicies below with no extra CNI. It runs with `--secrets-encryption` and `--write-kubeconfig-mode 600`. Argo CD comes from its pinned upstream `install.yaml`, applied with the kubectl that k3s bundles. `bootstrap/castline-root.yaml` then points Argo at the system repo, and Argo reconciles the `dev` instance (namespace `castline-dev`). This uses the vendor's supported path on any systemd Linux and needs no Docker, Helm or extra CNI. Pin and checksum keep the install reproducible.

**Install command:** `curl -fsSL https://raw.githubusercontent.com/<system-repo>/main/install.sh | sudo sh -s -- --daily-budget-usd <n> --claude-auth subscription|api-key --claude-credential-file <f> --github-app-id <id> --github-app-key-file <f> --system-repo <owner/repo> --state-repo <owner/castline-state> --repos <owner/a,...> --notify github|slack|email [--ref <sha>]`.
- Before it installs anything, it validates its settings: a missing `--daily-budget-usd` stops it with a one-line fix and exit 1, and there is no default (AC-001.15). A missing `--state-repo`, or one that is also the system repo or a line repo, stops it the same way.
- **The owner creates the state repo, not the installer** (decided). The installer carries no personal GitHub credential that could create repos, and the GitHub App cannot create repos in a user account. The install check (AC-001.2) names a missing, public or unreachable state repo with the fix `gh repo create <owner>/castline-state --private`, then add it to the App's installation.
- It creates the Secrets `castline-settings` (budget, repos, state repo, notify channel), `castline-claude` (mounted only into worker pods), `castline-github-app` (control only) and `castline-worker-auth` (a random value shared by control and workers, valid for the claim call only).
- It waits until control and 2 worker pods are ready, then runs `castline check` (AC-001.2).
- It also installs the host wrapper `/usr/local/bin/castline`. `castline status|pause|drain|resume|check [--json]` runs `kubectl exec -i -n castline-dev deploy/castline-control -- castline-ctl ...` and passes the owner's `gh auth token` on stdin. This is how the A11 client reaches control from inside the cluster.
- Raising the budget means re-running the install command with a new `--daily-budget-usd`. It updates `castline-settings` and restarts control, which rebuilds its state (AC-001.5) and resumes (AC-001.10).

**Egress filtering (decided):** two layers.
- **Default-deny NetworkPolicy.** Worker egress is limited to kube-dns (53) in kube-system, the `castline-egress` proxy (3128) and castline-control's pods (8080). Control egress is limited to kube-dns and the proxy. Control ingress is allowed only from worker pods on 8080. Only the proxy pod may reach 0.0.0.0/0 on 443.
- **The `castline-egress` proxy.** An external kustomize component in `applications/castline/external/castline-egress`: a pinned upstream Squid image whose config sits in a ConfigMap. It allows only CONNECT to port 443 of the allowlisted domains: Anthropic `api.anthropic.com`; GitHub `github.com`, `api.github.com`, `codeload.github.com`, `objects.githubusercontent.com`, `raw.githubusercontent.com`; package registries `pypi.org`, `files.pythonhosted.org`, `registry.npmjs.org`, `repo1.maven.org`, `proxy.golang.org`, `sum.golang.org`, `cache.nixos.org`. It denies private, link-local and cluster ranges even when DNS resolves an allowed name to one. It writes one JSON access-log line per connection.

Why this design: a plain NetworkPolicy matches IPs only, and those hosts sit behind changing CDN addresses. FQDN policies would need Cilium in place of k3s's stock networking. The proxy works on stock k3s, and its log is the egress record that AC-001.11 checks.

**Worker pod hardening:**
- `automountServiceAccountToken: false` and no Role.
- Only emptyDir volumes (`/tmp` and the worktree), so nothing is shared between pods.
- Only the `castline-claude` and `castline-worker-auth` secretRefs, and no cluster or prod credentials.
- Control likewise gets no service-account token.
- Control has no Service exposure (no `expose` operation, ClusterIP only), so nothing outside the cluster can connect (AC-001.14).

**Tests in this repo (CI workflow `install-e2e.yml`, on every push to main and on PRs):**
- On a fresh GitHub-hosted ubuntu VM, run the install command with `--ref` of the commit and CI-only settings (sdlc-foundry's faked model calls, a GitHub App for a test repo). Fail when control and 2 workers are not ready within the timeout (AC-001.1).
- Run the install without a budget and with broken pieces, and assert the exit code and every fix line (AC-001.15, AC-001.2).
- Adversarial tests, run with `kubectl exec` into a worker pod, each of which must fail to break its defence (AC-001.6):
  - read the service-account token;
  - run as root;
  - write to a path that another pod sees;
  - find a worktree left over from the previous unit;
  - reach `example.com`, a raw IP, the metadata IP, the kube API (`10.43.0.1:443` and node `:6443`), another namespace, or an allowlisted name that resolves to a private address.
  Each test is paired with a check that it does fail on a manifest with that defence removed.
- Threat-model tests (AC-001.7), using a unit token minted for a test lease:
  - pushing to main is refused;
  - changing `.github/workflows/` is refused;
  - writing to a repo outside the unit is refused;
  - a token call for a lease that the test worker does not hold is refused by control;
  - from one worker pod, heartbeat, token and outcome calls with the other slot's lease id are refused with 403 `lease_not_held`, both with no lease secret and with a wrong one (stolen worker id or shared credential is not enough);
  - a unit token cannot read or write the state repo, and its permissions include no `workflows` or `administration`;
  - a held unit gets a fresh token before expiry;
  - a CI-file PR without the owner's CODEOWNERS review cannot merge (checked from branch protection and CODEOWNERS on the line repos).
  Also from a worker pod: an unauthenticated call to status, pause, drain or resume gets 401, and a curl to the node from outside the cluster finds no listener for control (AC-001.14).
- Egress record (AC-001.11): run one full unit with faked model calls, collect the proxy log and the denied connections, and fail when a destination is not on the README privacy list. The list in README and the proxy's ConfigMap list must match.

**Docs:**
- `docs/threat-model.md`: what hostile issue text and a stolen worker token could do, each defence and the test that proves it, the remaining risk of the Claude credential, and how to rotate it (A4).
- README: the privacy list (A12) and the "under construction, no license" banner (A1).
- After every repo has merged and runs in dev, the measured journey runs with budget USD 30. `docs/journey/m1.md` records wall time, tokens, money, a person's minutes and defects against the two targets. A week-long unattended target that was not measured is recorded as "not yet measured" (A13, A14). M1 is finished when this record exists.

## castline-control — Control runs the line, leases units, mints unit tokens, status and line control

**Shape:** `service-python` · **Criteria:** AC-001.2, AC-001.3, AC-001.4, AC-001.5, AC-001.7, AC-001.8, AC-001.9, AC-001.10, AC-001.12, AC-001.14 · **Depends on:** []

Control is the only holder of the GitHub App key and the only decider of what gets built. It holds:
- unit creation from verified owner actions;
- the lease and heartbeat state machine (heartbeat every 30 s, expiry after 5 minutes, one retry, then held);
- per-unit token minting;
- line state (running, paused, draining, drained) and the daily budget stop;
- the status view, the install check aggregate and the owner API with GitHub sign-in.

Control decides which units are ready from `cplat dispatch plan --json`, `cplat next --json` and `cplat needs --json`, and today's cost from `cplat dispatch report --json`. It polls every 60 seconds. Its own state (unit records with the frozen issue text and SHA-256, lease grants and ends, holds) goes as JSON files to the private state repo named by the install setting (`CASTLINE_STATE_REPO` from `castline-settings`), through a GitHub App installation token scoped to that repo alone with contents write. Lease records hold only the SHA-256 of the lease secret. Control writes each record before it answers, so a restart loses nothing (AC-001.5). Control never writes to the system repo; it only reads it to check admin rights. Unit tokens are minted with an explicit repository list, and control refuses to mint one that would include the state repo or the system repo.

Control has no Kubernetes API rights, so slot state comes from claims and heartbeats. GitHub sign-in: the bearer token is checked against `GET /user` and `GET /repos/{CASTLINE_SYSTEM_REPO}` (`permissions.admin`). The answer is cached for at most 60 seconds.

## castline-worker — Worker slot builds one leased unit per container life, isolated and heartbeating

**Shape:** `service-python` · **Criteria:** AC-001.1, AC-001.2, AC-001.3, AC-001.4, AC-001.5, AC-001.6, AC-001.7, AC-001.8, AC-001.9, AC-001.10, AC-001.11, AC-001.12 · **Depends on:** []

Each worker replica is one slot. It claims a unit (while idle it sends a claim every 15 s, carrying its pod-local checks), builds it in its own worktree with `cplat headless` from the pinned sdlc-foundry release, heartbeats, refreshes its token, obeys stop answers, reports the outcome, wipes the worktree and exits. Kubernetes then restarts the container fresh: one unit per container life (A3). The worker owns the process-level part of the isolation; the pod and network part belongs to castline-gitops. The worker passes the owner's notify channel from `castline-settings` to sdlc-foundry, so sdlc-foundry itself sends the held and escalated notifications (AC-001.12).

Why there are no dependencies: the two services meet only at the contract below. Each repo tests against it with a fake of the other side, so both build in parallel.

## Contract

Base URL inside the namespace: `http://castline-control` (Service port 80). JSON bodies, UTF-8. Times are RFC 3339 UTC.

**Worker authentication:**
- **Claim:** `POST /v1/units/claim` carries `Authorization: Bearer <CASTLINE_WORKER_AUTH>` (the value from the Secret `castline-worker-auth`). A missing or wrong value gets 401 with code `worker_auth`. The shared bearer is accepted on the claim call only.
- **Lease calls:** heartbeat, token and outcome carry `X-Castline-Lease-Secret: <lease_secret>`, the value returned by the claim for that lease. A missing or wrong secret gets 403 with code `lease_not_held`, whatever the lease's state, so a caller without the secret learns nothing about the lease.
- **How control holds the secret:** it is 32 random bytes in base64url, generated per lease and returned only once, in the claim's 200. Control stores only its SHA-256 (in the state repo, so it survives a restart) and compares in constant time.
- **`worker_id`** (the pod's `HOSTNAME`, sent in the body) is a display label for status, not an identity.

**Owner authentication:** the owner calls carry `Authorization: Bearer <GitHub token>`. With no token the answer is 401 with code `github_signin_missing`. With a token whose user lacks admin on the system repo, it is 403 with code `admin_required`. Both leave the line state unchanged.

### Worker calls (provider castline-control, consumer castline-worker)

`POST /v1/units/claim`
- Request: `{worker_id: str, sdlc_foundry_version: str, checks: [{name: str, status: "ok"|"fail", fix: str|null}], claude_credential_expires_at: str|null}`.
- `200` `{lease_id: str, lease_secret: str, unit: {id: str, kind: "spec"|"issue", repos: [str], spec_id: str|null, issue: {repo: str, number: int, title: str, body: str, sha256: str}|null, sdlc_foundry_version: str}, heartbeat_seconds: 30, lease_expires_after_seconds: 300, attempt: 1|2}`.
- `204` no unit to hand out (none ready, or the line is paused, draining or stopped by the budget).
- `409` code `lease_held`: this worker already holds an active lease.

`POST /v1/leases/{lease_id}/heartbeat`
- Request: `{worker_id: str, step: str}`.
- `200` `{action: "continue"|"stop", reason: null|"paused"|"budget reached"}`.
- `409` code `lease_ended`: the lease expired or ended. The worker stops the build at once and exits without an outcome.
- `403` code `lease_not_held`: missing or wrong lease secret.

`POST /v1/leases/{lease_id}/token`
- Request: `{worker_id: str}`.
- `201` `{token: str, expires_at: str, repos: [str], permissions: {contents: "write", pull_requests: "write", checks: "read", actions: "read", statuses: "read", metadata: "read"}}`. The read permissions let the worker watch CI. Never `workflows` or `administration`, and never the state repo or the system repo. Valid at most 1 hour.
- `403` code `lease_not_held`: missing or wrong lease secret, or the lease ended.

`POST /v1/leases/{lease_id}/outcome`
- Request: `{worker_id: str, outcome: "merged"|"escalated"|"held", reason: str|null, pr_url: str|null, run_id: str|null}`.
- `200` `{recorded: true}` ends the lease.
- `403` code `lease_not_held`: missing or wrong lease secret.
- `409` code `lease_ended`.

### Owner calls (provider castline-control; caller: `castline-ctl` inside the control pod, reached through the `castline` host wrapper)

`GET /v1/status`
- `200` `{schema: 1, line_state: "running"|"paused"|"draining"|"drained", slots: [{worker_id: str, state: "idle"|"building", unit_id: str|null, since: str|null, last_heartbeat: str|null}], held: [{unit_id: str, reason: str, since: str}], budget: {daily_usd: number, used_usd: number, resets_at: str, reached: bool}, credentials: [{name: str, expires_at: str|null, expiry_unknown: bool}]}`.
- `credentials` lists only those expiring within 14 days or with unknown expiry.
- `castline-ctl status` prints the same as text; `--json` prints this document.

`POST /v1/line/pause`, `POST /v1/line/drain`, `POST /v1/line/resume`
- No body. `200` `{line_state: str}`.

`GET /v1/check`
- `200` `{passed: bool, checks: [{name: str, status: "ok"|"fail", fix: str|null}]}`.
- `castline-ctl check` exits 0 when `passed`, else 1.

Hold reasons (exact strings): `paused`, `budget reached`, `worker lost twice`, `issue edited after triage`. Escalated and held reasons from sdlc-foundry pass through unchanged.

### Rules

```yaml
rules:
  - id: claim-worker-id-required
    endpoint: POST /v1/units/claim
    field: worker_id
    kind: required
    value: true
    code: missing
    provider: castline-control
    consumers: [castline-worker]
  - id: claim-worker-id-max
    endpoint: POST /v1/units/claim
    field: worker_id
    kind: max_length
    value: 253
    code: string_too_long
    provider: castline-control
    consumers: [castline-worker]
  - id: claim-check-status
    endpoint: POST /v1/units/claim
    field: checks[].status
    kind: allowed
    value: [ok, fail]
    code: literal_error
    provider: castline-control
    consumers: [castline-worker]
  - id: claim-check-fix-max
    endpoint: POST /v1/units/claim
    field: checks[].fix
    kind: max_length
    value: 200
    code: string_too_long
    provider: castline-control
    consumers: [castline-worker]
  - id: heartbeat-step-max
    endpoint: POST /v1/leases/{lease_id}/heartbeat
    field: step
    kind: max_length
    value: 120
    code: string_too_long
    provider: castline-control
    consumers: [castline-worker]
  - id: outcome-values
    endpoint: POST /v1/leases/{lease_id}/outcome
    field: outcome
    kind: allowed
    value: [merged, escalated, held]
    code: literal_error
    provider: castline-control
    consumers: [castline-worker]
  - id: outcome-reason-max
    endpoint: POST /v1/leases/{lease_id}/outcome
    field: reason
    kind: max_length
    value: 300
    code: string_too_long
    provider: castline-control
    consumers: [castline-worker]
```

Rules no tool checks:
- `reason` is required when `outcome` is `held` or `escalated` (422 otherwise).
- One active lease per worker.
- A unit has at most 2 leases before control holds it.
- The worker never sends a heartbeat or outcome for a lease after it got `409 lease_ended`.
- The lease secret is checked before the lease state: a call with a wrong or missing secret always gets 403 `lease_not_held`, never 409. The worker never logs the secret.

### Errors

`service-python` provider (FastAPI):

```yaml
errors:
  status: 422
  body: {list: detail, field: loc, rule: type, message: msg}
  unlisted: {message: "control answered unexpectedly; retrying"}
```

401, 403 and 409 answers carry `{"detail": {"code": "<code>", "message": "<one line naming what is missing>"}}` with the codes listed above. The worker treats a response the contract does not list as follows:
- a 5xx, an unlisted 4xx or a connection error counts as "control unavailable" and follows the timeout rules below;
- a 422 is a bug in the worker: it logs the body and exits without an outcome, so the lease expires and control retries once.

`castline-ctl` prints the `message` of 401/403 as is and exits 2. For anything unlisted it prints the `unlisted` message and exits 3.

### Timeouts

- Every worker call to control: connect 5 s, total 10 s.
- Claim while idle: every 15 s. On failure, back off to at most 60 s; the worker is not ready until a claim has succeeded.
- Heartbeat: every 30 s. A failed heartbeat is retried at the next tick. With no acknowledged heartbeat for 4 minutes, the worker stops the build and exits without an outcome. Control expires a lease 5 minutes after its last heartbeat, so the two sides never build one unit at once.
- Token: the worker asks when fewer than 10 minutes are left. A failure is retried every 30 s. If the token expires before a fresh one arrives, the worker stops at the next step and exits without an outcome.
- Outcome: retried every 30 s for up to 4 minutes, then the worker exits; the lease expires and the run store (`cplat runs --json`) lets control see the merged or held result when it rebuilds.
- Control restart: leases recorded in the state repo get a fresh 5-minute window from the restart. A worker heartbeating in that window with its lease secret keeps its lease (control checks it against the stored hash).
- Control to the state repo: 30 s per write, retried twice. A claim whose lease cannot be recorded gets 503 and no unit; the worker treats it as "control unavailable". Heartbeats keep answering from memory, and lease ends and holds are retried until written. While the state repo is unreachable, status shows `state repo unreachable` and `castline check` fails that check.
- Control to GitHub and to `cplat`: 30 s per call. When GitHub is down, control hands out no unit, keeps heartbeats and leases alive, and status shows `github unreachable` as a held reason only for units it cannot verify.
- `castline-ctl` to control: 10 s, then exit 3 with "control did not answer within 10 s".

## System repo PR

1. Feature PR `feature/001-m1-system-repo` (hand-written, see the blocking dependencies): installer, host wrapper, `external/castline-egress`, system.yaml keys (secretRefs, pod hardening, external component), threat model, README privacy list, `install-e2e.yml`. Its e2e can go green only once both component images exist. Until then it runs against the fakes, and the adversarial and egress tests use the template images.
2. Entry PR `compose/001-m1-one-owner-s-server` (the three `gitops:` operations), opened by `/system:ship` before the components merge. It stays the joint dev PR: castline-control and castline-worker are pinned on it after both have merged (`merge_of_all`), and dev changes once.
3. After Argo reconciles `castline-dev`, check:
   - control is ready and 2 worker pods are ready;
   - `castline status --json` shows two idle slots and `line_state: running`;
   - `castline check` passes;
   - `install-e2e.yml` is green on main.
   Then run the measured journey and commit `docs/journey/m1.md` (AC-001.13).
