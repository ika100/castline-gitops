# Castline: vision (draft 4, 2026-12-19)

> Source: [ika100/sdlc-foundry#1503](https://github.com/ika100/sdlc-foundry/issues/1503). Changes to the vision are made here by pull request.

> Castline is the working name for what this issue first called the Coding Factory. It replaces the earlier description; the earlier graphic is kept at the end.

**Castline runs sdlc-foundry on a server. The backlog is worked through around the clock, and people step in only to decide.**

> Any owner or team can run their own software line: approved work is built, checked and delivered day and night on a server they own, and a person is called only when a decision is needed.

## The client's problem

The client is a team or organisation that builds and runs its own software. Its developers already use AI coding assistants, and each of them writes code faster. Delivery has not sped up at the same rate, because the work around the code is unchanged.

- **Work waits for people.** A change passes from need to spec, code, review and deployment, and waits at every hand-off. Nights and weekends pass unused.
- **Agent output is hard to trust.** There is often no link from a requirement to the test that proves it, and reviewers receive large changes without the reasoning behind them.
- **Unattended agents are a risk nobody owns.** They run with broad credentials and open-ended cost, and leave no record of who decided what.
- **Capacity is tied to headcount.** A longer backlog means hiring, or waiting.
- **Knowledge leaves with people.** Decisions live in heads and chat threads, so each new team member, and each new agent session, starts without them.
- **Hosted agent services move code and control outside.** For many organisations that rules them out.

> Organisations can generate code faster than they can safely deliver it. They need agents that do the delivery work around the clock, while people keep the decisions, the record and the infrastructure.

## What clients get

Each value names how a client can check it.

| Value | What the client gets | How it is checked |
|---|---|---|
| Faster delivery | Approved work is built and delivered day and night, with no hand-off between spec, code, review and deployment. | Time from an approved spec to the change running in dev. |
| Quality by default | Acceptance tests are written first, a change merges only on green CI, and every acceptance criterion is reviewed against its test. | The verification report of each change. |
| Control by exception | People are called for decisions only: triage, spec approval, escalations and prod. A daily digest replaces status meetings. | Minutes of a person's time per delivered change. |
| Traceable and auditable | Every requirement, decision, change and approval is in Git, under the name of the person or run that made it. | Pick any change and follow it from criterion to test, pull request and deployment. |
| Predictable cost | Budgets per day and per spec stop work before money runs away, and every change reports what it cost. | The cost report per run, spec and day. |
| Capacity without headcount | More backlog is answered by more slots. The limit becomes how many decisions people can make. | Delivered changes per week against the number of slots. |
| Knowledge that stays | Specs, designs and decision records live in the repos, so the reasons outlive team changes and every later run reads them. | A new person, or a new agent session, can explain a past decision from the repo alone. |
| No lock-in | Open source on the client's own server. Switching it off leaves working repos and the full record. | Switch the server off and continue the same backlog from a laptop. |

**Evidence so far.** The engine has been measured on a laptop, not yet on a server. In journey 51 on 2026-12-18 ([docs/PERFORMANCE.md](https://github.com/ika100/sdlc-foundry/blob/main/docs/PERFORMANCE.md)), an empty folder became an API with a database and a web UI, released to prod with daily backups and a restore drill, in 84 minutes, with about 4 minutes of a person's time and USD 12.93. Castline has to show the same on a server before it claims more.

**What the client brings.** A maintainer who triages and approves, a willingness to state work as specs, GitHub, Claude access, and a machine or cluster to run on. Castline does not make product decisions, and the result is only as good as the spec that was approved.

## Why a separate system

sdlc-foundry runs where a developer sits: in a Claude Code session, or as a dispatcher loop on a workstation. That is the right size for the engine, and it stays that way. Three things need a server:

- **Work that continues when the laptop is closed.**
- **Several people steering one backlog**, with roles.
- **Steering from anywhere**: a phone, a chat or a browser.

Building these into sdlc-foundry would make it heavier for everyone who does not need them. So they become a separate system, and sdlc-foundry stays lean: no server, no UI.

## A day with Castline

The experience the product aims for. The numbers are examples.

| When | What happens | Person's time |
|---|---|---|
| 07:30 | The digest arrives: four changes delivered overnight, one escalated, two specs waiting for approval, and what the night cost. | 2 min to read |
| 08:10 | On the train, the owner opens the inbox on a phone. They approve one spec, answer a question the architect agent asked, and send one issue back as "not now". | 5 min |
| Daytime | The slots work through the ready items. A red CI run on one change is diagnosed and fixed without anyone. | None |
| 15:10 | An escalation: a change would alter a public API. The message states the question, two options and what each one means. The owner decides from their chat client. | 1 min |
| Evening | Nothing to hand over. The line keeps going inside the daily budget and stops by itself when the budget is used up. | None |

## Two products, one boundary

| | sdlc-foundry · the engine | Castline · the line |
|---|---|---|
| What it is | CLI, plugins, agents, templates, gates | Server, workers, web UI, MCP services |
| What it knows | How a spec becomes shipped software | Where, when and for whom that runs |
| Where it runs | On a laptop, in CI, inside a Castline worker | On a server or cluster you own |
| How it grows | Stays lean: no server, no UI | May grow: UIs, MCP services, integrations |
| Its record | Git, GitHub and the run store | The same. Castline keeps no second record. |

## What makes it different

Hosted coding agents take a task and hand back a pull request. That is useful, and it is not what Castline is for.

- **It starts from an approved spec.** Work has numbered acceptance criteria before any code is written, and each criterion is traced to a test.
- **It ends when the change runs.** The line goes on past the pull request: merge on green CI, delivery to dev, staging and, by a reviewed pull request, prod.
- **It runs on your server.** Code, credentials and the record stay with you. The only things that leave are model calls and what you push to GitHub.
- **It is the same method on a laptop.** Everything Castline does can be done by hand with sdlc-foundry.

If a team only wants pull requests from tasks, a hosted agent is the simpler choice, and the documentation should say so.

## The picture

People decide on the left. Castline, in the middle, runs the dispatcher and the worker slots; each slot carries a pinned sdlc-foundry release that does the real work. Everything the work produces lands in GitHub, and from there in your clusters.

<img width="1280" alt="Castline: people decide on the left, Castline runs the dispatcher and worker slots with a pinned sdlc-foundry release in the middle, GitHub is the record on the right" src="vision/castline-vision.svg" />

Castline adds the middle column only. The work itself is done by sdlc-foundry inside each slot, and its result is always a commit, a pull request or a run record in GitHub.

**What changed from the Coding Factory graphic**

- **The boundary is drawn.** sdlc-foundry appears as the engine inside every worker. The old graphic showed its agents and pipeline as if the factory owned them.
- **GitHub is shown as the record.** Backlog, pull requests and run records live there. Castline holds none of them.
- **The triage gate is visible.** Anyone can file an issue; only a maintainer moves it into the backlog.
- **Notifications and the daily digest are no longer marked new.** sdlc-foundry already sends them; Castline only delivers them from the server.
- **Model access is part of the picture.** It decides who may run what.
- **Message broker and knowledge graph left the core.** They are later adapters, and nothing in the first versions depends on them.

## Product principles

These describe what Castline is and decide open questions. When a proposal conflicts with one of them, the proposal changes or the principle is changed on purpose, in this document.

1. **The engine stays the engine.** Castline adds no SDLC logic. A new rule, gate or agent goes into sdlc-foundry, where laptop users get it too.
2. **One contract.** Castline talks to sdlc-foundry only through `cplat … --json`, the event stream and the plugins. The contract has a version and is tested on both sides.
3. **Git is the record.** Everything that matters is in Git, GitHub or the run store. Castline's own storage can be deleted and rebuilt without losing work.
4. **People decide, the line executes.** The gates of sdlc-foundry stay as they are: spec approval, merge on green CI, prod through a reviewed pull request. Nothing from outside starts a run without a maintainer's triage.
5. **Every worker is isolated.** Its own container, its own worktree, a token limited to its repo, and no prod credentials.
6. **Your server, your Claude access.** Castline is self-hosted. An organisation uses its own API key; a single owner may use their own subscription for their own work. Castline never pools or resells model usage.
7. **Small first.** It must work for one owner on one small server before it works for a team. A larger setup is the same system with more slots.
8. **Built with itself.** Castline is an sdlc-foundry system: specs, agents, GitOps. Every gap it finds becomes an issue in sdlc-foundry.
9. **Optional at every moment.** Switch Castline off and every repo works from a laptop as before. There is nothing to export and nothing to migrate back.
10. **GitHub decides who may do what.** People sign in with GitHub. Castline allows an action only if that person could do it in GitHub, and records it under their name. Castline has no user database of its own.
11. **A decision takes a minute.** Every request to a person carries what they need: the question, the options and what each one means. A request that cannot be decided from a phone is a defect.
12. **Stopping is one action.** Pause, drain and a hard budget limit work from every interface, and a stopped line can always be resumed.
13. **Cost is always in view.** Every run, spec and day shows tokens and money at the place where the decision is made.
14. **Quiet unless a person is needed.** A change that starts, lands or ends well sends nothing. Castline adds no notification that sdlc-foundry would not send.

## How we build it

Rules for the order of work and for what counts as done.

1. **The thinnest line first.** One issue becomes one merged change on the server before any component gets depth.
2. **Every milestone ends with a measured journey.** Time, tokens, a person's minutes and defects are recorded the way sdlc-foundry records its journeys. A milestone without a measurement is not finished.
3. **Contract before code.** What Castline needs from sdlc-foundry becomes an issue there and a released contract change first. Castline never imports its modules and never reads its state files.
4. **Castline builds Castline.** From the first milestone, its own backlog runs on its own server. A feature the project does not use itself is suspect.
5. **Security is part of every milestone.** A threat model is written before the first worker runs. Each milestone names what a hostile issue text or a stolen worker token could do, and tests that it cannot.
6. **Any part can be killed at any time.** Every component restarts cleanly and rebuilds what it needs from GitHub and the run store. The end-to-end test kills components on purpose.
7. **A dependency needs a measured reason.** No database, broker or framework is added until a measurement shows that the simpler way is not enough.
8. **One provider until a second is real.** GitHub and Claude Code. No abstraction layer is written for a provider nobody uses yet.
9. **Every feature has a first user and a removal rule.** Either the one-owner setup uses it, or a named team asked for it. Its spec states which measurement would remove it again.
10. **Fixes before features.** A defect found in a journey is fixed before the next feature starts.
11. **One maintainer can run the project.** Release, test and support load is sized for one person. When it is not, the scope is cut.
12. **Documentation is part of done.** The install guide is run by CI, so a guide that no longer works fails the build.
13. **The UI follows observed use.** The web UI is built last. It starts from the decisions people made through notifications and MCP in the earlier steps, and from a design that a person reviewed before any of it was built. Nothing is carried over from sdlc-foundry's local console.

## Who it is for

- **One owner, first.** One server, their own subscription, their own repos. This includes open-source projects where outsiders file issues and the owner triages them.
- **A team, next.** Several people with roles share one inbox and one backlog. The server runs on the organisation's API key.
- **An organisation with several systems, later.** An administrator pins the sdlc-foundry release, shapes and skills, and rolls them out.

## What Castline consists of

One system in sdlc-foundry's own model: a system repo and four components.

| Component | Kind | Job |
|---|---|---|
| `castline-worker` | Container image | A pinned sdlc-foundry release with Claude Code, `gh` and devbox. One slot is one worker with its own worktree and token. |
| `castline-control` | Service | Runs the dispatcher as a service, reads the event stream, serves the API for the UI and MCP, and holds sign-in and roles. |
| `castline-mcp` | Service | Remote MCP server: triage, approve, answer, status and digest, each mapped to a `cplat` call. |
| `castline-web` | Website | Inbox, board, runs and cost for several users. |
| `castline` | System repo | `system.yaml`, GitOps and secrets. It deploys the four components. |

## What sdlc-foundry provides

The contract is the only change Castline asks of sdlc-foundry. Each part is a small spec there and is useful without Castline.

- **Versioned JSON** for what waits for a person, dispatcher status and plan, runs and specs, with a schema version and a contract test in CI.
- **An event stream**, proposed as `cplat events --follow --json`: run, dispatcher and escalation events as lines on standard output.
- **Headless operation**: no terminal prompts, credentials only from the environment, and a subscription budget mode that works without an interactive session.

The contract is derived from what has been used in sdlc-foundry's measured journeys: `cplat next`, `cplat needs`, the dispatcher's status and plan, the run reports and the notifications. The data sources of the old local console are at most a checklist to compare against at the end.

## What Castline is not

- It has no SDLC logic, agents or templates of its own.
- It is not a hosted service that pays for its users' model usage.
- It is not a second record next to Git and GitHub.
- It does not replace GitHub, CI or Argo CD.
- It is not its own agent runtime. Workers run Claude Code the way sdlc-foundry already does.
- The first versions have no message broker, no knowledge graph and no multi-tenant setup.

## What a successful product still needs

None of this exists yet. Each row names where it lands.

| Area | What is missing | What the product needs | Step |
|---|---|---|---|
| First run | No way to install it. | One command on one machine, a check that names each missing piece with its fix, and a first merged change the same afternoon. | M1 |
| Trust | No threat model for workers that read text written by strangers. | Isolation, repo-scoped tokens, limited outbound network and the triage gate, each with a test that tries to break it. | M1 |
| Privacy | Not stated what leaves the server. | A plain list: model calls and GitHub traffic. No telemetry to the project. | M1 |
| Running it | The server's own health is invisible. | One status view: slots, holds and their reason, budget used, credentials that expire soon. Upgrade by changing one pin. | M1 |
| Compatibility | No rule for which sdlc-foundry releases work. | The contract version decides. Castline supports the current and the previous contract version and refuses others with a clear message. | M0 |
| Proof | No public evidence that it works. | Published journeys with time, cost and a person's minutes, and the project's own backlog built on its own server. | M1 on |
| Existing repos | The picture assumes new systems. | Bringing an existing repo onto the line is one reviewed pull request, using sdlc-foundry's adoption path. | M2 |
| Decisions | Requests to people are written for a terminal. | Each request stands on its own on a phone: question, options, consequence, one tap to answer. | M2 |
| Absence | Nobody is named to decide when the owner is away. | Work that needs a decision is held, never guessed. In a team, a role can be handed to another person for a time. | M3 |
| Community | No quickstart, contribution rules or release rhythm. | A README that states who should not use it, a tested quickstart, a public roadmap and small continuous releases. | M1 on |

## Risks and the answer to each

| Risk | Answer |
|---|---|
| An sdlc-foundry release breaks Castline | The versioned contract, contract tests on both sides, and a pinned release in every worker. |
| Hostile text in an issue steers a worker | The triage gate, isolated workers with repo-scoped tokens, and no path to main except a pull request with green CI. |
| More slots produce more than people can review | Slots are raised only while escalation rate and rework stay level. The gates do not loosen with capacity. |
| Hosted agent runtimes make own workers unnecessary | The worker is the replaceable part. The value is the method, the gates and the record, so a different runtime can sit behind the same contract. |
| Model plans, limits or terms change | Two supported ways to pay, API key and own subscription, and budgets that hold work instead of failing it. |
| The project outgrows one maintainer | The removal rule for every feature, the dependency rule, and scope cuts before quality cuts. |

## The path

| Step | Result | Where |
|---|---|---|
| M0 | The contract: versioned JSON, event stream, headless operation. It is derived from the commands in real use, not from the old console. | sdlc-foundry |
| M1 | One owner's server: worker and control service, two slots, the existing notifications. Installed with one command, with the threat model written and tested. No UI. | Castline |
| M2 | Remote MCP: triage, approve and answer from any Claude client, including a phone. Existing repos can join the line. | Castline |
| M3 | Web UI with sign-in and roles for a team, designed fresh from the use observed in M1 and M2 and reviewed as a design first. | Castline |
| Later | Team setups on an API key, event fan-out to a broker, knowledge sources through MCP, several systems under one administrator. | Castline |

## How we know it works

Proposed targets; none is measured yet.

- **The first change lands the same afternoon.** From an empty server to the first merged change takes under two hours.
- **Nothing is lost.** In a week of unattended running, every started unit ends as merged, escalated or held.
- **The server costs no extra.** A spec shipped on Castline takes no more than 10 % more time and tokens than the same spec shipped locally.
- **Decisions are quick.** A person can approve or answer from a phone in under a minute.
- **Upgrades are quiet.** A new sdlc-foundry release with the same contract version needs no change in Castline.
- **The record is elsewhere.** Deleting Castline's storage and restarting loses no work.
- **Leaving is free.** With the server switched off, the same backlog can be continued from a laptop on the same day.
- **The project uses it.** Most changes to Castline are built on Castline.

## Decided

- **Castline is a separate system.** sdlc-foundry stays lean, with no server and no UI.
- **The local web console leaves sdlc-foundry.** `/platform:ui` is removed in the next major release, 6.0, without waiting for Castline (#1556). It is not ported: it was never used or reviewed, so it is no basis for Castline's UI.
- **Notifications and terminal guidance stay in sdlc-foundry.** The dispatcher needs them, and they work on a laptop without any server.
- **Name, home and visibility (2026-12-21).** The name is Castline. Its repos belong to the GitHub account ika100 and stay private until M1 works; the license and going public are decided then.
- **M1 starts now (2026-12-21).** One owner's server: worker and control services, two slots, the existing notifications, no UI, no MCP server. Building waits until the sdlc-foundry M0 specs 262 (unattended dispatcher) and 263 (versioned public JSON outputs) are released.
- **The worker is a Python service in M1 (2026-12-21).** sdlc-foundry has no shape for a pure container-image worker, so `castline-worker` is a service whose replica count is the number of slots. `castline-mcp` and `castline-web` are added later with `/component:add`.

## Open decisions

- **Trademark.** Castline was free on GitHub, PyPI, npm and in web search on 2026-12-19; no trademark search has been done.
- **License.** Apache-2.0, like sdlc-foundry? Decided when the repos go public.
- **First target.** A single machine with k3s, or Kubernetes clusters only?
- **Worker runtime.** Own containers from the start, or compare Anthropic's hosted agent runtimes first?

The notes on subscriptions and API keys follow Anthropic's published Claude Code terms as read on 2026-12-19; they are not legal advice.

<details>
<summary>Earlier graphic: The Coding Factory (superseded by the picture above)</summary>

<img width="1680" alt="The Coding Factory – sdlc-foundry as a 24/7 server" src="vision/coding-factory.png" />

</details>
