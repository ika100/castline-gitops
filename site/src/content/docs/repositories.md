---
title: "Repositories"
description: "Where Castline's code lives: the system repo, the control service and the worker, and how they fit together."
---

> **Status: early.** Every repository is public so the work happens in the open. None of them is ready to install, and none has a license yet. The license comes once milestone M1 works.

Castline has three repositories on GitHub, all built with [sdlc-foundry](https://ika100.github.io/sdlc-foundry/):

| Repository | What it holds |
|---|---|
| [castline-gitops](https://github.com/ika100/castline-gitops) | **The system repo** and the source of truth: the vision, system specs and plans, every Kubernetes manifest, the installer, the threat model, and this website. Argo CD deploys the server from it. |
| [castline-control](https://github.com/ika100/castline-control) | **The control service.** It runs the sdlc-foundry dispatcher for the worker slots. It lets only triaged work in, gives each unit its own short-lived GitHub token, and offers the owner status, pause, resume and answer. |
| [castline-worker](https://github.com/ika100/castline-worker) | **The worker.** Each replica is one slot of the dispatcher. It takes one unit from control, builds it with a pinned sdlc-foundry release in a fresh container, and reports the outcome and cost back. |

## How they fit together

```
 people (GitHub)            castline-control                  castline-worker x 2
 triage, approve,   ───►    sdlc-foundry dispatcher   ◄─claim─   one slot each:
 answer                     admission, unit tokens,   ─unit──►   one unit per container,
                            budget, owner API         ◄result─   pinned sdlc-foundry
                                    │
                                    ▼
                            GitHub: pull requests, CI, run store
```

- **The boundary.** Castline depends on sdlc-foundry, and sdlc-foundry never depends on Castline. Castline relies only on sdlc-foundry's released behaviour and its public `cplat --json` outputs.
- **Releases.** The component images are published to GitHub Container Registry as `ghcr.io/ika100/castline-control` and `ghcr.io/ika100/castline-worker`. The system repo pins which image runs.

## Where to read more

- [The vision](/castline-gitops/vision/): the problem, the boundary to sdlc-foundry, the principles and the milestones.
- [Spec 001, "M1: one owner's server"](https://github.com/ika100/castline-gitops/blob/main/docs/specs/001-m1-one-owner-s-server/spec.md): what the first milestone must do, as acceptance criteria.
- [Plan 001](https://github.com/ika100/castline-gitops/blob/main/docs/plan/001-m1-one-owner-s-server.md): which repository builds what, and the contract between control and the workers.
