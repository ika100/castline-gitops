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

## Working on this repo

GitOps repo for the castline system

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
