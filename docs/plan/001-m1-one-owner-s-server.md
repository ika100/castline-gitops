---
plan_id: 001-m1-one-owner-s-server
spec: 001-m1-one-owner-s-server
feature: "M1: one owner's server: control runs the sdlc-foundry dispatcher with two isolated remote worker slots, one-command k3s install, tested threat model"
gitops_app: ika100/castline-gitops
status: draft
repos:
  - id: castline-gitops
    shape: system
    summary: Install, isolation, host command and proof for the owner's server
    acs: [AC-001.1, AC-001.2, AC-001.6, AC-001.7, AC-001.11, AC-001.13, AC-001.14, AC-001.15, AC-001.16]
    order: before-merge
    gitops:
      - {replicas: 2, component: castline-worker, instance: dev}
      - {env: {CASTLINE_CONTROL_URL: 'http://castline-control', HTTPS_PROXY: 'http://castline-egress:3128', NO_PROXY: 'castline-control,localhost,127.0.0.1'}, component: castline-worker}
      - {env: {CASTLINE_SYSTEM_REPO: 'ika100/castline-gitops', HTTPS_PROXY: 'http://castline-egress:3129', NO_PROXY: 'localhost,127.0.0.1'}, component: castline-control}
    arguments: |
      Beyond these operations the feature PR carries hand-written files (see the castline-gitops section of the body):
      install.sh and the `castline` host command (status, pause, drain, resume, answer, check); external/castline-egress
      (Squid allowlist proxy with a log-only mode, NetworkPolicies of workers, control and the proxy); system.yaml: worker
      pod hardening, secretRefs castline-settings (incl. the run store and the state repo, control only), castline-claude,
      castline-github-app, castline-worker-auth, a generated castline-item-key (control only), castline-egress registered as
      external component; docs/threat-model.md; README privacy list; .github/workflows/install-e2e.yml with the
      adversarial, threat-model and egress-record tests; docs/journey/ (record written after the build).
    depends_on: []
    done: false
  - id: castline-control
    shape: service-python
    summary: Control runs the sdlc-foundry dispatcher for two remote slots, admits verified items, mints item tokens, owner API
    acs: [AC-001.2, AC-001.3, AC-001.4, AC-001.5, AC-001.7, AC-001.8, AC-001.9, AC-001.10, AC-001.12, AC-001.14, AC-001.16]
    criteria:
      - "Given a repo on the line, when an item reaches the dispatcher's hand-off, then control admits only a spec approved on main or an issue whose triage label was applied by a user GitHub reports with write, maintain or admin permission, records that issue's title and body with their SHA-256 in the private state repo at admission, and declines every other item so it is never handed to a slot and no unit exists for it (system AC-001.3)"
      - "Given an admitted issue item, when its live title or body no longer matches the frozen SHA-256, then control raises one sdlc-foundry hold of need kind `hold` with the reason \"issue edited after triage\" for that item, and GET /v1/items/{item_id}/issue keeps answering only the frozen text and its SHA-256, never the live issue (system AC-001.3, AC-001.12)"
      - "Given two admitted items and 2 registered slots, when control runs unattended, then the sdlc-foundry dispatcher in control hands one item to each slot through the sdlc-foundry remote-slot behaviour configured with a 5-minute loss limit and one retry, an item lost twice is held with the reason \"worker lost twice\", and control itself chooses no item, keeps no lease, heartbeat or retry state and runs no scheduler of its own (system AC-001.4, AC-001.5)"
      - "Given control killed while slots build, when it restarts, then the dispatcher rebuilds its state from GitHub and the run store named by CPLAT_RUNS_REPO, control rebuilds admissions from the state repo, and no started item is lost or handed to a second slot; only control holds the run store credential and writes to it (system AC-001.5)"
      - "Given an item handed to a slot, when the slot calls POST /v1/items/{item_id}/token with that item's secret, then control answers 201 with a GitHub App installation token for exactly that item's repos (never the run store, the state repo or the system repo) with contents, pull requests and actions write, checks, statuses and metadata read, no workflows and no administration, valid at most 1 hour; a token or issue call for an item the slot was not given, with a missing or wrong secret, or for an item no longer on that slot gets 403 item_not_held and no token (system AC-001.7)"
      - "Given a running server, when a signed-in admin calls GET /v1/status or runs `castline-ctl status` with or without `--json`, then it shows the line state, each slot as idle or its item and since when (from the dispatcher's remote-slot state), every held item with its reason, today's spend from the dispatcher's ledger including each slot's reported cost against the daily budget in USD, and every credential that expires within 14 days with its date or \"expiry unknown\" (system AC-001.8, AC-001.9)"
      - "Given an admin's POST /v1/line/pause, /drain or /resume, when control passes it to the dispatcher, then pause hands out nothing new and holds running items \"paused\" at their next step with no notification, drain lets them finish and turns drained, and resume hands held-by-pause and ready items out again; given the daily budget setting passed to the dispatcher, reaching it in the ledger hands out nothing new and holds running items \"budget reached\", each notified once through the hold need, until 00:00 UTC or a raised budget; control keeps no line or budget state of its own (system AC-001.9, AC-001.10, AC-001.12)"
      - "Given any hold or escalation, when it happens, then the owner's notification is sdlc-foundry's, sent from control through the configured channel once per item and reason, a repeat sends nothing, and control sends no notification kind of its own and none for a start, a merge or a \"paused\" hold (system AC-001.12)"
      - "Given the calls status, pause, drain, resume and answer, when a caller sends no GitHub bearer token it gets 401 github_signin_missing, and with a token of a user without admin on the system repo 403 admin_required, each naming what is missing and leaving the line state and every item unchanged; a signed-in admin of the system repo is served (system AC-001.14)"
      - "Given an item held \"paused\" or \"budget reached\", escalated or held waiting for the owner, when an admin's POST /v1/items/{item_id}/answer reaches control for an item waiting for the owner, then control passes the text to the dispatcher and answers 200, the dispatcher hands the item out again with its preserved branch, its checkpoint from the run store and the answer, and an answer for an item waiting for no answer gets 409 not_waiting naming the item's state with nothing changed (system AC-001.16)"
      - "Given `castline-ctl check`, when it runs, then it lists in one run every failing check (GitHub App key, App installed on each line repo, the run store setting present and the store private and writable by control, the state repo private and writable by control, branch protection on main, secret scanning and push protection, the daily budget setting, and each worker's reported Claude credential and allowlisted-host checks), each with a one-line fix, and exits 1; with every check passing it prints \"all checks passed\" and exits 0 (system AC-001.2)"
    arguments: |
      Builds only after the sdlc-foundry release with specs 262, 263, 264 and the remote-slot behaviour; pin that release
      in the image. Reads sdlc-foundry only through `cplat ... --json` outputs and its plugins, never its modules or state
      files. No Kubernetes API rights. `castline-ctl` ships in the control image and calls http://localhost:8080 inside
      the pod; the owner reaches it with the `castline` host command of castline-gitops (kubectl exec).
    depends_on: []
    done: false
  - id: castline-worker
    shape: service-python
    summary: Worker is one remote dispatcher slot that builds one item per container life, isolated, and reports back
    acs: [AC-001.1, AC-001.2, AC-001.3, AC-001.4, AC-001.5, AC-001.6, AC-001.7, AC-001.8, AC-001.9, AC-001.10, AC-001.11, AC-001.12, AC-001.16]
    criteria:
      - "Given a started worker container, when it has registered with the dispatcher in control as a remote slot, then it reports ready, builds at most one item per container life with the sdlc-foundry release pinned in its image, and exits after reporting merged, escalated or held so that the next item gets a fresh container (system AC-001.1, AC-001.4)"
      - "Given an item in progress, when the slot cannot reach control for 4 minutes, then it stops the build and exits without an outcome, so that the dispatcher's 5-minute loss limit never finds it still building and the retry never runs beside it (system AC-001.5)"
      - "Given a stop from the dispatcher for \"paused\" or \"budget reached\", or a run that holds or escalates, when the build reaches its next step, then the worker pushes the work branch with the item token, reports held or escalated with the reason, the cost in USD and the run record with its checkpoint back to the dispatcher, wipes the worktree and exits; without a stop the build finishes (system AC-001.9, AC-001.10, AC-001.16)"
      - "Given an item handed out again after a hold, when the worker receives it with its branch, checkpoint and any owner answer, then it checks out the preserved branch, restores the checkpoint into its fresh worktree, hands the answer to the build, and no step the checkpoint marks finished runs again (system AC-001.16)"
      - "Given an item token that expires in less than 10 minutes, when the build still runs, then the worker gets a fresh one from POST /v1/items/{item_id}/token and the build continues with it; every Castline call carries that item's secret, which the worker keeps only in memory; for an issue item the build gets only the text from GET /v1/items/{item_id}/issue and the worker never calls GitHub for the live issue (system AC-001.3, AC-001.7)"
      - "Given a worker container, when it is inspected, then it runs as uid 10001 and never as root, finds no service-account token under /var/run/secrets/kubernetes.io/serviceaccount, holds no cluster, prod, run store or notification credential, and wipes its worktree before it exits and again before it takes an item; a test fails for each of these when the defence is removed (system AC-001.6)"
      - "Given the worker's outbound calls, when it reaches Anthropic, GitHub or a package registry, then every call goes through HTTPS_PROXY, the image sets CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1, and no call goes to the Castline project (system AC-001.6, AC-001.11)"
      - "Given a started worker, when it calls POST /v1/workers/{worker_id}/checks at start and every 10 minutes, then it reports its pod-local checks (Claude credential present for the auth mode setting, an HTTPS request through the proxy to api.anthropic.com and to github.com) each as ok or fail with a one-line fix, and the Claude credential's expiry date or null when it cannot read one (system AC-001.2, AC-001.8)"
      - "Given a run on the slot that merges, holds or escalates, when it ends, then the outcome, its cost in USD and its run record go back to the dispatcher in control, which records the cost in its ledger and raises any notification, and the worker sends no notification of its own (system AC-001.8, AC-001.10, AC-001.12)"
    arguments: |
      Builds only after the sdlc-foundry release with specs 262, 263, 264 and the remote-slot behaviour; pin that release
      in the image and run its slot side headless (credentials only from the environment). The pod manifest,
      NetworkPolicy and the adversarial cluster tests are castline-gitops's; this repo's tests cover what the process does.
    depends_on: []
    done: false
gitops_pin:
  - service: castline-control
    overlay: dev
    apply_after: merge_of_all
    note: control and worker only work together (dispatcher and its remote slots); dev changes once, in the spec's joint dev PR
  - service: castline-worker
    overlay: dev
    apply_after: merge_of_all
    note: two replicas from the entry; pinned with control so that no slot runs against an old control
---

## Decomposition

Three repos, no new ones. castline-control hosts the real sdlc-foundry dispatcher (spec 262) and Castline's guard around it: admission of verified owner actions, the frozen issue text, per-item secrets and item tokens, and the owner API. castline-worker is one remote slot of that dispatcher. castline-gitops owns everything that is cluster, network, install, host command, threat model and proof. Leasing, liveness, the 5-minute loss, the one retry, the budget stop, pause and drain, resume and notifications are sdlc-foundry's. Castline adds no scheduler, lease, retry, budget or notification logic of its own (non-goal).

## Blocking dependencies

The component repos pin one sdlc-foundry release that contains all four of the behaviours below. `/system:ship` must not start castline-control or castline-worker before that release exists. The remote-slot spec and spec 264 have no spec file yet.

- **Unattended dispatcher (sdlc-foundry spec 262).** It runs without a person. It has line controls: pause holds running items "paused" at their next step and sends no notification; drain lets them finish; resume hands held-by-pause items out again. It has a daily USD budget stop with a 00:00 UTC reset that holds running items "budget reached" instead of failing them. It rebuilds its state after a restart from GitHub and the run store (CPLAT_RUNS_REPO). It accepts an owner answer for an item that waits for one.
- **Versioned public `cplat` JSON outputs (spec 263).** Control reads only these: `needs`, `dispatch status` (including the remote-slot state), `dispatch report` (the ledger) and `runs`.
- **Caller-raised holds (spec 264).** A caller such as control raises a hold on an item. It becomes a need of kind `hold` and gets one notification per item and reason through the configured channels; a repeat sends nothing. The dispatcher's own "budget reached" and "worker lost twice" holds go out the same way.
- **Remote slot (spec not yet written).** It runs one dispatcher item on a slot that lives elsewhere and reports outcome, cost and run record back. M1 relies on these behaviours, not on a command name:
  - a liveness signal, a loss limit Castline sets to 5 minutes, one retry, then a hold with the reason "worker lost twice";
  - the cost goes into the dispatcher's ledger, and the run record goes into the run store through the dispatcher, so the slot never holds the store's credential;
  - the host has an admission step before each hand-off: it either issues the item's credential (control's per-item secret) or declines the item, and a declined item is not handed out and counts as no attempt;
  - the slot side builds an issue item from text the host supplies, not from the live issue;
  - a stop from pause or the budget reaches the slot at its next step;
  - the run record carries the checkpoint. When an item is handed out again, the hand-off carries the preserved branch, the checkpoint and any owner answer to the new slot.

  If the written spec leaves out admission or host-supplied issue text, AC-001.3 cannot be met without Castline logic beside the dispatcher. That goes back to the user, not into a workaround.
- **The system repo entry is more than data.** `cplat system ship entry apply` runs only the three `gitops:` operations. AC-001.1, .2, .6, .7, .11, .14, .15 and .16 also need hand-written files in this repo: the installer, the host command, an external kustomize package, system.yaml keys that no operation sets, docs and a CI workflow. They are built and reviewed like code in the feature PR `feature/001-m1-system-repo`, which merges before the joint dev PR lands. AC-001.13, the journey, comes only after everything has merged.

## castline-gitops — Install, isolation, host command and proof for the owner's server

**Shape:** `system` · **Criteria:** AC-001.1, AC-001.2, AC-001.6, AC-001.7, AC-001.11, AC-001.13, AC-001.14, AC-001.15, AC-001.16 · **Depends on:** []

**k3s install method (decided):**
- `install.sh` runs the official k3s script from `https://get.k3s.io`, pinned through `INSTALL_K3S_VERSION` and checked against the SHA-256 it carries.
- k3s keeps its defaults: flannel, plus the embedded kube-router network policy controller, which enforces the NetworkPolicies below. It runs with `--secrets-encryption` and `--write-kubeconfig-mode 600`.
- Argo CD comes from its pinned upstream `install.yaml`. `bootstrap/castline-root.yaml` points Argo at the system repo, which reconciles the `dev` instance (`castline-dev`).
- This is the vendor's supported path on any systemd Linux. It needs no Docker, Helm or extra CNI.

**Install command:** `curl -fsSL https://raw.githubusercontent.com/<system-repo>/main/install.sh | sudo sh -s -- --daily-budget-usd <n> --claude-auth subscription|api-key --claude-credential-file <f> --github-app-id <id> --github-app-key-file <f> --system-repo <owner/repo> --runs-repo <owner/repo> --state-repo <owner/repo> --repos <owner/a,...> --notify github|slack|email [--ref <sha>]`.
- **Settings are validated before anything is installed.** A missing `--daily-budget-usd` stops the install with a one-line fix and exit 1; there is no default (AC-001.15). A missing `--runs-repo` or `--state-repo`, either one equal to the system repo or a line repo, or the two equal to each other, stops it the same way.
- **The owner creates both private repos; the installer does not.** The App cannot create repos in a user account, and the installer carries no personal credential. The install check names a missing, public or unreachable store with the fix `gh repo create <owner/repo> --private`, then add it to the App's installation (AC-001.2).
- **Secrets it creates:**
  - `castline-settings`: budget, repos, run store, state repo, notification channel; control only;
  - `castline-claude`: workers only;
  - `castline-github-app`: control only;
  - `castline-worker-auth`: a random bearer shared by control and the workers.
  - The entry also declares `castline-item-key` as `generate: [CASTLINE_ITEM_KEY]` on control.
- It waits until control and 2 worker pods are ready, then runs `castline check` (AC-001.2).
- **Host command.** It installs `/usr/local/bin/castline`, which offers `castline status|pause|drain|resume|check [--json]` and `castline answer <item> <text>`. Each runs as `sudo castline ...`, since the k3s kubeconfig is root-only. The command runs `kubectl exec -i -n castline-dev deploy/castline-control -- castline-ctl ...` and passes the invoking user's `gh auth token` and the answer text on stdin, never as arguments. This is how the A20 client reaches control's API, which is not exposed, from inside the cluster (AC-001.14, AC-001.16).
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
  - **Port 3129 (control):** the GitHub hosts above, plus the notification host of the chosen channel (`hooks.slack.com` for slack).
- **The list is frozen by measurement.** The proxy has a `mode: log-only` ConfigMap key: CONNECT to any 443 host is allowed and every connection is logged. Before the list is frozen, one real unit (real model calls, one line repo) runs on dev with `log-only`. Every host in its log goes onto the matching port list and the README privacy list, or is removed at its source. Then `mode: enforce` is restored. Non-essential Claude Code traffic is switched off in the worker image (`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`, castline-worker), not left to the block.

Why this design: a NetworkPolicy matches IPs, and these hosts sit behind changing CDN addresses. FQDN policies would need Cilium instead of stock k3s. The proxy works on stock k3s, the two ports give control and the workers different lists with no pod-IP rules, and its log is the egress record AC-001.11 checks.

**Worker pod hardening:**
- `automountServiceAccountToken: false` and no Role.
- Only emptyDir volumes (`/tmp`, the worktree), so nothing is shared between pods.
- Only the `castline-claude` and `castline-worker-auth` secretRefs. No cluster, prod, run store, state repo or notification credential.
- Control also gets no service-account token and no Role.
- Control has no `expose` operation (ClusterIP only), so nothing outside the cluster can connect (AC-001.14).

**Tests in this repo** (`install-e2e.yml`: on pull requests that change install files (`install.sh`, `bootstrap/**`, `applications/**`, `.github/workflows/install-e2e.yml`) and nightly on main):
- **Install (AC-001.1).** On a fresh GitHub-hosted ubuntu VM, run the install command with `--ref` of the commit and CI-only settings: faked model calls, a GitHub App and run store for a test repo. Fail when control and 2 workers are not ready within the timeout.
- **Broken installs (AC-001.15, AC-001.2).** Run the install without a budget, and with broken pieces, including a missing run store setting and a run store the App cannot reach. Assert the exit code and every fix line.
- **Adversarial tests (AC-001.6),** by `kubectl exec` into a worker pod. Each must fail to break its defence:
  - read the service-account token;
  - run as root;
  - write to a path another pod sees;
  - find a worktree left from the previous item;
  - find a run store, state repo or notification credential in the environment;
  - find `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` unset;
  - reach `example.com`, a raw IP, the metadata IP, the kube API (`10.43.0.1:443`, node `:6443`), another namespace, control's proxy port 3129, or an allowlisted name that resolves to a private address.

  Each test is paired with a check that it does fail on a manifest with that defence removed.
- **Threat-model tests (AC-001.7),** with an item token minted for a test item handed to a test slot:
  - a push to main is refused;
  - a change to `.github/workflows/` is refused;
  - a write to a repo outside the item is refused;
  - the token cannot read or write the run store, the state repo or the system repo;
  - its permissions include `actions: write` and no `workflows` or `administration`;
  - from one worker pod, token and issue calls for the other slot's item are refused with 403 `item_not_held`, both with no item secret and with a wrong one;
  - a building item gets a fresh token before expiry;
  - a CI-file PR without the owner's CODEOWNERS review cannot merge (checked from branch protection and CODEOWNERS on the line repos).
- **Control API reach (AC-001.14).** From a worker pod, calls to status, pause, drain, resume and answer without a sign-in get 401. A connection to the node from outside the cluster finds no listener for control.
- **Host command (AC-001.16).** On the CI VM, `sudo castline answer <item> <text>` for an item that waits for no answer prints control's `not_waiting` message and exits non-zero. For a held test item, the answer is accepted and the item is handed out again.
- **Egress record (AC-001.11).** Run one full unit with faked model calls, collect the proxy log, and fail when a destination is not on the README privacy list. The README list and the proxy ConfigMap lists must match.

**Where a held unit's state lives (AC-001.16).** The answer and the ship checkpoint used to sit in the worktree and its git dir, which the one-use container throws away. They now live as follows:
- The **branch** is pushed to the line repo by the slot before it stops.
- The **checkpoint** travels in the run record the slot reports back. The dispatcher in control writes it to the private run store (CPLAT_RUNS_REPO).
- The **answer** goes from `castline answer` to control's `POST /v1/items/{item_id}/answer` and into the dispatcher, which keeps it with the item in the run store.
- **The next container** gets all three in the remote-slot hand-off from control. It checks out the branch and restores the checkpoint into its fresh worktree. It never reads the run store.

**Docs:**
- `docs/threat-model.md` covers:
  - what hostile issue text and a stolen worker token could do, each defence and the test that proves it;
  - the remaining risk of the Claude credential and how to rotate it (A4);
  - that item tokens carry `actions: write`, because `cplat pr wait` reruns stuck or flaky CI runs, but no workflows or administration. So a unit that needs a workflow change (for example `/platform:update`) always escalates to the owner.
- README: the privacy list (A12), including the notification host and the result of the logging run, and the "under construction, no license" banner (A1).
- After every repo has merged and runs in dev, the measured journey runs with a budget of USD 30. `docs/journey/m1.md` records wall time, tokens, money, a person's minutes and defects against the two targets, and the week-long target as "not yet measured" when shorter (A13, A14). M1 is finished when this record exists.

## castline-control — Control runs the sdlc-foundry dispatcher for two remote slots, admits verified items, mints item tokens, owner API

**Shape:** `service-python` · **Criteria:** AC-001.2, AC-001.3, AC-001.4, AC-001.5, AC-001.7, AC-001.8, AC-001.9, AC-001.10, AC-001.12, AC-001.14, AC-001.16 · **Depends on:** []

Control runs the pinned sdlc-foundry dispatcher, configured as follows:
- the two workers are its remote slots, with a 5-minute loss limit and one retry;
- the daily budget from `castline-settings` is its budget;
- `CPLAT_RUNS_REPO` from `castline-settings` is its run store;
- its GitHub access is a control-only App installation token (line repos read, run store and state repo contents write), refreshed hourly.

Castline's own part is the guard around the hand-off:
- **Admission (AC-001.3).** At the remote-slot admission step, control checks the owner action in GitHub. For a spec, the file is approved on main. For an issue, it reads the `labeled` timeline event's actor, then `GET /repos/{r}/collaborators/{user}/permission`. Control then issues the item's secret or declines the item.
- **Frozen issue text.** Admission records the issue's title, body, SHA-256 and the triage record in the private state repo (`--state-repo`). That is the only Castline state left, kept because a resumed item needs its frozen text after any restart.
- **Edits after triage.** Control polls admitted issues every 60 seconds. On a mismatch it raises a spec 264 hold "issue edited after triage".
- **Per-item secret.** The secret is `base64url(HMAC-SHA256(CASTLINE_ITEM_KEY, item_id + ":" + attempt))`, so it survives a restart without being stored. It is valid only while `cplat dispatch status --json` shows the item on a slot with that attempt.
- **Item tokens.** Control mints them with an explicit repository list. It refuses any list that names the run store, the state repo or the system repo.
- **Status and holds.** Line state, slots and holds come from `cplat dispatch status --json` and `cplat needs --json`. Budget used comes from `cplat dispatch report --json`. Credential expiry comes from the workers' checks reports.
- **Line controls and answers.** Pause, drain, resume and answer are passed to the dispatcher.
- **Owner sign-in.** The bearer token is checked against `GET /user` and `GET /repos/{CASTLINE_SYSTEM_REPO}` (`permissions.admin`), with the answer cached for at most 60 seconds.

Control never writes to the system repo, and has no Kubernetes API rights.

## castline-worker — Worker is one remote dispatcher slot that builds one item per container life, isolated, and reports back

**Shape:** `service-python` · **Criteria:** AC-001.1, AC-001.2, AC-001.3, AC-001.4, AC-001.5, AC-001.6, AC-001.7, AC-001.8, AC-001.9, AC-001.10, AC-001.11, AC-001.12, AC-001.16 · **Depends on:** []

Each worker replica runs the remote-slot side of the pinned sdlc-foundry release, registered with control through `Authorization: Bearer <CASTLINE_WORKER_AUTH>`. Per container life it:
1. takes one item, with that item's secret from the hand-off;
2. fetches an item token, and for an issue item the frozen text, from control;
3. builds in its own worktree, refreshing the token as needed and obeying stops;
4. pushes the branch and reports outcome, cost and run record with its checkpoint;
5. wipes the worktree and exits. Kubernetes restarts the container fresh: one item per container life (A16).

The emptyDir survives a container restart, so the worker also wipes the worktree at start. The kubelet's restart backoff (10 s, doubling, reset after 10 minutes running) bounds the gap between items, which M1 accepts. The worker holds no notification channel and no run store credential: holds and escalations reach the owner through the dispatcher in control (AC-001.12). The image sets `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`. The worker owns the process side of isolation; castline-gitops owns the pod and network side.

Why there are no dependencies between the two services: they meet at the contract below and at the sdlc-foundry remote-slot behaviour. Each tests against a fake of the other side, so both build in parallel once the sdlc-foundry release exists.

## Contract

Base URL inside the namespace: `http://castline-control` (Service port 80). JSON bodies in UTF-8; times in RFC 3339 UTC. `item_id` is the dispatcher's item id as `cplat needs --json` shows it, percent-encoded in paths.

**The remote-slot protocol is sdlc-foundry's.** Hand-off, liveness, stop, outcome, cost, run record, checkpoint and answer travel in that protocol. Control serves it under the prefix `/v1/slot/` behind the worker bearer, and Castline does not restate its messages here. What Castline adds to it:
- the admission step's per-item secret, carried in the hand-off;
- the frozen issue text, given to the slot side as the item's issue text;
- the loss limit of 300 s and one retry.

**Worker authentication:**
- Every worker call carries `Authorization: Bearer <CASTLINE_WORKER_AUTH>`. A missing or wrong value gets 401 with code `worker_auth`.
- Item calls also carry `X-Castline-Item-Secret: <secret>`. A missing or wrong secret, an item the caller was not handed, or an item no longer on a slot with that attempt gets 403 with code `item_not_held`. The secret is checked first, so a caller without it learns nothing about the item.
- `worker_id` (the pod's `HOSTNAME`) is a display label for status, not an identity.

**Owner authentication:** owner calls carry `Authorization: Bearer <GitHub token>`.
- No token: 401, code `github_signin_missing`.
- A token whose user lacks admin on the system repo: 403, code `admin_required`.
- Both leave the line state and every item unchanged.

### Worker calls (provider castline-control, consumer castline-worker)

`POST /v1/workers/{worker_id}/checks`
- Request: `{sdlc_foundry_version: str, checks: [{name: str, status: "ok"|"fail", fix: str|null}], claude_credential_expires_at: str|null}`.
- `204`: recorded. The worker sends it at start and every 10 minutes.

`GET /v1/items/{item_id}/issue`
- `200` `{repo: str, number: int, title: str, body: str, sha256: str, frozen_at: str}`, always the text frozen at admission.
- `404` code `not_an_issue`: a spec item.
- `403` code `item_not_held`.

`POST /v1/items/{item_id}/token`
- Request: `{worker_id: str}`.
- `201` `{token: str, expires_at: str, repos: [str], permissions: {contents: "write", pull_requests: "write", actions: "write", checks: "read", statuses: "read", metadata: "read"}}`. Valid at most 1 hour. `actions: write` lets `cplat pr wait` rerun stuck or flaky CI runs. Never `workflows` or `administration`, and never the run store, the state repo or the system repo.
- `403` code `item_not_held`.

### Owner calls (provider castline-control; caller `castline-ctl` in the control pod, reached through the `castline` host command of castline-gitops)

`GET /v1/status`
- `200` `{schema: 1, line_state: "running"|"paused"|"draining"|"drained", slots: [{worker_id: str, state: "idle"|"building", item_id: str|null, since: str|null}], held: [{item_id: str, reason: str, since: str, waits_for_answer: bool}], budget: {daily_usd: number, used_usd: number, resets_at: str, reached: bool}, credentials: [{name: str, expires_at: str|null, expiry_unknown: bool}]}`.
- `credentials` lists only those expiring within 14 days or with unknown expiry.
- `castline-ctl status` prints the same as text; `--json` prints this document.

`POST /v1/line/pause`, `POST /v1/line/drain`, `POST /v1/line/resume`
- No body. `200` `{line_state: str}`.

`POST /v1/items/{item_id}/answer`
- Request: `{text: str}`.
- `200` `{item_id: str, state: "answered"}`. The dispatcher hands the item out again.
- `409` code `not_waiting`, whose message names the item's current state (for example "item owner/repo#12 is building, it waits for no answer"). Nothing changes.
- `404` code `unknown_item`.

`GET /v1/check`
- `200` `{passed: bool, checks: [{name: str, status: "ok"|"fail", fix: str|null}]}`.
- `castline-ctl check` exits 0 when `passed`, else 1. It is guarded like the other owner calls.

Hold reasons Castline relies on (exact strings): `paused`, `budget reached`, `worker lost twice`, `issue edited after triage`. Reasons from sdlc-foundry runs pass through unchanged.

### Rules

```yaml
rules:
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
  - id: token-worker-id-max
    endpoint: POST /v1/items/{item_id}/token
    field: worker_id
    kind: max_length
    value: 253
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
- A slot holds one item at a time (enforced by the dispatcher).
- An item has at most 2 attempts before it is held (remote-slot behaviour).
- The item secret is checked before the item state, so a call with a wrong or missing secret always gets 403 `item_not_held`, never 404. The worker never logs the secret.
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
- A 422 is a bug in the worker: it logs the body and exits without an outcome, so the dispatcher's loss limit and retry apply.

How `castline-ctl` and the host command treat them:
- 401, 403, 404 and 409: print the `message` as is and exit 2.
- Anything unlisted: print the `unlisted` message and exit 3.

### Timeouts

- Every worker call to control: connect 5 s, total 10 s.
- Checks: at start and every 10 minutes. A failure is retried every 30 s, and the worker is not ready until it has registered as a slot.
- Token: the worker asks when fewer than 10 minutes are left. A failure is retried every 30 s. If the token expires before a fresh one arrives, the worker stops at the next step and exits without an outcome.
- Control unreachable for 4 minutes while building: the worker stops the build and exits without an outcome. The dispatcher declares the slot lost at 5 minutes and retries once, so the two never build one item at once.
- Control restart: the dispatcher rebuilds from GitHub and the run store. Item secrets need no stored state (HMAC). A slot that still holds its item goes on according to the remote-slot behaviour.
- Control to the state repo: 30 s per write, retried twice. An admission that cannot be recorded declines the item for now; it stays unadmitted and is retried at the next poll. While the state repo or the run store is unreachable, status shows that and `castline check` fails that check.
- Control to GitHub and to `cplat`: 30 s per call. When GitHub is down, control admits nothing new and mints no token. Building slots keep their current token until it expires.
- `castline-ctl` to control: 10 s, then exit 3 with "control did not answer within 10 s".

## System repo PR

1. **Feature PR `feature/001-m1-system-repo`** (hand-written, see the blocking dependencies):
   - installer with the run store and state repo settings;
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
