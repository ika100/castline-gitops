---
spec_id: 001-m1-one-owner-s-server
title: 'M1: one owner''s server'
status: approved
priority: P1
shape: system
explored: true
---

# 001 — M1: one owner's server

## Problem

sdlc-foundry already turns an approved spec into shipped software, but only while a developer's laptop runs its dispatcher: nights and weekends pass unused, and work stops when the laptop closes. An owner who wants the backlog worked through around the clock has no safe way to do it today: no install, no isolation for workers that read text written by strangers, no stated list of what leaves the server, and no view of the server's own health. M1 is the thinnest line that changes this: one owner's server, a control service running the dispatcher, two worker slots, installed with one command, with the threat model written and tested, ending with a measured journey. It builds on sdlc-foundry specs 262 (unattended dispatcher), 263 (versioned public `cplat` JSON outputs), 264 (caller-raised holds) and the sdlc-foundry remote-slot behaviour still to be specified, and talks to sdlc-foundry only through `cplat … --json` outputs and the plugins.

## Stories

As an owner with a fresh Linux machine, I want to install Castline with one command and be told exactly what is missing and how to fix it, so that my first change merges the same afternoon.
**Repos:** castline-gitops, castline-control, castline-worker

As an owner, I want approved work to be built by two worker slots around the clock, with only my own verified actions able to start work, so that the backlog moves while I sleep and strangers cannot steer it.
**Repos:** castline-control, castline-worker

As an owner of a public repo, I want every worker isolated, with a short-lived token for one unit and a limited outbound network, each defence proven by a test that tries to break it, so that hostile issue text or a stolen worker token cannot reach main, other repos or my cluster.
**Repos:** castline-worker, castline-control, castline-gitops

As an owner, I want one status view, pause, drain, a daily budget stop and a way to answer a held unit, so that I see the server's health, can stop the line in one action and let held work continue where it stopped.
**Repos:** castline-control, castline-worker

As a prospective user, I want a plain list of what leaves the server and a published, measured journey, so that I can judge privacy and whether Castline works before I install it.
**Repos:** castline-gitops, castline-control, castline-worker

## Acceptance criteria

- **AC-001.1** Given a fresh Linux machine with no Kubernetes, when the owner runs the one install command with the required settings, then k3s, Argo CD and Castline are installed, control and exactly 2 worker slots report ready, and a CI job runs this same command on a fresh machine on every pull request that changes install files and nightly on main, and fails when the install does not reach ready.
- **AC-001.2** Given an install where one or more required pieces are missing or wrong (Claude credential, GitHub App key or its installation on a repo, branch protection on main, secret scanning and push protection, the daily budget setting, the private sdlc-foundry run store setting or access to that store, outbound access to an allowlisted host), when the owner runs the install check, then it lists every missing piece in one run, each with a one-line fix, and exits non-zero; with every piece present it reports all checks passed and exits zero.
- **AC-001.3** Given an issue or spec in a repo on the line, when control decides whether to create a unit, then a unit is created only from an owner action that control verifies in GitHub (a spec approved on main, or a triage label applied by someone with write access), a label applied by someone without write access creates no unit, the unit carries the issue text frozen at triage, an edit of the issue after triage holds the unit and asks the owner, and no worker ever reads the live issue.
- **AC-001.4** Given two units ready for the line, when the server runs unattended, then the sdlc-foundry dispatcher in control hands one unit to each of the 2 worker slots as its remote slots, each slot builds it with its pinned sdlc-foundry release in a fresh container used for that one unit only, and each unit ends as a pull request merged on green CI, escalated or held; a slot never holds two units at once, and no scheduler other than the dispatcher decides which unit runs on which slot.
- **AC-001.5** Given a slot building a unit, when its worker is killed or stops reporting to the dispatcher for 5 minutes, then the unit is handed out once more; when that second attempt also fails, the unit is held with the reason "worker lost twice"; and when control itself is killed and restarts, the dispatcher rebuilds its state from GitHub and the run store, so that no started unit is lost or built twice.
- **AC-001.6** Given a running worker slot, when its pod is inspected and attacked, then it is one pod running as non-root, with no service-account token, no shared volume, no cluster or prod credentials, a worktree wiped after every unit, and default-deny egress that reaches only the allowlisted hosts (Anthropic, GitHub, package registries); each of these defences has an adversarial test that tries to break it and fails the build when the defence is removed.
- **AC-001.7** Given the threat model in the system repo, when the threat-model tests run in CI, then the model names what a hostile issue text and a stolen worker token could do, and tests show that a unit's token is refused for any repo outside that unit, for workflow file changes and for a push to main; that a slot's request to act on, or get a token for, an item it was not given is refused by control; that a slot building a unit gets a fresh token from control before its current one expires; and that a change to a CI file cannot merge without the owner's CODEOWNERS review.
- **AC-001.8** Given a running server, when the owner asks control for status, then one view shows each slot (idle, or the unit it builds and since when), every held unit with its reason, the budget used today (from the dispatcher's ledger, including the cost each slot reported back) against the daily budget, and every credential that expires within 14 days with its expiry date (or "expiry unknown" when it cannot be read), both as readable text and as JSON.
- **AC-001.9** Given slots building units, when the owner pauses the line, then the dispatcher hands out no new unit and the running units stop at their next step and are held with the reason "paused", shown in status and not notified (AC-001.12); when the owner drains the line, running units finish and no new unit is handed out; when the owner resumes, held-by-pause units and ready units are handed out again, and status shows the line state (running, paused, draining, drained) at every moment.
- **AC-001.10** Given a daily budget in USD, when the cost of today's units, each reported back by its slot into the dispatcher's ledger, reaches it, then the dispatcher hands out no new unit, running units are held with the reason "budget reached" instead of failed, the owner is notified of each such hold once through sdlc-foundry's hold need (AC-001.12), and the line resumes by itself at 00:00 UTC or when the owner raises the budget.
- **AC-001.11** Given the privacy list in the README, when the end-to-end test records every outbound connection of control and workers during a full unit, then each destination is on the list (model calls to Anthropic, GitHub traffic, package registries) and none sends telemetry to the Castline project.
- **AC-001.12** Given a unit that sdlc-foundry holds or escalates, or that Castline holds without the owner causing it ("worker lost twice", "budget reached", an issue edited after triage), when the hold happens, then the owner receives one sdlc-foundry notification per unit and reason through the configured channels, delivered from the server and naming the unit and the reason, a hold Castline raises becoming an sdlc-foundry need of kind `hold`; a repeat of the same hold for the same unit and reason sends nothing more; a unit held as "paused" by the owner's pause, a unit that starts and a unit that merges send no notification; and Castline sends no notification kind of its own.
- **AC-001.13** Given the finished M1 build, when the measured journey runs from a fresh machine to the first merged change and on through Castline building at least one change to its own repos, then a journey record is published in the system repo with wall time, tokens, money, a person's minutes and defects, set against the targets "first merged change under 2 hours" and "every started unit ends merged, escalated or held", the journey runs with a daily budget of USD 30, and M1 counts as finished only when that record exists.
- **AC-001.14** Given control's API for status, pause, drain, resume and answer, when a caller tries to reach it from outside the cluster, then no connection is possible; when a caller inside the cluster calls any of the five without a GitHub sign-in, then it is refused with 401, and with a sign-in but without admin rights on the system repo it is refused with 403, in both cases with a message naming the missing sign-in or right and with the line state and every unit unchanged; a signed-in admin of the system repo gets the status view, changes the line state or answers a unit.
- **AC-001.15** Given an install without a daily budget set, when the owner runs the install command, then it stops before installing anything, names the missing daily budget setting with a one-line fix and exits non-zero; there is no default budget, and the install check reports the missing budget the same way (AC-001.2).
- **AC-001.16** Given a unit held as "paused" or "budget reached", or escalated or held waiting for the owner, when its hold ends (the line resumes, the budget resets or is raised, or the owner runs `castline answer <item> <text>` on the host, which passes the answer to the dispatcher in control), then the unit continues on a new container from its preserved branch and checkpoint, the answer reaches the unit, and no step it had finished runs again; an answer for an item that waits for no answer is refused with a message naming the item's state, and nothing changes.

## Non-goals

- Any UI, and the remote MCP server (M2, M3).
- Multi-user roles and team setup; sign-in for several people.
- A message broker, a knowledge graph, hosted agent runtimes (a later spike), the model proxy in control (a later option).
- A license; the repos stay unlicensed until M1 works.
- Tested support for clusters other than the k3s reference install.
- More than 2 slots, autoscaling of slots.
- Bringing existing repos onto the line (M2).
- A scheduler, lease or retry logic of Castline's own next to the sdlc-foundry dispatcher; Castline's own notification kinds.
- Upgrade by changing one pin as its own criterion: the GitOps image pin already gives it; it is not one of the M1 parts the request lists.

## Assumptions

- **A1** The Castline repos go public now with a README banner ("under construction, not ready for use, no license yet"); no LICENSE until M1 works; branch protection on main makes a PR with green CI the only path to main; no `pull_request_target` workflow checks out fork code (affects AC-001.2, AC-001.7) (decided in explore)
- **A2** Worker GitHub tokens come from a GitHub App owned by ika100 whose key lives only in control; control mints one token per unit: that unit's repos only, at most 1 hour, minimal permissions, no workflows permission; CI file changes need the owner's review through CODEOWNERS; the app never bypasses branch protection (affects AC-001.7) (decided in explore)
- ~~**A3** Workers are fixed replicas (replicas = slots, 2 in M1) that pull units from control under a heartbeat lease, one unit per container life; control has no Kubernetes API rights; a dead worker's lease runs out and control holds or retries the unit once (affects AC-001.4, AC-001.5) (decided in explore)~~ Revised 2026-12-21 by the user after the plan review: A16.
- **A4** The Claude credential is a subscription token or an API key, chosen by one setting, mounted only into the worker pods; GitHub secret scanning and push protection are on; the threat model records the remaining risk and how to rotate the credential; a model proxy in control is the planned later option (affects AC-001.2, AC-001.6, AC-001.7) (decided in explore)
- ~~**A5** M1 runs its own worker containers; the control-to-worker contract (pull a unit, heartbeat, report the outcome) stays independent of any runtime (affects AC-001.4, AC-001.5) (decided in explore)~~ Revised 2026-12-21 by the user: M1 still runs its own worker containers; the contract between control and a slot is the sdlc-foundry remote-slot behaviour of A16.
- ~~**A6** M1 depends on sdlc-foundry specs 262 (unattended dispatcher) and 263 (versioned public `cplat` JSON outputs) being released; Castline never imports sdlc-foundry modules or reads its state files, and sdlc-foundry never depends on Castline (other option: none, required by the vision's contract rule; affects AC-001.4, AC-001.8, AC-001.10, AC-001.12).~~ Revised 2026-12-21 by the user: A17.
- ~~**A7** Workers send a heartbeat every 30 seconds and a lease expires after 5 minutes without one; a lost unit is retried once, then held (other option: hold at once without retry; affects AC-001.5).~~ Revised 2026-12-21: A18.
- **A8** Pause stops running units at their next step and holds them; drain lets them finish (other option: pause also lets running units finish; affects AC-001.9).
- ~~**A9** The daily budget is in USD, counted from the cost sdlc-foundry reports per run, and resets at 00:00 UTC; reaching it holds work instead of failing it (other option: per-spec budget too, or a local-time reset; affects AC-001.10).~~ Revised 2026-12-21 by the user: A19.
- **A10** "Expires soon" means within 14 days; a credential whose expiry cannot be read shows "expiry unknown" (other option: 7 or 30 days; affects AC-001.8).
- ~~**A11** Status, pause, drain and resume are offered as control API calls with a small command-line client, text and JSON output, and no UI (other option: API only; affects AC-001.8, AC-001.9).~~ Revised 2026-12-21 by the user: A20.
- **A12** The privacy list lives in the README of the system repo and is checked against recorded egress in the end-to-end test (other option: a separate privacy document; affects AC-001.11).
- **A13** The vision's "How we know it works" targets are recorded in the journey against the measured values, not used as gates; only the existence of the journey record gates the end of M1 (other option: make "under 2 hours" a hard gate; affects AC-001.13).
- **A14** The journey's unattended run covers the journey itself, not a full week; the one-week "nothing lost" target is recorded as not yet measured if the journey is shorter (other option: require a week of unattended running before M1 ends; affects AC-001.13).
- **A15** A refused control call answers 401 without a GitHub sign-in and 403 without admin rights on the system repo, naming what is missing (other option: 403 for both; affects AC-001.14).
- **A16** Control runs the real sdlc-foundry dispatcher (spec 262) and the 2 worker replicas are its remote slots; leasing, the worker liveness signal, one retry and then the hold come from a generic sdlc-foundry remote-slot behaviour ("run one dispatcher item on a slot that lives elsewhere and report outcome, cost and run record back"), relied on by behaviour, not by command name; Castline adds no second scheduler. Per-item secrets (a slot can act only on the item it was given), per-unit App tokens, one unit per container life and no Kubernetes API rights for control stay (affects AC-001.4, AC-001.5, AC-001.7, AC-001.8) (decided after the plan review)
- **A17** M1 depends on sdlc-foundry specs 262 (unattended dispatcher), 263 (versioned public `cplat` JSON outputs), 264 (caller-raised holds) and the remote-slot spec being released; Castline reads only `cplat … --json` outputs, never imports sdlc-foundry modules or reads its state files, and sdlc-foundry never depends on Castline (affects AC-001.4, AC-001.5, AC-001.8, AC-001.10, AC-001.12, AC-001.16) (decided after the plan review)
- **A18** A worker that has not reported to the dispatcher for 5 minutes counts as lost; a lost unit is retried once, then held; how often a slot reports is the remote-slot spec's choice (other option: hold at once without retry; affects AC-001.5).
- **A19** The daily budget is in USD, counted from the cost each slot reports back into the dispatcher's ledger, and resets at 00:00 UTC; reaching it holds work instead of failing it, and each held unit is notified once through spec 264's hold need rather than one notification for the whole line (other option: one line-wide notification; affects AC-001.8, AC-001.10, AC-001.12) (cost flow and hold need decided after the plan review)
- **A20** Status, pause, drain, resume and answer are control API calls reached through one `castline` command-line client on the host, with text and JSON output and no UI (other option: API only; affects AC-001.8, AC-001.9, AC-001.14, AC-001.16) (`castline answer` decided after the plan review)
- **A21** The private sdlc-foundry run store is a required install setting with no default; only control writes to it and no worker holds its credential, because slots report their run record back to the dispatcher (other option: workers write their own run records; affects AC-001.2, AC-001.5, AC-001.13) (required setting decided after the plan review)
- ~~**A22** Every hold Castline raises, including "paused", is raised as an sdlc-foundry hold and notified once per unit and reason like any other (other option: no notification for holds the owner caused by pausing; affects AC-001.12).~~ Revised 2026-12-21 by the user: holds the owner causes ("paused") send no notification and stay visible in status; only holds the owner did not cause are notified (AC-001.12, AC-001.9).
- **A23** A held unit resumes from its preserved branch and its last sdlc-foundry checkpoint; `castline answer` for an item that waits for no answer is refused naming the item's state (other option: accept and store the answer for later; affects AC-001.16).

## Notes for the architect

- A unit can outlive its 1-hour token, so a worker asks control for a fresh token for the unit it holds.
- Egress filtering and the k3s install method are for /system:plan to choose.
- Control has no Kubernetes API rights, so slot state in the status view comes from the dispatcher's remote-slot state, not from the cluster.
- Control's API is not exposed outside the cluster, so the `castline` client of A20 on the host must reach it from inside the cluster; how is for /system:plan to choose.
- The sdlc-foundry remote-slot spec does not exist yet; it must be specified and released in sdlc-foundry before the M1 build can finish. Spec 264 also has no spec file yet.

## Open questions

- ~~Who may call control's status, pause, drain and resume, and from where?~~ Answered 2026-12-21: the control API is not exposed outside the cluster; callers sign in with GitHub and need admin on the system repo (AC-001.14).
- ~~What daily budget does a fresh install use?~~ Answered 2026-12-21: no default; the install command and the install check require one; the reference journey uses USD 30 (AC-001.15, AC-001.2, AC-001.13).

## Changelog

- 2026-12-21 created
- 2026-12-21 priority P1 proposed: P1: normal bug or feature
- 2026-12-21 amended: open questions answered; added AC-001.14 (control API access), AC-001.15 (install requires a daily budget), A15; AC-001.13 names the USD 30 journey budget
- 2026-12-21 approved
- 2026-12-21 draft: amend: control runs the real dispatcher with remote slots, after the plan review
- 2026-12-21 amended after the plan review: dispatcher with remote slots instead of control's own lease (AC-001.4, AC-001.5, AC-001.7, AC-001.9); slot cost into the dispatcher's ledger and holds via spec 264 (AC-001.8, AC-001.10, AC-001.12); run store required (AC-001.2); install e2e on install PRs and nightly (AC-001.1); `answer` guarded (AC-001.14); added AC-001.16 (resume from checkpoint); A3, A5, A6, A7, A9, A11 revised into A16 to A21; added A22, A23; event stream dropped from the Problem
- 2026-12-21 amended by the user: "paused" holds send no notification and stay visible in status (AC-001.12, AC-001.9); A22 revised
- 2026-12-21 approved
