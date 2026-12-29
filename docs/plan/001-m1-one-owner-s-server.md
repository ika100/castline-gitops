---
plan_id: 001-m1-one-owner-s-server
spec: 001-m1-one-owner-s-server
feature: 'M1: one owner''s server; new work: the usage limit follows the Claude auth mode (plan stops on a subscription,
  daily USD budget on an API key) in dispatch, status, install check, installer and journey'
gitops_app: ika100/castline-gitops
status: draft
repos:
- id: castline-gitops
  shape: system
  summary: Installer, docs, tests and journey follow the Claude auth mode
  acs:
  - AC-001.1
  - AC-001.6
  - AC-001.7
  - AC-001.11
  - AC-001.14
  - AC-001.16
  - AC-001.17
  - AC-001.22
  - AC-001.23
  - AC-001.25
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
  arguments: 'New work only: see "New work" in the castline-gitops section of the body. The two gitops operations
    are already in

    system.yaml and change nothing; they stay because a system entry needs its list. The rest is hand-written files
    in one

    feature PR: install.sh, tests/static, tests/e2e, install-e2e.yml, README.md, docs/threat-model.md, docs/journey/m1.md.

    '
  depends_on: []
  done: false
- id: castline-control
  shape: service-python
  summary: Usage limit, status and install check follow the Claude auth mode
  acs:
  - AC-001.3
  - AC-001.4
  - AC-001.5
  - AC-001.7
  - AC-001.9
  - AC-001.12
  - AC-001.14
  - AC-001.16
  - AC-001.17
  - AC-001.18
  - AC-001.19
  - AC-001.20
  - AC-001.21
  - AC-001.22
  criteria:
  - 'Given a running server, when a signed-in admin calls GET /v1/status or runs `castline-ctl status` with or without
    `--json`, then it shows the Claude auth mode, the line state ("running", "paused" while units still run, "paused,
    drained" once nothing runs), each slot as idle or its unit and since when, every held, stuck or escalated unit
    with its reason, every hold on new hand-offs in `start_holds` with its reason and end time, the `budget` need
    while it is raised, the usage line of the auth mode only (api-key: `budget` with today''s cost from the dispatcher''s
    ledger against the daily budget, and `plan_usage` null; subscription: `plan_usage`, and `budget` null), and
    every credential that expires within 14 days with its date or "expiry unknown" (system AC-001.21, AC-001.17)
    (replaces AC-001.6)'
  - Given a subscription install, when status is read, then `plan_usage` is taken from the `plan` object of `cplat
    dispatch status --json` and shows the 5-hour window and the weekly usage in percent with the window stop, the
    weekly pace and target, both reset times, and the reading's age and source, where an estimate is marked "estimate"
    and a usage-limit hold "usage-limit message"; a window stop names the 5-hour reset, a weekly stop the weekly
    reset and a usage-limit hold its end time; and the text output shows no dollar figure (system AC-001.18, AC-001.19,
    AC-001.20, AC-001.21)
  - 'Given a subscription install whose line repo has `budget.mode: plan`, when the pinned dispatcher holds starts
    for the window stop, the weekly pace, a usage limit or the first reading, then POST /v1/slots/claim answers
    204 with its reason, with no reading yet exactly one of two ready units is handed out, no `budget` need is raised
    and no notification is sent, and claims are handed out again once the dispatcher''s hold ends, without a restart,
    a call by the owner or any pace, limit or timer state in control (system AC-001.18, AC-001.19, AC-001.20)'
  - Given a slot's outcome, when it is posted, then its `readings` reach the pinned dispatcher unchanged and the
    next status shows them as the newest reading; and when the outcome is `usage-limit`, nothing is handed out until
    its `reset_at`, or for 60 minutes when that is null, the unit does not count as a lost attempt, and the next
    claim for it carries `resume` true with its branch and the reported `head_commit`; both are tested against the
    real `cplat` of the image, not a fake (system AC-001.19, AC-001.20)
  - Given a subscription install whose only plan reading is older than 30 minutes and has no calibration, when two
    units are ready and both slots claim, then exactly one is handed out, the other claim answers 204 with "plan
    usage unknown (waiting for the first reading)", no `budget` need is raised, and a still running usage-limit
    hold keeps both back; the image pins the first sdlc-foundry release that contains the fix of ika100/sdlc-foundry#1795
    and no release up to v6.2.0 (system AC-001.20)
  - Given the auth mode and the budget policy that `cplat dispatch status --json` shows for the line repo, when
    they disagree (subscription with `plan` null or with any daily, monthly or token cap; api-key with a `plan`
    object, or with a daily limit that is not the installed CASTLINE_DAILY_BUDGET_USD), then POST /v1/slots/claim
    answers 204 with the reason "budget policy does not match the install" and runs no claim command, running units
    run to their end, status lists that hold, and hand-offs continue within 2 minutes of the policy being corrected
    on main; control never writes the policy file (system AC-001.17, AC-001.18)
  - 'Given `castline-ctl check`, when it runs, then it lists in one run every failing check, each with a one-line
    fix of at most 200 characters, and exits 1: the Claude auth mode setting (missing or not `subscription` or `api-key`;
    there is no default, and control still starts, is not ready and answers the check), the Claude credential of
    that mode, the GitHub App key, the App installed on each line repo, the run store setting present and the store
    private and writable by control, branch protection on main, secret scanning and push protection, the daily budget
    setting (api-key only), "budget policy" (the agreement of the criterion above, naming the exact `.platform/dispatch.yml`
    keys to set) and each worker''s reported checks; with every check passing, also on a subscription without a
    daily budget, it prints "all checks passed" and exits 0 (system AC-001.22) (replaces AC-001.11)'
  - Given the behaviour built with this repo's spec 001 (admission and frozen issue text, claim and outcome transport,
    lease loss and restart, unit tokens, pause and resume, the daily USD budget of an api-key install, notifications,
    sign-in and answers), when the acceptance tests of its still active criteria run, then they pass with `CASTLINE_CLAUDE_AUTH`
    set (system AC-001.3, AC-001.4, AC-001.5, AC-001.7, AC-001.9, AC-001.12, AC-001.14, AC-001.16, AC-001.17) (guard)
  arguments: 'This is a follow-up to this repo''s done spec 001, not a rebuild: build only the criteria of this
    spec. Files that change:

    settings.py, status_view.py, ctl.py, install_check.py, api/worker.py (the policy agreement before a claim),
    the image''s

    SDLC_FOUNDRY_REF, docs/env-vars.md and docs/project-notes.md (CASTLINE_DAILY_BUDGET_USD is now read, for the
    comparison

    only). Pace, stops, estimates and limit holds are the dispatcher''s; control reads them only from `cplat ...
    --json`.

    '
  depends_on: []
  done: false
- id: castline-worker
  shape: service-python
  summary: Worker requires the Claude auth mode and returns plan readings
  acs:
  - AC-001.1
  - AC-001.3
  - AC-001.4
  - AC-001.5
  - AC-001.6
  - AC-001.7
  - AC-001.9
  - AC-001.11
  - AC-001.12
  - AC-001.16
  - AC-001.17
  - AC-001.18
  - AC-001.19
  - AC-001.20
  - AC-001.21
  - AC-001.22
  criteria:
  - 'Given a started worker, when it reports its checks at start and every 10 minutes, then the report has one more
    check, `claude_auth_mode`: ok when CASTLINE_CLAUDE_AUTH is `subscription` or `api-key`, else fail with a one-line
    fix, and there is no default; with a missing or other value the worker still starts and reports all its checks,
    but is not ready and claims nothing (system AC-001.21, AC-001.22)'
  - Given an outcome document of the build command, when the worker posts it, then the request body is byte for
    byte that document, including `readings` with points for both windows, `readings` null, and `reset_at` and `head_commit`
    of a `usage-limit` outcome, and after a usage limit the worker posts at once and exits without starting another
    session (system AC-001.19, AC-001.20) (guard)
  - Given a subscription install, when the worker starts the build command, then its environment carries the subscription
    credential and no ANTHROPIC_API_KEY, even when the worker's own environment has one, so no unit can fall back
    to paid API usage; on an api-key install it carries only the API key (system AC-001.19) (guard)
  - 'Given the worker image, when it starts, then the sdlc-foundry release it runs and reports as `sdlc_foundry_version`
    is the same release as control''s: the first one that contains the fix of ika100/sdlc-foundry#1795, and none
    up to v6.2.0 (system AC-001.20)'
  - Given the behaviour built with this repo's spec 001 (one unit per container life, lease end, resume, item tokens,
    isolation, proxy use, outcome with cost and run record, and a 204 claim that starts no build while running builds
    go on), when the acceptance tests of its still active criteria run, then they pass with `CASTLINE_CLAUDE_AUTH`
    set (system AC-001.1, AC-001.3, AC-001.4, AC-001.5, AC-001.6, AC-001.7, AC-001.9, AC-001.11, AC-001.12, AC-001.16,
    AC-001.17, AC-001.18) (guard)
  arguments: 'This is a follow-up to this repo''s done spec 001, not a rebuild: build only the criteria of this
    spec. Files that change:

    config.py (no default auth mode), checks.py, the start of worker.py, sdlc-foundry.version. The outcome already
    passes

    through unchanged, so the readings need a test, not code.

    '
  depends_on: []
  done: false
gitops_pin:
- service: castline-control
  overlay: dev
  apply_after: merge_of_all
  note: 'control and worker change together: both images carry the same new sdlc-foundry release; dev changes once'
- service: castline-worker
  overlay: dev
  apply_after: merge_of_all
  note: pinned with control, so that no slot runs another sdlc-foundry release than the dispatcher
---

## What is built and what is new

**Built and merged (2026-12-27, all three repos).** Everything this plan described before the spec amendment of 2026-12-28. The full text of the built criteria is in each component repo's own spec 001 (status done). The sections below still describe the whole system; only the parts under a "New work" heading, and the contract parts listed here, are to be built.

**New (this re-plan).** The usage limit follows the install's Claude auth mode:

| Withdrawn | Replaced by | New work in |
|---|---|---|
| AC-001.2 | AC-001.22 install check | control, worker, gitops |
| AC-001.8 | AC-001.21 status | control, worker (its checks report) |
| AC-001.10 | AC-001.17 USD budget, API key only | control (policy agreement), gitops (docs, drill) |
| AC-001.10 | AC-001.18, AC-001.19, AC-001.20 plan stops, usage-limit hold, readings | control, worker |
| AC-001.13 | AC-001.24, since 2026-12-29 AC-001.25, journey record | gitops |
| AC-001.15 | AC-001.23 installer | gitops |

All other criteria are unchanged and built. Each component repo carries them in one `(guard)` criterion, which asks only that the existing tests stay green. In the `criteria` lists, `(replaces AC-001.<n>)` names a criterion of that repo's own spec 001, not a system criterion. The worker's checks criterion (its own AC-001.8) stays active, because the new check only adds to it.

**Changed in the contract:** the status document (`schema: 2`), one more reason for a 204 claim, the `claude_auth_mode` worker check, the rows of the install check, and the time limit of the agreement check. Everything else in the contract is as built.

## Decomposition

Three repos, no new ones. The new work needs all three: the installer sets the mode, the worker returns the readings, and control shows the usage and checks the policy.

- **castline-control** hosts the real sdlc-foundry dispatcher (spec 262) and Castline's guard around it:
  - the admission gate for verified owner actions, with the frozen issue text;
  - the admission value and unit tokens;
  - the transport of spec 265's claim and outcome documents between the dispatcher and the slots;
  - the owner API.
- **castline-worker** is one remote slot: it runs spec 265's build command on one claim per container life.
- **castline-gitops** owns everything that is cluster, network, install, host command, threat model and proof.

Leasing, retry, `stuck`, the budget need, pause, answers, landing, the ledger, the run store and notifications are sdlc-foundry's. Spec 265 has no network service and leaves the transport to the caller, so control's claim and outcome calls carry its documents unchanged. Castline adds no scheduler, lease, retry, budget or notification logic of its own (non-goal).

**How auth mode and budget policy are kept in agreement (decided).** Two places say how the line is limited: the install (`--claude-auth`, `--daily-budget-usd`, stored in Secrets) and the line repo (`budget` in `.platform/dispatch.yml`, the only one the dispatcher obeys). Castline compares them and never edits the file:
- **Install check.** The row "budget policy" fails and names the keys to set. `install.sh` ends with this check, so a mismatch is seen at install time.
- **Hand-offs stop while they disagree.** Control answers claims with 204 and a reason. A failing check alone would leave a subscription held by a dollar figure (against AC-001.18), or an API-key install spending with no USD cap (against AC-001.17).
- **It also covers the amount.** On an API-key install the file's `usd_per_day` must equal the installed budget. A merged unit that raises the limit in the file therefore stops the line instead of raising the spend.
- This is a yes/no comparison of settings. It does not look at usage, choose items or keep time, so it is no second scheduler.

## Blocking dependencies

**New: a sdlc-foundry release with the fix of ika100/sdlc-foundry#1795.** Up to v6.2.0, mode `plan` holds every start when the last reading is older than 30 minutes and there is no calibration, and on a server nothing ends that hold. In v6.0.0 the same state also raises a `budget` need, so the fix must remove both: the hold and the need (AC-001.20).
- castline-control and castline-worker must not start before that release exists. Each is one ship with one release pin, and the policy agreement would otherwise force subscription installs into a mode that can hang.
- Independent of the release by content: the API-key behaviour, the status document, the install check, and all castline-gitops files. The castline-gitops feature PR can start now.

**Met: the release with specs 262, 263, 264 and 265.** Both images pin v6.0.0 today. What Castline relies on:

- **Unattended dispatcher (spec 262).** Runs without a person; pause, which stops new hand-offs only; daily USD budget with the `budget` need and a 00:00 UTC reset (mode `cost`); plan stops, usage-limit hold and estimates (mode `plan`); rebuild after a restart from GitHub and the run store (CPLAT_RUNS_REPO).
- **Versioned public `cplat` JSON outputs (spec 263).** Control reads `needs`, `dispatch status` (including the `remote:` slot state and the `plan` and `cost` objects), `dispatch report` (the ledger) and `runs`.
- **Caller-raised holds (spec 264).** Used only for the hold Castline raises itself: "issue edited after triage", need kind `hold`, notified once per item and reason.
- **Remote slots (spec 265, approved).** The claim, build and report commands with their documents:
  - the admission step: approve with an opaque value of at most 4096 characters, or decline, and a decline counts as no attempt;
  - the frozen issue text with SHA-256 in the claim, supplied by control;
  - `branch` and `resume_commit` in the claim, with progress and answers on the branch on GitHub;
  - `slot lost twice` as a `stuck` need, and a reached budget as the `budget` need;
  - the run record written to the run store by the report command, so no slot reads or writes the store.

- **The system repo entry is more than data.** `cplat system ship entry apply` runs only the `gitops:` operations. AC-001.1, .6, .7, .11, .14, .16, .22 and .23 also need hand-written files in this repo: the installer, the host command, an external kustomize package, system.yaml keys that no operation sets, docs and a CI workflow. They were built like code in the feature PR `feature/001-m1-system-repo`; the new work goes the same way in `feature/001-auth-mode-budget`. AC-001.25, the journey, comes only after everything has merged.

## castline-gitops — Installer, docs, tests and journey follow the Claude auth mode

**Shape:** `system` · **Criteria:** AC-001.1, AC-001.6, AC-001.7, AC-001.11, AC-001.14, AC-001.16, AC-001.17, AC-001.22, AC-001.23, AC-001.25 · **Depends on:** []

### New work: castline-gitops

- **`install.sh` (AC-001.23).**
  - `--claude-auth` is read first. With `api-key`, a missing or invalid `--daily-budget-usd` stops the install as today.
  - With `subscription`, the budget is not required. When one is given, whatever its value, the installer prints one line, "the daily budget applies only to API-key installs and is ignored", and goes on.
  - On a subscription `CASTLINE_DAILY_BUDGET_USD` is not written to `castline-settings`, and a re-run removes an old one.
  - With the auth mode missing or unknown, only that problem is reported, not the budget. The header and `--help` say when the budget is needed.
- **`tests/static/test-install-validation.sh`.** New cases: subscription without a budget raises no budget problem; subscription with a budget, also an invalid one, gives the warning and no problem; api-key without a budget is refused with its fix. The existing budget cases move to `api-key`.
- **`tests/e2e/broken-check.sh` (AC-001.22).** A second case installs with `--claude-auth subscription` and no budget on the e2e line repo, whose policy is `mode: cost`. The install must end non-zero with the "budget policy" row and its fix, and without a "daily budget setting" row. It reports PENDING until the new control image is pinned. The other e2e runs stay on `api-key` with USD 5, which equals that repo's `usd_per_day`.
- **`README.md`.** The install command for both modes; the matching `.platform/dispatch.yml` for each (`budget: {mode: plan}`, or `budget: {mode: cost, usd_per_day: <n>}`). **Raising the budget** is described wrongly today: it needs the new value in the line repo's `dispatch.yml` on main and the same value in a re-run of the install command.
- **`docs/threat-model.md`.** Usage by Castline is bounded by the USD budget or the plan stops, depending on the mode; a unit that changes the budget policy stops the line.
- **`docs/journey/m1.md` (AC-001.25).**
  - Preparation: the policy file per mode, and usage credits (paid usage beyond the plan) switched off in the Claude account, because no program can read that setting.
  - The install command and the expected status per mode.
  - Drill D5 per mode. API key: lower the budget in both places. Subscription: show a plan stop or usage-limit hold when one occurs, with its reason and end time and no notification; else record "not observed".
  - The record gains the auth mode and the plan usage in percent, and marks money as a list-price estimate on a subscription.
- **Withdrawn ids** in comments and test names (AC-001.2, .8, .10, .13, .15) become their replacements.

### As built: castline-gitops

Where a "New work" line above differs, it wins.

**k3s install method (decided):**
- `install.sh` runs the official k3s script from `https://get.k3s.io`, pinned through `INSTALL_K3S_VERSION` and checked against the SHA-256 it carries.
- k3s keeps its defaults: flannel, plus the embedded kube-router network policy controller, which enforces the NetworkPolicies below. It runs with `--secrets-encryption` and `--write-kubeconfig-mode 600`.
- Argo CD comes from its pinned upstream `install.yaml`. `bootstrap/castline-root.yaml` points Argo at the system repo, which reconciles the `dev` instance (`castline-dev`).
- This is the vendor's supported path on any systemd Linux. It needs no Docker, Helm or extra CNI.

**Install command:** `curl -fsSL https://raw.githubusercontent.com/<system-repo>/main/install.sh | sudo sh -s -- --claude-auth subscription|api-key [--daily-budget-usd <n>, api-key only] --claude-credential-file <f> --github-app-id <id> --github-app-key-file <f> --system-repo <owner/repo> --runs-repo <owner/repo> --repos <owner/a,...> --notify github|slack|email [--ref <sha>]`.
- **Settings are validated before anything is installed.** On an API-key install a missing `--daily-budget-usd` stops the install with a one-line fix and exit 1; there is no default (AC-001.23). A missing `--runs-repo`, or one equal to the system repo or a line repo, stops it the same way.
- **The owner creates the private run store; the installer does not.** The App cannot create repos in a user account, and the installer carries no personal credential. The install check names a missing, public or unreachable run store with the fix `gh repo create <owner/repo> --private`, then add it to the App's installation (AC-001.22).
- **Secrets it creates:**
  - `castline-settings`: budget (API key only), repos, run store, notification channel; control only;
  - `castline-claude`: workers and control (the dispatcher's own model calls; decided 2026-12-26);
  - `castline-github-app`: control only;
  - `castline-worker-auth`: a random bearer shared by control and the workers.
  - The entry also declares `castline-item-key` as `generate: [CASTLINE_ITEM_KEY]` on control.
- It waits until control and 2 worker pods are ready, then runs `castline check` (AC-001.22).
- **Host command.** It installs `/usr/local/bin/castline`, which offers `castline status|pause|resume|check [--json]` and `castline answer <item> <text>`. Each runs as `sudo castline ...`, since the k3s kubeconfig is root-only. The command runs `kubectl exec -i -n castline-dev deploy/castline-control -- castline-ctl ...` and passes the invoking user's `gh auth token` and the answer text on stdin, never as arguments. This is how the A20 client reaches control's API, which is not exposed, from inside the cluster (AC-001.14, AC-001.16).
- **Raising the budget** (API key) means setting the new `usd_per_day` in the line repo's `.platform/dispatch.yml` on main, which the dispatcher enforces, and re-running the install command with the same `--daily-budget-usd`. The dispatcher then resumes (AC-001.17). While the two differ, nothing is handed out.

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
- **Broken installs (AC-001.23, AC-001.22).** Run the API-key install without a budget, and with broken pieces, including a missing run store setting and a run store the App cannot reach. Assert the exit code and every fix line.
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
- After every repo has merged and runs in dev, the measured journey starts at the promotion to prod on the owner's home cluster (AC-001.25) and runs with a budget of USD 30 on an API-key install, or under the plan stops on a subscription. `docs/journey/m1.md` records the auth mode, wall time, tokens, money, plan usage, a person's minutes and defects against the two targets, and the week-long target as "not yet measured" when shorter (A13, A14). M1 is finished when this record exists.

## castline-control — Usage limit, status and install check follow the Claude auth mode

**Shape:** `service-python` · **Criteria:** AC-001.3, AC-001.4, AC-001.5, AC-001.7, AC-001.9, AC-001.12, AC-001.14, AC-001.16, AC-001.17, AC-001.18, AC-001.19, AC-001.20, AC-001.21, AC-001.22 · **Depends on:** []

### New work: castline-control

- **Auth mode (`settings.py`).** `CASTLINE_CLAUDE_AUTH` loses its default and is read as plain text, so that a wrong value is a failing check and not a crash at start.
- **Status (`status_view.py`, `ctl.py`).** The document of the contract below, `schema: 2`. Percentages, stops, pace, resets and source come from `plan` in `cplat dispatch status --json`; control computes only the reading's age and which reset ends a stop.
- **Policy agreement (`api/worker.py`, `install_check.py`).** One function gives the verdict for the claim call, the status hold and the "budget policy" row. It reads `plan`, `cost.limit_usd`, `cost.month_limit_usd` and `tokens.limit` from the same JSON, never the policy file.
- **Install check (`install_check.py`).** Rows for the auth mode and the policy; the daily budget row only with `api-key`; the credential row looks at the credential of the mode, not at either one.
- **Release pin.** `SDLC_FOUNDRY_REF` moves to the release with the fix of ika100/sdlc-foundry#1795.
- **No code expected, but tests against the real `cplat`:** plan stops, the usage-limit hold, the first reading and `readings` booking. The dispatcher does them, and its usage files already sit on control's persistent volume.

### As built: castline-control

Control runs the pinned sdlc-foundry dispatcher, configured as follows:
- its budget is the line repo's `.platform/dispatch.yml`: mode `cost` with `usd_per_day` for an API key, mode `plan` for a subscription. The install's settings are only compared with it (new work);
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

## castline-worker — Worker requires the Claude auth mode and returns plan readings

**Shape:** `service-python` · **Criteria:** AC-001.1, AC-001.3, AC-001.4, AC-001.5, AC-001.6, AC-001.7, AC-001.9, AC-001.11, AC-001.12, AC-001.16, AC-001.17, AC-001.18, AC-001.19, AC-001.20, AC-001.21, AC-001.22 · **Depends on:** []

### New work: castline-worker

- **Auth mode (`config.py`, `checks.py`, `worker.py`).** No default. With a missing or unknown value the worker reports the failing `claude_auth_mode` check and claims nothing.
- **Readings: a test, no code.** The build command puts `readings` into the outcome, and the worker posts the file's bytes unchanged, so they should already reach control. A test pins that, for both windows and for null.
- **Credential of the mode: a test, no code.** The build environment already carries only one credential; a test keeps an API key out of a subscription build.
- **Release pin.** `sdlc-foundry.version` moves to the same release as control.

### As built: castline-worker

Per container life, each worker replica:
1. wipes its worktree;
2. claims through control, polling every 15 s while the answer is 204;
3. fetches a unit token with the claim's admission value;
4. runs spec 265's build command on the claim, with the token, the Claude credential and nothing else in its environment;
5. refreshes the token as needed, and ends the build itself 5 minutes before the claim's `lease_expires_at`, sending no outcome (A36);
6. otherwise posts the outcome;
7. wipes the worktree and exits. Kubernetes restarts the container fresh: one unit per container life (A24).

The kubelet's restart backoff (10 s, doubling, reset after 10 minutes running) bounds the gap between units, which M1 accepts. The worker holds no notification channel and no run store credential: holds, escalations, `stuck` and the budget need reach the owner through the dispatcher in control (AC-001.12). The image sets `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`. The worker owns the process side of isolation; castline-gitops owns the pod and network side.

Why there are no dependencies between the two services: they meet at the contract below and at spec 265's documents. Each tests against a fake of the other side, so both build in parallel once the sdlc-foundry release with the #1795 fix exists.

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
- `204`: no claim, with header `X-Castline-Reason` set to the dispatcher's `reason` (none ready, slots full, paused, budget, declined by admission, a plan stop, a usage limit, waiting for the first reading). Control adds one reason of its own, `budget policy does not match the install: run castline check`; the claim command is then not run.

`POST /v1/claims/{claim_id}/outcome`
- Request: the outcome document as the build command wrote it, byte for byte, including `readings` (object or null) and, for `usage-limit`, `reset_at` (string or null).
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
- Check names: `claude_auth_mode`, `claude_credential`, `proxy_anthropic`, `proxy_github`. With a failing `claude_auth_mode` the worker sends no claim call.

### Owner calls (provider castline-control; caller `castline-ctl` in the control pod, reached through the `castline` host command of castline-gitops)

`GET /v1/status`
- `200` `{schema: 2, auth_mode: "subscription"|"api-key"|null, line_state: "running"|"paused"|"paused, drained", slots: [{worker_id: str|null, state: "idle"|"building", claim_id: str|null, item_id: str|null, since: str|null, lease_expires_at: str|null}], needs: [{item_id: str|null, kind: "hold"|"escalation"|"stuck"|"answer"|"budget", reason: str, since: str, waits_for_answer: bool}], start_holds: [{reason: str, until: str|null}], budget: {daily_usd: number, used_usd: number, usage_unknown: bool, resets_at: str, reached: bool}|null, plan_usage: {source: "reading"|"estimate"|"usage-limit message"|"unknown", read_at: str|null, age_minutes: int|null, five_hour: {used_percent: number|null, stop_percent: number, resets_at: str|null}, week: {used_percent: number|null, pace_percent: number|null, target_percent: number, resets_at: str|null}}|null, credentials: [{name: str, expires_at: str|null, expiry_unknown: bool}]}`.
- `auth_mode` is null when the setting is missing or unknown; `budget` and `plan_usage` are then both null.
- `budget` is null on a subscription and `plan_usage` is null with an API key. `plan_usage` is also null on a subscription whose line repo is not in mode `plan`; the policy hold then says why.
- `plan_usage.source` maps the dispatcher's `limit` to `usage-limit message`; the other values pass unchanged. `age_minutes` counts from `read_at`.
- `start_holds` lists every reason why no new unit, or only one, is handed out: `paused`, `budget` (`until` = 00:00 UTC), the dispatcher's `plan.hold` text, `plan usage unknown (waiting for the first reading)` while `plan.first_reading` is true, any other text the dispatcher gives its `held[]` entries with reason `budget` (such as `usage unknown: <unit>`), and the policy reason above. An empty list means nothing holds hand-offs.
- `until` of a plan hold: `plan.limit_until` when set; else the 5-hour reset when that window is at its stop; else the weekly reset. A weekly pace hold can end earlier, once the usage is behind the pace. It is null for `paused`, the first reading and the policy reason.
- `credentials` lists only those expiring within 14 days or with unknown expiry.
- `castline-ctl status` prints the same as text, with the usage line of the mode, for example `plan usage: 5h 83 % (stop 80 %, resets 15:45 UTC), week 41 % (pace 46 %, target 92 %, resets Mon 00:00 UTC), reading 4 min old`; `--json` prints this document.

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
- New or changed rows: `claude auth mode`; `claude credential (control)`, for the mode's own credential; `daily budget setting`, present only with `api-key`; `budget policy`, with one of these fixes:
  - subscription: `set budget to {mode: plan} without usd_per_day, usd_per_month and tokens_per_day in .platform/dispatch.yml of <line repo>`
  - api-key: `set budget to {mode: cost, usd_per_day: <installed budget>} in .platform/dispatch.yml of <line repo>, or re-run the install with its value`

Reasons Castline relies on, in sdlc-foundry's wording (A25): `slot lost twice` (`stuck` need), the `budget` need, and `issue edited after triage` (spec 264 `hold`, raised by control). Other reasons pass through unchanged. No plan stop, usage-limit hold or wait for a first reading is a need, and none sends a notification.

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
- On a subscription no dollar or token cap may be set in the line repo's policy; on an API key the policy's `usd_per_day` equals the installed budget. Control hands out nothing otherwise.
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
- Policy agreement: control may reuse the last `cplat dispatch status --json` for at most 60 s, so that the claim call stays within its 60 s. When that status cannot be read, the claim fails as when the claim command fails, and nothing is handed out.
- Token: the worker asks when fewer than 10 minutes are left. A failure is retried every 30 s. If the token expires before a fresh one arrives, the build goes on without pushes, and its outcome reports the last pushed head.
- Lease: 180 minutes per claim, no renewal. A build still running 5 minutes before `lease_expires_at` is ended by the worker, which sends no outcome and exits. The lease then runs out with no slot building, it counts as a loss (`usage unknown` for that unit in the ledger), and the next claim resumes from the last pushed checkpoint. A second loss in a row makes the unit `stuck` "slot lost twice".
- Outcome: retried every 30 s until accepted or until the claim's `lease_expires_at` passes; then the worker exits and the dispatcher's lease expiry applies.
- Control restart: the dispatcher rebuilds from its own state, GitHub and the run store, control reads the App's freeze comments from GitHub, and admission values are recomputed from the key. A worker whose call fails during the restart retries as above.
- Admission step to GitHub (permission check, freeze comment): 30 s per call, retried twice. A failure declines the item for now: it stays ready and is asked again at the next claim. While the run store is unreachable, status shows that and `castline check` fails that check.
- Control to GitHub and to `cplat`: 30 s per call (claim and report as above). When GitHub is down, control approves nothing new and mints no token.
- `castline-ctl` to control: 10 s, then exit 3 with "control did not answer within 10 s".

## System repo PR

**Already merged:** the feature PR `feature/001-m1-system-repo`, the entry PR `compose/001-m1-one-owner-s-server` and the pins of both components in dev.

**The new work, in order:**

1. **Feature PR `feature/001-auth-mode-budget`** (this repo, "New work: castline-gitops"). It can start and merge now: control does not read the budget Secret today, and the e2e case that needs the new control image reports PENDING.
2. **sdlc-foundry release** with the fix of ika100/sdlc-foundry#1795.
3. **castline-control and castline-worker**, in parallel. Their existing spec 001 is done and has the same parent, and `cplat system ship` takes the first spec with that parent, so it would pick the done spec and build nothing new. Create the follow-up spec by hand in each repo: `/component:spec --from-plan <path of this plan> <repo>`, then `/component:ship` with the number of the new spec. Afterwards `devbox run plan done 001-m1-one-owner-s-server <repo>` in this repo.
4. **Line repo policies.** Before castline-control merges, the owner sets `budget: {mode: plan}` in `.platform/dispatch.yml` of every line repo served by a subscription install. Otherwise the new control hands out nothing there and says so.
5. **Pins.** Outside `/system:ship` each merge opens its own dev pin PR, which merges by itself on green CI. So merge castline-control and castline-worker close together. In between, either order works: the claim, token and outcome documents keep their form, and a missing `claude_auth_mode` check from an old worker is no failure.
6. **After Argo reconciles `castline-dev`, check:**
   - control and 2 worker pods are ready, and `castline check` passes with the "budget policy" row;
   - `castline status` shows the auth mode and only that mode's usage line;
   - on a subscription, the first unit runs alone, status then shows its reading, and both slots fill afterwards;
   - `install-e2e.yml` is green on main, with the subscription case no longer PENDING.
7. **Journey.** Run it in the install's auth mode and commit `docs/journey/m1.md` (AC-001.25). M1 is finished only then.

**Egress:** the new work adds no destination. The egress logging run stays as planned before: `log-only` for one real unit (PR `chore/001-egress-log-only`), then the frozen allowlist and README list with `enforce` restored (PR `chore/001-egress-allowlist`).
