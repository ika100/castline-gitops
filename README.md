# castline-gitops

> [!WARNING]
> **Under construction, not ready for use.** Castline is being built in the open; nothing here works end to end yet.
> There is **no license yet**: the code is visible but not licensed for reuse. A license follows once milestone M1 works.

**Castline runs [sdlc-foundry](https://ika100.github.io/sdlc-foundry/) on a server you own.** Approved work is built,
checked and delivered around the clock, and people step in only to decide.

- **Website:** https://ika100.github.io/castline-gitops/ ([vision](https://ika100.github.io/castline-gitops/vision/),
  [repositories](https://ika100.github.io/castline-gitops/repositories/))
- **Status:** milestone M1, one owner's server, is specified and planned. The build starts once sdlc-foundry releases
  the dispatcher pieces Castline relies on.

## The repositories

| Repository | What it holds |
|---|---|
| **castline-gitops** (this repo) | The system repo: vision, system specs and plans, every Kubernetes manifest, the installer, the website (`site/`) |
| [castline-control](https://github.com/ika100/castline-control) | The control service: runs the sdlc-foundry dispatcher for the worker slots, admits only triaged work, mints per-unit GitHub tokens, offers the owner status, pause, resume and answer |
| [castline-worker](https://github.com/ika100/castline-worker) | The worker: each replica is one slot that builds one unit at a time in a fresh container with a pinned sdlc-foundry release |

## Read first

- [docs/VISION.md](docs/VISION.md): the problem, the boundary to sdlc-foundry, the principles and the milestones
- [Spec 001, "M1: one owner's server"](docs/specs/001-m1-one-owner-s-server/spec.md): the acceptance criteria of M1
- [Plan 001](docs/plan/001-m1-one-owner-s-server.md): which repository builds what, and the control-to-worker contract
- [docs/threat-model.md](docs/threat-model.md): what a hostile issue or a stolen worker token could do, and the defences
- [docs/journey/m1.md](docs/journey/m1.md): the runbook for the measured M1 journey, and its record
- [docs/project-notes.md](docs/project-notes.md): deliberate deviations from the sdlc-foundry skeleton

## Install (one owner's server, spec 001)

On a fresh systemd Linux machine (amd64 or arm64), after creating a private repo for the sdlc-foundry run store
(`gh repo create <owner/repo> --private`) and adding it, with the line repos, to the GitHub App's installation:

```bash
curl -fsSL https://raw.githubusercontent.com/ika100/castline-gitops/main/install.sh | sudo sh -s -- \
  --daily-budget-usd 30 --claude-auth subscription --claude-credential-file ./claude-token \
  --github-app-id <id> --github-app-key-file ./app.pem --system-repo ika100/castline-gitops \
  --runs-repo <owner/runs> --repos <owner/a,owner/b> --notify github
```

Every setting is checked before anything is installed; there is no default budget. The installer pins k3s and Argo CD
by version and SHA-256, writes the Secrets in the cluster (never in git), waits until control and 2 workers are ready
and runs `castline check`. Afterwards: `sudo castline status|pause|resume|check [--json]` and
`sudo castline answer <item> <text>` (your own `gh` sign-in, an admin of this repo). To raise the budget, run the
install command again with a higher `--daily-budget-usd`. Threat model: [docs/threat-model.md](docs/threat-model.md).

## Privacy: what leaves the server

Every outbound connection of control and the workers goes through the `castline-egress` proxy, which allows only
HTTPS (`CONNECT` to port 443) to the hosts below and logs each connection. Nothing is sent to the Castline project:
no telemetry, no usage data, no crash reports. The worker image switches off Claude Code's non-essential traffic
(`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`). The lists below are the proxy's allowlists
(`applications/castline/external/castline-egress/allowlist/`); CI fails when the two differ, and the install e2e fails
when a recorded connection goes to a host that is not listed here.

### Workers

- `api.anthropic.com`: model calls (Claude), with the code and issue text of the unit being built
- `github.com`: git over HTTPS for the unit's repos
- `api.github.com`: pull requests, checks and CI reruns of the unit's repos
- `codeload.github.com`: source archives
- `objects.githubusercontent.com`: release and LFS downloads
- `raw.githubusercontent.com`: raw files (installers, plugin metadata)
- `release-assets.githubusercontent.com`: release downloads (uv, devbox)
- `ghcr.io`: container images
- `pkg-containers.githubusercontent.com`: container image layers of ghcr.io
- `pypi.org`: Python package index
- `files.pythonhosted.org`: Python packages
- `registry.npmjs.org`: npm packages
- `repo1.maven.org`: Maven packages
- `proxy.golang.org`: Go modules
- `sum.golang.org`: Go module checksums
- `cache.nixos.org`: Nix packages (devbox)
- `channels.nixos.org`: Nix channels (devbox)
- `releases.nixos.org`: Nix releases (devbox)
- `get.jetify.com`: devbox installer
- `releases.jetify.com`: devbox releases (expected; confirmed by the logging run)

### Control

- `github.com`: git over HTTPS (run store, answers on unit branches)
- `api.github.com`: the dispatcher's GitHub calls, the frozen issue-text comments, App tokens, admin checks of the owner
- `codeload.github.com`: source archives
- `objects.githubusercontent.com`: release downloads
- `raw.githubusercontent.com`: raw files
- `release-assets.githubusercontent.com`: release downloads
- `ghcr.io`: container images
- `pkg-containers.githubusercontent.com`: container image layers of ghcr.io
- `api.anthropic.com`: the dispatcher's own model calls (sdlc-foundry's premise check on an item before it is handed out)
- `hooks.slack.com`: notifications, only when installed with `--notify slack` (the default `--notify github` uses GitHub)

### Not through the proxy

- The install itself downloads k3s (`github.com`, `raw.githubusercontent.com`), Argo CD (`raw.githubusercontent.com`),
  the container images of the cluster (`docker.io`, `quay.io`, `ghcr.io`, `registry.k8s.io`) and the External Secrets
  chart (`charts.external-secrets.io`); Argo CD reads this repo from `github.com`.
- **Egress logging run:** pending. Before the lists are frozen, one real unit runs with the proxy in `log-only` mode;
  every host in its log is added here and to the allowlist, or removed at its source (plan 001, "System repo PR" step 4).

## Working on this repo

GitOps repo for the **castline** system (platform shape `system`). See `CLAUDE.md` for layout, pin policy and commands.

```bash
devbox shell
devbox run cluster-up              # local k3d cluster + ArgoCD + credentials + root Application
# real cluster, by a human: KUBE_CONTEXT=<ctx> devbox run bootstrap
/component:add my-api my-web         # in Claude Code: declare components
devbox run quality                    # validate overlays + ApplicationSets
/instance:promote my-api --to staging   # pin staging to the dev image
```

Component PRs opened by `/component:ship` carry a `Service-ref: <owner>/<repo>@<branch>` line in their body; CI then validates the Components against that branch's CRDs. CI reads public component repos with its own token; private ones need the GitHub App (`cplat platform app setup`, then the variable `PLATFORM_APP_ID` and the secret `PLATFORM_APP_PRIVATE_KEY`) or, as the alternative, the secret `SERVICE_REPOS_READ_TOKEN` (Contents: read on the component repos): `gh secret set SERVICE_REPOS_READ_TOKEN -R <this repo>`; `cplat platform doctor` checks it. <!-- pragma: allowlist secret -->

Firing alerts become issues (spec 092): `.github/workflows/alerts.yml` polls every 15 minutes, only on the self-hosted runner (`CI_RUNNER`). Declare rules under `environments.<env>.observability` in `system.yaml` (`ServiceDown` is built in; `alerts: false` turns the poll off). Issues go to each component's `repo`, which needs the GitHub App (`cplat platform app setup`) or, as the alternative, the secret `ALERTS_TOKEN` (Issues: read and write; `cplat platform doctor` checks it), else to this repo. Try it: `gh workflow run alerts.yml -f dry_run=true`. See `CLAUDE.md`.

Updates to this skeleton: `/platform:update`.
