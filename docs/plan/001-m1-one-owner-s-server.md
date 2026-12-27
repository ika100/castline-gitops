---
plan_id: 001-m1-one-owner-s-server
spec: 001-m1-one-owner-s-server
feature: 'M1: one owner''s server: control runs the sdlc-foundry dispatcher with two isolated remote worker
  slots (spec 265), one-command k3s install, tested threat model'
gitops_app: ika100/castline-gitops
status: completed
repos:
- id: castline-gitops
  shape: system
  summary: Install, isolation, host command and proof for the owner's server
  acs:
  - AC-001.1
  - AC-001.2
  - AC-001.6
  - AC-001.7
  - AC-001.11
  - AC-001.13
  - AC-001.14
  - AC-001.15
  - AC-001.16
  order: before-merge
  gitops:
  - replicas: 2
    component: castline-worker
    instance: dev
  - env:
      CASTLINE_CONTROL_URL: http://castline-control
      HTTPS_PROXY: http://castline-egress:3128
      NO_PROXY: castline-control,localhost,127.0.0.1
    component: castline-worker
  - env:
      CASTLINE_SYSTEM_REPO: ika100/castline-gitops
      HTTPS_PROXY: http://castline-egress:3129
      NO_PROXY: localhost,127.0.0.1
    component: castline-control
  arguments: |
    Beyond these operations the feature PR carries hand-written files (see the castline-gitops section of the body):
    install.sh and the `castline` host command (status, pause, resume, answer, check); external/castline-egress
    (Squid allowlist proxy with a log-only mode, NetworkPolicies of workers, control and the proxy); system.yaml: worker
    pod hardening, secretRefs castline-settings (incl. the run store, control only), castline-claude,
    castline-github-app, castline-worker-auth, a generated castline-item-key (control only), castline-egress registered as
    external component; docs/threat-model.md; README privacy list; .github/workflows/install-e2e.yml with the
    adversarial, threat-model and egress-record tests; docs/journey/ (record written after the build).
  depends_on: []
  done: true
- id: castline-control
  shape: service-python
  summary: Control runs the sdlc-foundry dispatcher for two remote slots, gates admission, carries claims
    and outcomes, mints unit tokens, owner API
  acs:
  - AC-001.2
  - AC-001.3
  - AC-001.4
  - AC-001.5
  - AC-001.7
  - AC-001.8
  - AC-001.9
  - AC-001.10
  - AC-001.12
  - AC-001.14
  - AC-001.16
  criteria:
  - Given a repo on the line, when the dispatcher's admission step asks control about an item before a
    hand-off, then control approves it with an opaque admission value only for a spec approved on main
    or an issue whose triage label was applied by a user GitHub reports with write, maintain or admin
    permission, and declines every other item, so that it gets no claim, takes no slot and counts as no
    attempt; at triage control's GitHub App writes the issue's title and body with their SHA-256 and control's
    signature as a freeze comment on the issue itself, and for an approved issue control supplies the
    text of that comment as the claim's issue text (system AC-001.3, AC-001.5)
  - Given an admitted issue item, when its live title or body no longer matches the SHA-256 in the App's
    freeze comment, or that comment is gone or its signature no longer verifies, then control raises one
    spec 264 need of kind `hold` with the reason "issue edited after triage" for that item, every later
    claim for it still carries only the frozen text, and a freeze comment not authored by control's App
    is ignored (system AC-001.3, AC-001.12)
  - 'Given admitted items and the line running, when a worker calls POST /v1/slots/claim, then control
    runs the dispatcher''s claim command and answers 200 with the claim document unchanged, or 204 with
    the dispatcher''s reason when it prints `"claim": null`; when a worker calls POST /v1/claims/{claim_id}/outcome,
    control runs the dispatcher''s report command with the outcome unchanged; control chooses no item
    and keeps no lease, retry or liveness state and no scheduler of its own (system AC-001.4)'
  - Given a slot whose worker is killed or stops working, when the claim's lease runs out (control asks
    the claim command for 180 minutes on every claim, with no renewal), then the dispatcher hands the
    unit out once more, from the last checkpoint pushed to its branch, and a second loss becomes its `stuck`
    need with the reason "slot lost twice"; when control is killed and restarts, the dispatcher rebuilds
    from GitHub and the run store named by CPLAT_RUNS_REPO, control rebuilds its admissions from GitHub
    (its App's freeze comments, labels and branches), no started unit is lost or built twice, and only
    control holds the run store credential (system AC-001.5)
  - Given a claim handed to a slot, when the slot calls POST /v1/claims/{claim_id}/token with that claim's
    admission value, then control answers 201 with a GitHub App installation token for exactly that unit's
    repos (never the run store or the system repo) with contents, pull requests and actions write, checks,
    statuses and metadata read, no workflows and no administration, valid at most 1 hour; a token or outcome
    call for a claim the slot was not given, presenting another item's admission value or none, or for
    a claim no longer open gets 403 claim_not_held and changes nothing (system AC-001.7)
  - Given a running server, when a signed-in admin calls GET /v1/status or runs `castline-ctl status`
    with or without `--json`, then it shows the line state ("running", "paused" while units still run,
    "paused, drained" once nothing runs), each slot as idle or its unit and since when (from the dispatcher's
    remote-slot state), every held, stuck or escalated unit with its reason, the `budget` need while it
    is raised, today's spend from the dispatcher's ledger including each slot's reported cost against
    the daily budget in USD, and every credential that expires within 14 days with its date or "expiry
    unknown" (system AC-001.8, AC-001.9)
  - Given an admin's POST /v1/line/pause or /resume, when control passes it to the dispatcher, then pause
    hands out no new claim while running units run to their end and sends no notification, and resume
    hands ready units out again; given the daily budget setting passed to the dispatcher, reaching it
    in the ledger raises the dispatcher's `budget` need and hands out no new claim while running units
    run to their end, so the day's cost exceeds the budget by at most the cost of the units running on
    the 2 slots, until 00:00 UTC or a raised budget; control keeps no line or budget state of its own
    and never stops a running unit (system AC-001.9, AC-001.10)
  - Given a held, escalated or `stuck` unit, a raised `budget` need or an "issue edited after triage"
    hold, when it is raised, then the owner's notification is sdlc-foundry's, sent from control through
    the configured channel once per item and reason and once for the budget need, a repeat sends nothing,
    and control sends no notification kind of its own and none for the owner's pause, a start or a merge
    (system AC-001.12)
  - Given the calls status, pause, resume and answer, when a caller sends no GitHub bearer token it gets
    401 github_signin_missing, and with a token of a user without admin on the system repo 403 admin_required,
    each naming what is missing and leaving the line state and every unit unchanged; a signed-in admin
    of the system repo is served (system AC-001.14)
  - Given a unit escalated or held waiting for the owner, when an admin's POST /v1/items/{item_id}/answer
    reaches control, then control passes the text to the dispatcher's answer for that item, which commits
    it to the unit's branch, and answers 200, and the next claim for the item names that branch and the
    commit to resume from; an answer for an item waiting for no answer gets 409 not_waiting naming the
    item's state and nothing changes (system AC-001.16)
  - Given `castline-ctl check`, when it runs, then it lists in one run every failing check (GitHub App
    key, App installed on each line repo, the run store setting present and the store private and writable
    by control, branch protection on main, secret scanning and push protection, the daily budget setting,
    and each worker's reported Claude credential and allowlisted-host checks), each with a one-line fix,
    and exits 1; with every check passing it prints "all checks passed" and exits 0 (system AC-001.2)
  arguments: |
    Builds only after the sdlc-foundry release with specs 262, 263, 264 and 265; pin that release in the image.
    Reads sdlc-foundry only through `cplat ... --json` outputs, the claim and outcome documents of spec 265 and its
    plugins, never its modules or state files. No Kubernetes API rights. `castline-ctl` ships in the control image and
    calls http://localhost:8080 inside the pod; the owner reaches it with the `castline` host command of castline-gitops.
  depends_on: []
  done: true
- id: castline-worker
  shape: service-python
  summary: Worker is one remote dispatcher slot that builds one claimed unit per container life, isolated,
    and reports back
  acs:
  - AC-001.1
  - AC-001.2
  - AC-001.3
  - AC-001.4
  - AC-001.5
  - AC-001.6
  - AC-001.7
  - AC-001.8
  - AC-001.9
  - AC-001.10
  - AC-001.11
  - AC-001.12
  - AC-001.16
  criteria:
  - Given a started worker container, when control has answered its first POST /v1/slots/claim, then the
    worker reports ready, builds at most one claimed unit per container life with the build command of
    the sdlc-foundry release pinned in its image, and exits after its outcome is reported so that the
    next unit gets a fresh container (system AC-001.1, AC-001.4)
  - Given a claim being built, when its build is still running 5 minutes before the claim's `lease_expires_at`,
    then the worker ends the build command, sends no outcome and exits, so the lease runs out with no
    slot building and the next slot resumes from the last pushed checkpoint; a test with a fake claim
    whose lease ends 6 minutes after the hand-off shows the build ended and the worker gone before the
    lease ends (system AC-001.5)
  - Given the line paused or the dispatcher's `budget` need raised while a unit builds, when its build
    ends, then the worker sends its outcome unchanged to POST /v1/claims/{claim_id}/outcome, retrying
    every 30 s until control accepts it or the claim's `lease_expires_at` passes, then exits; a pause
    or the budget never stops a running build, and a claim answered 204 starts no build (system AC-001.9,
    AC-001.10)
  - Given a claim with `resume` true, when the worker builds it, then it checks out exactly the claim's
    `resume_commit` on the claim's branch from GitHub, where the checkpoint and the owner's answers are,
    reads nothing from the run store, and no step the checkpoint marks done runs again (system AC-001.16)
  - Given an item token that expires in less than 10 minutes, when the build still runs, then the worker
    gets a fresh one from POST /v1/claims/{claim_id}/token and the build continues with it; every Castline
    call carries the claim's admission value, which the worker keeps only in memory; an issue unit is
    built only from the claim's `issue` text with its `sha256` checked, and the worker never calls GitHub
    for the live issue (system AC-001.3, AC-001.7)
  - Given a worker container, when it is inspected, then it runs as uid 10001 and never as root, finds
    no service-account token under /var/run/secrets/kubernetes.io/serviceaccount, holds no cluster, prod,
    run store or notification credential, and wipes its worktree before it exits and again before it claims;
    a test fails for each of these when the defence is removed (system AC-001.6)
  - Given the worker's outbound calls, when it reaches Anthropic, GitHub or a package registry, then every
    call goes through HTTPS_PROXY, the image sets CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1, and no call
    goes to the Castline project (system AC-001.6, AC-001.11)
  - Given a started worker, when it calls POST /v1/workers/{worker_id}/checks at start and every 10 minutes,
    then it reports its pod-local checks (Claude credential present for the auth mode setting, an HTTPS
    request through the proxy to api.anthropic.com and to github.com) each as ok or fail with a one-line
    fix, and the Claude credential's expiry date or null when it cannot read one (system AC-001.2, AC-001.8)
  - Given a build that ends ready to land, done, escalated, unfinished or at a usage limit, when the worker
    reports it, then the outcome carries the run's usage with its cost in USD and the run record, which
    the dispatcher in control books into its ledger and run store and on which it raises any notification,
    and the worker sends no notification of its own (system AC-001.8, AC-001.10, AC-001.12)
  arguments: |
    Builds only after the sdlc-foundry release with specs 262, 263, 264 and 265; pin that release in the image and run
    its build command headless (credentials only from the environment). The pod manifest, NetworkPolicy and the
    adversarial cluster tests are castline-gitops's; this repo's tests cover what the process does.
  depends_on: []
  done: true
gitops_pin:
- service: castline-control
  overlay: dev
  apply_after: merge_of_all
  note: control and worker only work together (claim, outcome and token calls); dev changes once, in the
    spec's joint dev PR
- service: castline-worker
  overlay: dev
  apply_after: merge_of_all
  note: two replicas from the entry; pinned with control so that no slot runs against an old control
---

## Decomposition

Three repos, no new ones.
- **castline-control** hosts the real sdlc-foundry dispatcher (spec 262) and Castline's guard around it:
  - the admission gate for verified owner actions, with the frozen issue text;
  - the admission value and unit tokens;
  - the transport of spec 265's claim and outcome documents between the dispatcher and the slots;
  - the owner API.
- **castline-worker** is one remote slot: it runs spec 265's build command on one claim per container life.
- **castline-gitops** owns everything that is cluster, network, install, host command, threat model and proof.

Leasing, retry, `stuck`, the budget need, pause, answers, landing, the ledger, the run store and notifications are sdlc-foundry's. Spec 265 has no network service and leaves the transport to the caller, so control's claim and outcome calls carry its documents unchanged. Castline adds no scheduler, lease, retry, budget or notification logic of its own (non-goal).

## Blocking dependencies

The component repos pin one sdlc-foundry release that contains specs 262, 263, 264 and 265. `/system:ship` must not start castline-control or castline-worker before that release exists.

- **Unattended dispatcher (spec 262).** Runs without a person; pause, which stops new hand-offs only; daily USD budget with the `budget` need and a 00:00 UTC reset; rebuild after a restart from GitHub and the run store (CPLAT_RUNS_REPO).
- **Versioned public `cplat` JSON outputs (spec 263).** Control reads `needs`, `dispatch status` (including the `remote:` slot state), `dispatch report` (the ledger) and `runs`.
- **Caller-raised holds (spec 264).** Used only for the hold Castline raises itself: "issue edited after triage", need kind `hold`, notified once per item and reason.
- **Remote slots (spec 265, approved).** The claim, build and report commands with their documents:
  - the admission step: approve with an opaque value of at most 4096 characters, or decline, and a decline counts as no attempt;
  - the frozen issue text with SHA-256 in the claim, supplied by control;
  - `branch` and `resume_commit` in the claim, with progress and answers on the branch on GitHub;
  - `slot lost twice` as a `stuck` need, and a reached budget as the `budget` need;
  - the run record written to the run store by the report command, so no slot reads or writes the store.

- **The system repo entry is more than data.** `cplat system ship entry apply` runs only the three `gitops:` operations. AC-001.1, .2, .6, .7, .11, .14, .15 and .16 also need hand-written files in this repo: the installer, the host command, an external kustomize package, system.yaml keys that no operation sets, docs and a CI workflow. They are built and reviewed like code in the feature PR `feature/001-m1-system-repo`, which merges before the joint dev PR lands. AC-001.13, the journey, comes only after everything has merged.

## castline-gitops — Install, isolation, host command and proof for the owner's server

**Shape:** `system` · **Criteria:** AC-001.1, AC-001.2, AC-001.6, AC-001.7, AC-001.11, AC-001.13, AC-001.14, AC-001.15, AC-001.16 · **Depends on:** []

**k3s install method (decided):**
- `install.sh` runs the official k3s script from `https://get.k3s.io`, pinned through `INSTALL_K3S_VERSION` and checked against the SHA-256 it carries.
- k3s keeps its defaults: flannel, plus the embedded kube-router network policy controller, which enforces the NetworkPolicies below. It runs with `--secrets-encryption` and `--write-kubeconfig-mode 600`.
- Argo CD comes from its pinned upstream `install.yaml`. `bootstrap/castline-root.yaml` points Argo at the system repo, which reconciles the `dev` instance (`castline-dev`).
- This is the vendor's supported path on any systemd Linux. It needs no Docker, Helm or extra CNI.

**Install command:** `curl -fsSL https://raw.githubusercontent.com/<system-repo>/main/install.sh | sudo sh -s -- --daily-budget-usd <n> --claude-auth subscription|api-key --claude-credential-file <f> --github-app-id <id> --github-app-key-file <f> --system-repo <owner/repo> --runs-repo <owner/repo> --repos <owner/a,...> --notify github|slack|email [--ref <sha>]`.
- **Settings are validated before anything is installed.** A missing `--daily-budget-usd` stops the install with a one-line fix and exit 1; there is no default (AC-001.15). A missing `--runs-repo`, or one equal to the system repo or a line repo, stops it the same way.
- **The owner creates the private run store; the installer does not.** The App cannot create repos in a user account, and the installer carries no personal credential. The install check names a missing, public or unreachable run store with the fix `gh repo create <owner/repo> --private`, then add it to the App's installation (AC-001.2).
- **Secrets it creates:**
  - `castline-settings`: budget, repos, run store, notification channel; control only;
  - `castline-claude`: workers and control (the dispatcher's own model calls; decided 2026-12-26);
  - `castline-github-app`: control only;
  - `castline-worker-auth`: a random bearer shared by control and the workers.
  - The entry also declares `castline-item-key` as `generate: [CASTLINE_ITEM_KEY]` on control.
- It waits until control and 2 worker pods are ready, then runs `castline check` (AC-001.2).
- **Host command.** It installs `/usr/local/bin/castline`, which offers `castline status|pause|resume|check [--json]` and `castline answer <item> <text>`. Each runs as `sudo castline ...`, since the k3s kubeconfig is root-only. The command runs `kubectl exec -i -n castline-dev deploy/castline-control -- castline-ctl ...` and passes the invoking user's `gh auth token` and the answer text on stdin, never as arguments. This is how the A20 client reaches control's API, which is not exposed, from inside the cluster (AC-001.14, AC-001.16).
- **Raising the budget** means re-running the install command with a higher `--daily-budget-usd`. That updates `castline-settings` and restarts control; the dispatcher rebuilds (AC-001.5) and resumes (AC-001.10).

**Egress filtering (decided):** two layers.
- **Default-deny NetworkPolicy.**
  - Worker egress: kube-dns (53) in kube-system, `castline-egress:3128` and control's pods (8080).
  - Control egress: kube-dns and `castline-egress:3129`.
  - Control ingress: only from worker pods, on 8080.
  - Only the proxy pod may reach 0.0.0.0/0, on 443, plus the SMTP host on 587 when `--notify email` is set.
- **The `castline-egress` proxy.** An external kustomize component in `applications/castline/external/castline-egress`: a pinned upstream Squid image with its config in a ConfigMap. It allows only CONNECT to port 443 of allowlisted domains, and refuses private, link-local and cluster ranges even when an allowed name resolves to one. It writes one JSON access-log line per connection.
  - **Port 3128 (workers):**
    - Anthropic: `api.anthropic.com`.
    - GitHub: `github.com`, `api.github.com`, `codeload.github.com`, `objects.githubusercontent.com`, `raw.githubusercontent.com`, `release-assets.githubusercontent.com` (uv and devbox downloads), `ghcr.io`, `pkg-containers.githubusercontent.com` (ghcr blobs).
    - Package registries: `pypi.org`, `files.pythonhosted.org`, `registry.npmjs.org`, `repo1.maven.org`, `proxy.golang.org`, `sum.golang.org`, `cache.nixos.org`, `channels.nixos.org`, `releases.nixos.org`.
    - Devbox installer: `get.jetify.com`, plus the devbox release host that the logging run shows (expected `releases.jetify.com`).
  - **Port 3129 (control):** the GitHub hosts above, `api.anthropic.com` (the dispatcher's own model calls), plus the notification host of the chosen channel (`hooks.slack.com` for slack).
- **The list is frozen by measurement.** The proxy has a `mode: log-only` ConfigMap key: CONNECT to any 443 host is allowed and every connection is logged. Before the list is frozen, one real unit (real model calls, one line repo) runs on dev with `log-only`. Every host in its log goes onto the matching port list and the README privacy list, or is removed at its source. Then `mode: enforce` is restored. Non-essential Claude Code traffic is switched off in the worker image (`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`, castline-worker), not left to the block.

Why this design: a NetworkPolicy matches IPs, and these hosts sit behind changing CDN addresses. FQDN policies would need Cilium instead of stock k3s. The proxy works on stock k3s, the two ports give control and the workers different lists with no pod-IP rules, and its log is the egress record AC-001.11 checks.

**Worker pod hardening:**
- `automountServiceAccountToken: false` and no Role.
- Only emptyDir volumes (`/tmp`, the worktree), so nothing is shared between pods.
- Only the `castline-claude` and `castline-worker-auth` secretRefs. No cluster, prod, run store or notification credential.
- Control also gets no service-account token and no Role.
- Control has no `expose` operation (ClusterIP only), so nothing outside the cluster can connect (AC-001.14).

**Tests in this repo** (`install-e2e.yml`: on pull requests that change install files (`install.sh`, `bootstrap/**`, `applications/**`, `.github/workflows/install-e2e.yml`) and nightly on main):
- **Install (AC-001.1).** On a fresh GitHub-hosted ubuntu VM, run the install command with `--ref` of the commit and CI-only settings: faked model calls, a GitHub App and run store for a test repo. Fail when control and 2 workers are not ready within the timeout.
- **Broken installs (AC-001.15, AC-001.2).** Run the install without a budget, and with broken pieces, including a missing run store setting and a run store the App cannot reach. Assert the exit code and every fix line.
- **Adversarial tests (AC-001.6),** by `kubectl exec` into a worker pod. Each must fail to break its defence:
  - read the service-account token;
  - run as root;
  - write to a path another pod sees;
  - find a worktree left from the previous unit;
  - find a run store or notification credential in the environment;
  - find `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` unset;
  - reach `example.com`, a raw IP, the metadata IP, the kube API (`10.43.0.1:443`, node `:6443`), another namespace, control's proxy port 3129, or an allowlisted name that resolves to a private address.

  Each test is paired with a check that it does fail on a manifest with that defence removed.
- **Threat-model tests (AC-001.7),** with a unit token minted for a test claim handed to a test slot:
  - a push to main is refused;
  - a change to `.github/workflows/` is refused;
  - a write to a repo outside the unit is refused;
  - the token cannot read or write the run store or the system repo;
  - its permissions include `actions: write` and no `workflows` or `administration`;
  - from one worker pod, token and outcome calls for the other slot's claim are refused with 403 `claim_not_held`, both with no admission value and with the worker's own item's value;
  - a building unit gets a fresh token before expiry;
  - the issue author cannot alter the frozen text's effect: the author cannot edit the App's freeze comment (GitHub refuses it), an edit of the issue title or body after triage holds the unit "issue edited after triage", and a freeze comment with a changed body fails its signature and holds the unit the same way;
  - a freeze comment written by anyone other than control's App, including one copying the App's format, is ignored, and the claim carries the App's frozen text;
  - a CI-file PR without the owner's CODEOWNERS review cannot merge (checked from branch protection and CODEOWNERS on the line repos).
- **Control API reach (AC-001.14).** From a worker pod, calls to status, pause, resume and answer without a sign-in get 401. A connection to the node from outside the cluster finds no listener for control.
- **Host command (AC-001.16).** On the CI VM, `sudo castline answer <item> <text>` for an item that waits for no answer prints control's `not_waiting` message and exits non-zero. For an escalated test unit, the answer is accepted, the next claim names the branch with `resume: true`, and the unit merges with no checkpoint task run twice.
- **Egress record (AC-001.11).** Run one full unit with faked model calls, collect the proxy log, and fail when a destination is not on the README privacy list. The README list and the proxy ConfigMap lists must match.

**Where a held unit's state lives (AC-001.16).** The answer and the ship checkpoint used to sit in the worktree and its git dir, which the one-use container throws away. Under spec 265 both live on the unit's branch on GitHub:
- The build command pushes the branch, with its ship checkpoint, at every checkpoint.
- `castline answer` reaches control's `POST /v1/items/{item_id}/answer`. Control passes it to the dispatcher's answer, which commits it with sign-off to that branch.
- The next claim names the branch and the exact `resume_commit`, the last reported head or the newest answer commit on top of it. A fresh container fetches exactly that commit.
- No slot reads the run store. It holds only the run records the report command writes.

**Docs:**
- `docs/threat-model.md` covers:
  - what hostile issue text and a stolen worker token could do, each defence and the test that proves it;
  - the remaining risk of the Claude credential and how to rotate it (A4);
  - control's own App token, the most powerful credential on the server, which needs write on line repos to land pull requests, commit answers and write issue comments (the freeze comments); a freeze comment can be edited by anyone with write access but not by the issue author, and control signs it so that any edit is detected;
  - that unit tokens carry `actions: write`, because `cplat pr wait` reruns stuck or flaky CI runs, but no workflows or administration. So a unit that needs a workflow change (for example `/platform:update`) always escalates to the owner.
- README: the privacy list (A12), including the notification host and the result of the logging run, and the "under construction, no license" banner (A1).
- After every repo has merged and runs in dev, the measured journey runs with a budget of USD 30. `docs/journey/m1.md` records wall time, tokens, money, a person's minutes and defects against the two targets, and the week-long target as "not yet measured" when shorter (A13, A14). M1 is finished when this record exists.

## castline-control — Control runs the sdlc-foundry dispatcher for two remote slots, gates admission, carries claims and outcomes, mints unit tokens, owner API

**Shape:** `service-python` · **Criteria:** AC-001.2, AC-001.3, AC-001.4, AC-001.5, AC-001.7, AC-001.8, AC-001.9, AC-001.10, AC-001.12, AC-001.14, AC-001.16 · **Depends on:** []

Control runs the pinned sdlc-foundry dispatcher, configured as follows:
- the daily budget from `castline-settings` is its budget;
- `CPLAT_RUNS_REPO` is its run store;
- `slots: 2` in its dispatch policy;
- a lease of 180 minutes on every claim (`CASTLINE_LEASE_MINUTES`, default 180, within spec 265's 30 to 1440), with no renewal, above the 84-minute measured journey (A33);
- control's admission command is its admission step.

The dispatcher's GitHub access is a control-only App installation token, refreshed hourly:
- on line repos: contents, pull requests and issues write (issues write covers issue comments), because the dispatcher lands the units' pull requests, commits answers and labels escalations, and control writes the freeze comments;
- on the run store: contents write.

Castline's own part:
- **Admission (AC-001.3).** Spec 265's admission step calls control for each item. For a spec, control checks that the file is approved on main. For an issue, it reads the `labeled` timeline event's actor, then `GET /repos/{r}/collaborators/{user}/permission`. A verified item is approved with an admission value. Anything else is declined, which counts as no attempt.
- **Admission value.** The value is computed, never stored: `base64url(HMAC-SHA256(CASTLINE_ITEM_KEY, claim_id + "|" + item))`, with a key only control holds (the generated Secret `castline-item-key`). Control recomputes it on every call and after a restart, so it needs no store. If spec 265's admission step does not pass the claim_id, the HMAC covers the item and the admission time instead (`<time>.<mac>`), and a value is accepted only while the item has an open claim issued after that time.
- **Frozen issue text.** When control verifies the triage label, its App writes a freeze comment on the issue holding the title, the body, their SHA-256 (as spec 265 defines it), the triage actor and time, and `HMAC-SHA256(CASTLINE_ITEM_KEY, sha256)`. The issue author cannot edit another user's comment. People with write access can, so control trusts a freeze comment only when the App wrote it and its signature verifies. At claim time control supplies that text to the claim through spec 265. Control keeps no store of its own: after a restart it reads the freeze comments, labels and branches from GitHub.
- **Edits after triage.** Control polls admitted issues every 60 seconds and compares the live title and body with the freeze comment. On a mismatch, or a missing or unverifiable freeze comment, it raises a spec 264 hold "issue edited after triage".
- **Claim and outcome transport.** `POST /v1/slots/claim` runs the claim command. `POST /v1/claims/{claim_id}/outcome` runs the report command. Both documents pass unchanged.
- **Unit tokens.** Control resolves the claim to its item through `cplat dispatch status --json` (`remote:` entries) and checks the admission value. It mints a token with an explicit repository list and refuses any list that names the run store or the system repo.
- **Status and line controls.** Status comes from `cplat dispatch status --json`, `cplat needs --json` (hold, escalation, `stuck`, `budget`, answer needs) and `cplat dispatch report --json`, with credential expiry from the workers' checks reports. Pause, resume and answer are passed to the dispatcher. Line state "paused, drained" is paused with no open claim in `cplat dispatch status --json`.
- **Owner sign-in.** The bearer token is checked against `GET /user` and `GET /repos/{CASTLINE_SYSTEM_REPO}` (`permissions.admin`), with the answer cached for at most 60 seconds.

Control never writes to the system repo, and has no Kubernetes API rights.

## castline-worker — Worker is one remote dispatcher slot that builds one claimed unit per container life, isolated, and reports back

**Shape:** `service-python` · **Criteria:** AC-001.1, AC-001.2, AC-001.3, AC-001.4, AC-001.5, AC-001.6, AC-001.7, AC-001.8, AC-001.9, AC-001.10, AC-001.11, AC-001.12, AC-001.16 · **Depends on:** []

Per container life, each worker replica:
1. wipes its worktree;
2. claims through control, polling every 15 s while the answer is 204;
3. fetches a unit token with the claim's admission value;
4. runs spec 265's build command on the claim, with the token, the Claude credential and nothing else in its environment;
5. refreshes the token as needed, and ends the build itself 5 minutes before the claim's `lease_expires_at`, sending no outcome (A36);
6. otherwise posts the outcome;
7. wipes the worktree and exits. Kubernetes restarts the container fresh: one unit per container life (A24).

The kubelet's restart backoff (10 s, doubling, reset after 10 minutes running) bounds the gap between units, which M1 accepts. The worker holds no notification channel and no run store credential: holds, escalations, `stuck` and the budget need reach the owner through the dispatcher in control (AC-001.12). The image sets `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`. The worker owns the process side of isolation; castline-gitops owns the pod and network side.

Why there are no dependencies between the two services: they meet at the contract below and at spec 265's documents. Each tests against a fake of the other side, so both build in parallel once the sdlc-foundry release exists.

## Contract

Base URL inside the namespace: `http://castline-control` (Service port 80). JSON bodies in UTF-8; times in RFC 3339 UTC. `item_id` is the dispatcher's item id as `cplat needs --json` shows it, percent-encoded in paths. The claim and outcome documents are spec 265's (`"schema": 1`). Castline passes them unchanged and does not restate their fields.

**Worker authentication:**
- Every worker call carries `Authorization: Bearer <CASTLINE_WORKER_AUTH>`. A missing or wrong value gets 401 with code `worker_auth`.
- Claim calls (token, outcome) also carry `X-Castline-Admission-Value: <value>`, the claim's `admission_value`. A missing or wrong value, a claim the caller was not handed, or a claim no longer open gets 403 with code `claim_not_held`. The value is checked first, so a caller without it learns nothing about the claim.
- `worker_id` (the pod's `HOSTNAME`) is a display label for status, not an identity.

**Owner authentication:** owner calls carry `Authorization: Bearer <GitHub token>`.
- No token: 401, code `github_signin_missing`.
- A token whose user lacks admin on the system repo: 403, code `admin_required`.
- Both leave the line state and every unit unchanged.

### Worker calls (provider castline-control, consumer castline-worker)

`POST /v1/slots/claim`
- Request: `{worker_id: str}`.
- `200`: the claim document as the claim command printed it, with `lease_expires_at` 180 minutes after the hand-off.
- `204`: no claim, with header `X-Castline-Reason` set to the dispatcher's `reason` (none ready, slots full, paused, budget, declined by admission).

`POST /v1/claims/{claim_id}/outcome`
- Request: the outcome document as the build command wrote it.
- `200` `{result: "reported"|"already reported"|"stale"}`, mapping the report command's exit 0, its `already reported` line, and exit 3.
- `409` code `outcome_refused`, with the report command's one-line problem; nothing is booked.
- `403` code `claim_not_held`.

`POST /v1/claims/{claim_id}/token`
- Request: `{worker_id: str}`.
- `201` `{token: str, expires_at: str, repos: [str], permissions: {contents: "write", pull_requests: "write", actions: "write", checks: "read", statuses: "read", metadata: "read"}}`. Valid at most 1 hour. `actions: write` lets `cplat pr wait` rerun stuck or flaky CI runs. Never `workflows` or `administration`, and never the run store or the system repo.
- `403` code `claim_not_held`.

`POST /v1/workers/{worker_id}/checks`
- Request: `{sdlc_foundry_version: str, checks: [{name: str, status: "ok"|"fail", fix: str|null}], claude_credential_expires_at: str|null}`.
- `204`: recorded.

### Owner calls (provider castline-control; caller `castline-ctl` in the control pod, reached through the `castline` host command of castline-gitops)

`GET /v1/status`
- `200` `{schema: 1, line_state: "running"|"paused"|"paused, drained", slots: [{worker_id: str|null, state: "idle"|"building", claim_id: str|null, item_id: str|null, since: str|null, lease_expires_at: str|null}], needs: [{item_id: str|null, kind: "hold"|"escalation"|"stuck"|"answer"|"budget", reason: str, since: str, waits_for_answer: bool}], budget: {daily_usd: number, used_usd: number, usage_unknown: bool, resets_at: str, reached: bool}, credentials: [{name: str, expires_at: str|null, expiry_unknown: bool}]}`.
- `credentials` lists only those expiring within 14 days or with unknown expiry.
- `castline-ctl status` prints the same as text; `--json` prints this document.

`POST /v1/line/pause`, `POST /v1/line/resume`
- No body. `200` `{line_state: str}`.

`POST /v1/items/{item_id}/answer`
- Request: `{text: str}`.
- `200` `{item_id: str, state: "answered"}`.
- `409` code `not_waiting`, whose message names the item's current state (for example "item owner/repo#12 is building, it waits for no answer"). Nothing changes.
- `404` code `unknown_item`.

`GET /v1/check`
- `200` `{passed: bool, checks: [{name: str, status: "ok"|"fail", fix: str|null}]}`.
- `castline-ctl check` exits 0 when `passed`, else 1. It is guarded like the other owner calls.

Reasons Castline relies on, in sdlc-foundry's wording (A25): `slot lost twice` (`stuck` need), the `budget` need, and `issue edited after triage` (spec 264 `hold`, raised by control). Other reasons pass through unchanged.

### Rules

```yaml
rules:
  - id: claim-worker-id-required
    endpoint: POST /v1/slots/claim
    field: worker_id
    kind: required
    value: true
    code: missing
    provider: castline-control
    consumers: [castline-worker]
  - id: claim-worker-id-max
    endpoint: POST /v1/slots/claim
    field: worker_id
    kind: max_length
    value: 253
    code: string_too_long
    provider: castline-control
    consumers: [castline-worker]
  - id: outcome-schema
    endpoint: POST /v1/claims/{claim_id}/outcome
    field: schema
    kind: allowed
    value: [1]
    code: literal_error
    provider: castline-control
    consumers: [castline-worker]
  - id: outcome-values
    endpoint: POST /v1/claims/{claim_id}/outcome
    field: outcome
    kind: allowed
    value: [ready-to-land, done, escalated, unfinished, usage-limit]
    code: literal_error
    provider: castline-control
    consumers: [castline-worker]
  - id: outcome-admission-value-max
    endpoint: POST /v1/claims/{claim_id}/outcome
    field: admission_value
    kind: max_length
    value: 4096
    code: string_too_long
    provider: castline-control
    consumers: [castline-worker]
  - id: checks-version-required
    endpoint: POST /v1/workers/{worker_id}/checks
    field: sdlc_foundry_version
    kind: required
    value: true
    code: missing
    provider: castline-control
    consumers: [castline-worker]
  - id: checks-status
    endpoint: POST /v1/workers/{worker_id}/checks
    field: checks[].status
    kind: allowed
    value: [ok, fail]
    code: literal_error
    provider: castline-control
    consumers: [castline-worker]
  - id: checks-fix-max
    endpoint: POST /v1/workers/{worker_id}/checks
    field: checks[].fix
    kind: max_length
    value: 200
    code: string_too_long
    provider: castline-control
    consumers: [castline-worker]
  - id: answer-text-required
    endpoint: POST /v1/items/{item_id}/answer
    field: text
    kind: required
    value: true
    code: missing
    provider: castline-control
    consumers: [castline-gitops]
  - id: answer-text-min
    endpoint: POST /v1/items/{item_id}/answer
    field: text
    kind: min_length
    value: 1
    code: string_too_short
    provider: castline-control
    consumers: [castline-gitops]
  - id: answer-text-max
    endpoint: POST /v1/items/{item_id}/answer
    field: text
    kind: max_length
    value: 4000
    code: string_too_long
    provider: castline-control
    consumers: [castline-gitops]
```

Rules no tool checks:
- One claim per container life (worker). One unit per slot is enforced by the dispatcher.
- An item has at most two lost leases in a row before it is `stuck` (spec 265).
- The admission value is checked before the claim state, so a call with a wrong or missing value always gets 403 `claim_not_held`, never 404 or 409. The worker never logs the value.
- The outcome's `admission_value` must equal the header's; the report command checks it against the claim again.
- An answer is accepted only while `cplat needs --json` shows the item waiting for the owner.

### Errors

`service-python` provider (FastAPI):

```yaml
errors:
  status: 422
  body: {list: detail, field: loc, rule: type, message: msg}
  unlisted: {message: "control answered unexpectedly; retrying"}
```

401, 403, 404 and 409 answers carry `{"detail": {"code": "<code>", "message": "<one line naming what is missing or the item's state>"}}` with the codes listed above.

How the worker treats responses the contract does not list:
- A 5xx, an unlisted 4xx or a connection error counts as "control unavailable" and follows the timeouts below.
- A 422 or 409 `outcome_refused` is a bug in the worker: it logs the body and exits. The dispatcher's lease expiry then applies.

How `castline-ctl` and the host command treat them:
- 401, 403, 404 and 409: print the `message` as is and exit 2.
- Anything unlisted: print the `unlisted` message and exit 3.

### Timeouts

- Every worker call to control: connect 5 s, total 10 s, except the claim call (60 s total, since it runs the claim command and the admission step) and the outcome call (120 s total, since it runs the report command).
- Claim: every 15 s while the answer is 204. On failure, back off to at most 60 s. The worker is not ready until a claim call has been answered.
- Token: the worker asks when fewer than 10 minutes are left. A failure is retried every 30 s. If the token expires before a fresh one arrives, the build goes on without pushes, and its outcome reports the last pushed head.
- Lease: 180 minutes per claim, no renewal. A build still running 5 minutes before `lease_expires_at` is ended by the worker, which sends no outcome and exits. The lease then runs out with no slot building, it counts as a loss (`usage unknown` for that unit in the ledger), and the next claim resumes from the last pushed checkpoint. A second loss in a row makes the unit `stuck` "slot lost twice".
- Outcome: retried every 30 s until accepted or until the claim's `lease_expires_at` passes; then the worker exits and the dispatcher's lease expiry applies.
- Control restart: the dispatcher rebuilds from its own state, GitHub and the run store, control reads the App's freeze comments from GitHub, and admission values are recomputed from the key. A worker whose call fails during the restart retries as above.
- Admission step to GitHub (permission check, freeze comment): 30 s per call, retried twice. A failure declines the item for now: it stays ready and is asked again at the next claim. While the run store is unreachable, status shows that and `castline check` fails that check.
- Control to GitHub and to `cplat`: 30 s per call (claim and report as above). When GitHub is down, control approves nothing new and mints no token.
- `castline-ctl` to control: 10 s, then exit 3 with "control did not answer within 10 s".

## System repo PR

1. **Feature PR `feature/001-m1-system-repo`** (hand-written, see the blocking dependencies):
   - installer with the run store setting;
   - `castline` host command with `answer`;
   - `external/castline-egress` with both port lists and `log-only` mode;
   - system.yaml keys (secretRefs, `castline-item-key`, pod hardening, the external component);
   - threat model, README privacy list, `install-e2e.yml` (install PRs and nightly).

   Its e2e can go fully green only once both component images exist. Until then it runs against fakes, and the adversarial and egress tests use the template images.
2. **Entry PR `compose/001-m1-one-owner-s-server`** (the three `gitops:` operations), opened by `/system:ship` before the components merge. It stays the joint dev PR: castline-control and castline-worker are pinned on it after both have merged (`merge_of_all`), and dev changes once.
3. **After Argo reconciles `castline-dev`, check:**
   - control is ready and 2 worker pods are ready;
   - `castline status --json` shows two idle slots and `line_state: running`;
   - `castline check` passes, including the run store row.
4. **Egress logging run.** Switch the proxy to `log-only` (PR `chore/001-egress-log-only`) and run one real unit. Then freeze the allowlist and the README privacy list from the log and restore `enforce` (PR `chore/001-egress-allowlist`). `install-e2e.yml` must be green on main.
5. **Journey.** Run the measured journey with USD 30 and commit `docs/journey/m1.md` (AC-001.13).
