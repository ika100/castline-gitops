---
plan_id: 002-m2-decide-from-anywhere
spec: 002-m2-decide-from-anywhere
feature: 'M2: decide from anywhere: castline-mcp in the home network, decisions in control, and a locked-down Claude Code session on the owner''s Mac'
gitops_app: ika100/castline-gitops
status: draft
repos:
  - id: castline-gitops
    shape: system
    summary: Mac session, opening to the home network, docs, threat model and journey
    acs: [AC-002.1, AC-002.2, AC-002.9, AC-002.10, AC-002.12, AC-002.13, AC-002.14]
    order: before-merge
    gitops:
      - env:
          CASTLINE_CONTROL_URL: http://castline-control
          HTTPS_PROXY: http://castline-egress:3128
          NO_PROXY: castline-control,localhost,127.0.0.1
        component: castline-worker
    arguments: |
      The operation above is already in system.yaml and changes nothing; a system entry needs a list, and no operation
      can express this work (a volume, NetworkPolicies, a node port, scripts). The work is hand-written files in the
      feature PR feature/002-m2-system-repo: see the castline-gitops section of the body.
    depends_on: []
    done: false
  - id: castline-control
    shape: service-python
    summary: What waits, decisions under the owner's own account, and the digest
    acs: [AC-002.2, AC-002.3, AC-002.4, AC-002.5, AC-002.6, AC-002.7, AC-002.8, AC-002.9, AC-002.10, AC-002.14]
    criteria:
      - "Given an owner call, when it carries no GitHub sign-in or one GitHub refuses, then the answer is 401 `github_signin_missing`, and for a person without admin on the system repo 403 `admin_required`; GET /v1/me answers an admin with their login; a check is remembered for at most 45 seconds, so that lost rights or a removed app access are refused within 60; and neither the sign-in nor any item text appears in a log, an error, a command line or a file (system AC-002.2, AC-002.9)"
      - "Given items of every kind of the contract, when GET /v1/waiting is called, then it answers within 2 seconds from an answer prepared at most 60 seconds earlier, oldest first, each item with every field of the contract, 2 to 4 options or `free_text`, and `untrusted` marks on all text control did not write; an unreadable source is listed in `unavailable` with the kinds it hides, also when the prepared answer is older than 5 minutes; and kinds that need the desk are only counted (system AC-002.3, AC-002.10)"
      - "Given a draft without open questions, when `approve` is sent with its current version, then the approval is committed and shown on the spec's pull request under the person's own GitHub account and the spec is approved on main once CI is green; with an open question the answer is 409 `open_questions` with the questions; with red CI the spec stays a draft on main and its item names the failed check; and after a restart of control the landing goes on without a second approval (system AC-002.4)"
      - "Given a draft's open question or a stopped unit that waits, when `answer` is sent with an option or with text of 1 to 4,000 characters, then it is recorded in the spec or on the issue under the person's own account, a draft goes on to its next question or its approval and never approves itself, a unit continues as AC-001.16 describes, and an item that waits for nothing gets 409 `not_waiting` with its state (system AC-002.5)"
      - "Given an issue to triage, when `triage` is sent with `fix`, `ask` or `not-now`, then labels, comment and closing appear under the person's own account and `fix` is admitted by the unchanged admission of AC-001.3; an issue held as edited after triage is offered as a triage item on its new text; and a comment is taken as written by control only when its author is the App's bot and its signature verifies, not when a person wrote it through the App (system AC-002.6)"
      - "Given a decision, when its version is no longer current, then the answer is 409 `item_changed` with the item as it is now and nothing changes; when the item was decided, 409 `already_decided` with who, what and when; the same decision sent twice, also at the same time, after a restart or late from a Mac that was away, is recorded once; one not finished after 6 seconds answers 202 and its result is in `decisions` of the next status; and when GitHub does not answer, 503 says that it was not recorded (system AC-002.8, AC-002.14)"
      - "Given GET /v1/digest with `days` from 1 to 7 (1 without it), when it is called, then it lists what was delivered with pull request links, what escalated and was held, what waits now, and tokens and money, marked as a list-price estimate with the plan usage in percent on a subscription (system AC-002.7)"
      - "Given a call with `X-Castline-Via: mcp`, when it decides, pauses or resumes, then the comment or commit on GitHub carries the line `made through Castline (mcp)` under the person's account, pause and resume as a comment on one closed issue in the run store; and status, pause, resume and the `castline` host command otherwise behave as before (system AC-002.7, AC-002.9)"
    arguments: |
      Needs a sdlc-foundry release with the four additions under "Needed from sdlc-foundry first". Do not start before it
      exists: build once, against the real cplat, not a fake.
    depends_on: []
    done: false
  - id: castline-mcp
    shape: service-python
    summary: MCP server with GitHub sign-in for the owner's decisions
    acs: [AC-002.1, AC-002.2, AC-002.3, AC-002.4, AC-002.5, AC-002.6, AC-002.7, AC-002.8, AC-002.9, AC-002.10, AC-002.14]
    criteria:
      - "Given a home network setting, when a device calls port 8443, then only `/mcp` and the four sign-in paths answer, only over TLS and only to a caller address inside the network that is not the router's, whatever forwarding header it sends, every other address gets its connection closed without a byte; without the setting nothing listens on 8443 and the pod is still ready (system AC-002.2)"
      - "Given the sign-in calls of the contract, when an admin of the system repo confirms the code on github.com, then the caller gets one sign-in secret, and it yields access tokens until a sign-out or until GitHub ends the sign-in, also after a restart of the pod and across GitHub's 8-hour renewals; a person without admin gets 403 and nothing is stored (system AC-002.1, AC-002.2)"
      - "Given a call to `/mcp`, when its access token is missing, unknown or older than 1 hour, then it gets 401, and when the person lost admin 403, each naming what is missing and showing no item, repo or status; the person is checked with control on every call, so that access removed at GitHub ends the sign-in within 60 seconds; and sign-out ends every sign-in of the person at once and removes the app's access at GitHub (system AC-002.2, AC-002.9)"
      - "Given stored sign-ins, when the volume, the logs, every answer and the environment of the pod are read, then no GitHub token is in clear text in any of them, a Castline token is only stored as a hash, no Castline token is a valid GitHub token, and deleting the volume costs only a new sign-in (system AC-002.9)"
      - "Given the tool list, when it is read, then it holds exactly the nine tools of the contract; the four reading tools are marked read-only and cause no writing call to control; the five changing tools carry `anthropic/requiresUserInteraction` true; and removing a mark or adding a tool fails a test (system AC-002.9, AC-002.10)"
      - "Given a control that follows the contract, when the reading tools are called, then waiting items, one item, status and digest come back complete and within 10 seconds, text by others only inside fences with a random mark per answer that the text cannot close, at most 30,000 characters per answer with the next part named, and with at most 5 items the digest has at most 1,200 characters (system AC-002.3, AC-002.4, AC-002.6, AC-002.7, AC-002.10)"
      - "Given a changing tool, when it is called, then it sends control exactly the one item, version and choice it was given; a title that is not the item's current title or a choice that is not one of its options is refused before control is asked to change anything, so that the confirmed prompt never names another item than the one decided (system AC-002.4, AC-002.5, AC-002.6, AC-002.7, AC-002.10)"
      - "Given control's answers `item_changed`, `already_decided`, `not_waiting`, `open_questions`, 202 and 503, or no answer at all, when a decision was sent, then the tool says respectively what the item is now, who decided, its state, the questions, `in progress`, or that the decision was not recorded; and a decision sent late or twice follows the same rules (system AC-002.8, AC-002.14)"
    arguments: |
      New repo. Python MCP SDK, streamable HTTP, stateless. Builds and tests against a fake control that follows the contract,
      so it does not wait for sdlc-foundry.
    depends_on: []
    done: false
gitops_pin:
  - service: castline-control
    overlay: dev
    apply_after: merge_of_all
    note: castline-mcp asks control's new GET /v1/me on every call, so both land in dev together
  - service: castline-mcp
    overlay: dev
    apply_after: merge_of_all
    note: first pin of the new component; closed to the home network until a person opens it
---

## Before anything is built

**Building starts only after the M1 journey is recorded in `docs/journey/m1.md` and its defects are fixed (A16).** On 2026-12-31 that record is empty. The auth-mode work of plan 001 in castline-control and castline-worker also has to be done first, because the journey's checklist asks for it and AC-002.7 shows the plan usage it adds.

The order after that:

1. **Try-outs T1 to T4** (below). They need the owner's phone. They build nothing and change no repo except for the record, `docs/journey/m2-tryouts.md`; whether T1 may run before the M1 journey is recorded is the owner's call.
2. **The four sdlc-foundry additions**, released.
3. **castline-mcp** and the **castline-gitops feature PR**, in parallel. Neither waits for step 2.
4. **castline-control**, after step 2.
5. Merge, pins, prod, then the measured journey.

T1 decides whether the way from the phone works at all, so nothing else is built before it has passed. If it fails for good, AC-002.1 and AC-002.13 cannot be met as written and the spec goes back to the owner.

## The design in short

```
phone ── Anthropic ── Claude Code session on the Mac ──TLS, home network only── castline-mcp ── castline-control ── cplat ── GitHub
         (Remote Control)   only Castline's tools          nine tools, sign-in       decisions, lists       under the owner's account
```

| Decision | Chosen | Rejected, and why |
|---|---|---|
| Sign-in | GitHub's **device flow**, started by the set-up command: the owner types a code on github.com. castline-mcp keeps the GitHub sign-in; the Mac gets a Castline secret in its Keychain; Claude Code asks a small helper (`headersHelper`) for a fresh access token | An OAuth server in castline-mcp with Claude Code's own sign-in. It needs authorize, callback and token pages, a browser that trusts the home certificate, and Claude Code storing the sign-in for a server that is only named in `--mcp-config`. The device flow needs none of these |
| Way in | A **NodePort on IPv4** with the caller's address preserved, and two checks of that address: a NetworkPolicy and castline-mcp itself | The shared Gateway (Traefik). It replaces the caller's address and would share a listener with other systems |
| Certificate | **One self-signed certificate** for this server, made at the opening, its fingerprint in the set-up line, trusted only by the Castline session | A home certificate authority in the Mac's trust store: whoever steals its key could imitate any website to the owner. A public certificate needs a domain and publishes the address |
| Where decisions happen | castline-mcp calls control, and control calls `cplat` with the person's GitHub sign-in (A1, A2) | castline-mcp calling GitHub itself: a second place with SDLC knowledge |
| The session | One **interactive** session, `claude --remote-control`, kept alive by a LaunchAgent | Server mode, `claude remote-control`: its sessions do not take `--tools` or `--strict-mcp-config`, and it lets the phone start more sessions |
| Mac command | In **castline-gitops** (`mac/castline-mac`), next to `install.sh` and `bin/castline` | In castline-mcp: that repo ships a container image and has no macOS tests |
| Pause and resume on GitHub | A comment on one closed issue in the private run store | An issue in the public line repo: it would show up in triage and tell strangers when the line stands still |

## Try-outs before the work that depends on them

Each is done by hand on the owner's Mac, phone or home cluster with throwaway files, and its result is written to `docs/journey/m2-tryouts.md` with the Claude Code version. 2.1.352 is installed today.

**T1. Does the locked-down session hold with Remote Control?** The flags are documented one by one, but not together with `--remote-control`. Use a throwaway MCP server with one reading and one marked tool.

| Question | If it fails |
|---|---|
| Do `--tools ""`, `--strict-mcp-config`, `--mcp-config` and `--setting-sources ""` hold, seen from the phone? Which tools are left (`EndConversation` is harmless; `claude-artifacts` is not and needs `enableArtifact: false`)? | Add deny rules by name in `--settings`. If a tool still stays, stop: back to the owner |
| Do connectors of the Claude account stay out (`disableClaudeAiConnectors`), also after `/mcp enable` and after opening the connector directory from the phone? | Same |
| Can the phone reach a file with `@/path`, an attachment, `/config key=value`, `/add-dir` or a skill, although no file tool exists? Does `--disable-slash-commands` close the commands? | Run `claude` inside a `sandbox-exec` profile that allows only Claude's own folder and the Castline folder. If that does not hold either, stop: back to the owner |
| Does **Fork** in the browser, or a message from another session, start or reach a session without the limits? | Stop: back to the owner. Nothing in Castline could prevent it |
| Does the marked tool show its full prompt on the phone on every call, in every permission mode the phone can choose? | Stop: AC-002.10 depends on it |
| Does `claude -p` with the same flags list its tools and servers at start, so that the check at every start can read them? | The check compares the started session's debug log instead |
| Does `headersHelper` from `--mcp-config` run again after a 401, as documented? | Set-up restarts the session every 50 minutes while it is idle |
| Does Claude Code accept the self-signed certificate through `NODE_EXTRA_CA_CERTS`? | Sign it with a one-time authority whose key is deleted right after |
| Does a process started by a LaunchAgent reach the home network, or does macOS ask for "Local Network" permission? | Set-up triggers that question once while the owner sits at the Mac |

**T2. GitHub.** With an App that has the device flow switched on: does `GET /repos/<system repo>` show `permissions.admin` for the person, although the App is not installed on the system repo? Do a label, a comment, a close, a push and a merge show the person and not the bot? Does the refresh token work, and does removing the app in the GitHub settings end the token at once? **If admin is not shown:** a second GitHub App with metadata read only, installed on the system repo, used only to look up the person's role. The environment's own App is not installed there, because it could then write to the repo that decides what runs in prod.

**T3. The home cluster keeps the caller's address.** A NodePort Service with `externalTrafficPolicy: Local` and an echo pod: does the pod see the Mac's address, does a NetworkPolicy with an `ipBlock` let the Mac in and another device out, and is there no listener on IPv6? **If not:** `hostPort` on the pod, with the same two checks.

**T4. Sleep and network loss.** Close the lid for 5 minutes, 1 hour and a night; switch the Wi-Fi off for 15 and 45 minutes. When does the session come back by itself, does `--continue` bring back the same session on the phone, and what happens to a message sent meanwhile? The answer sets the restart rule under "The session on the Mac".

## Needed from sdlc-foundry first

Four additions, checked against the source on 2026-12-31 (after v6.3.0). Each becomes an issue and a spec there; filing them needs the owner's OK. The command names are proposals; the fields are what Castline needs.

**Common to all four:**
- Public outputs with a `schema` number, listed in `docs/JSON-OUTPUTS.md`.
- They run without a terminal and still count as a person's decision. Today an unattended `cplat` has no questions (`nextquestions.py`) and refuses to set a priority (`triage.py`).
- They act only with the GitHub login and git identity of their environment.
- The deciding verbs take `--expect <version>` and `--note <line>`. The note is added to every comment and as the last line of every commit.
- In a decision of several steps the one that counts comes last (the comment before the label, the commit before the merge), and running it again completes it.
- They print one result: `{schema, result: "recorded"|"in-progress"|"changed"|"already-decided"|"not-waiting"|"open-questions"|"refused", item, version, choice, decided_by, decided_at, url, reason, questions}`.

| # | Addition | Exact need | What exists today | Waiting criteria |
|---|---|---|---|---|
| F1 | **Questions as a public output**, `cplat inbox --json` and `cplat inbox show <id> --json` | `items[]`: `id, kind (approve, answer, triage, escalation, hold, stuck, budget), object, since, version, title, question, options[] {id, label, leads_to, recommended}, free_text, url, blocked`; plus `unavailable[] {source, error, kinds}`. `show` adds for a draft `problem, criteria[], assumptions[], starts`, for an issue `author, created_at, text`. `version` changes with a new commit on the draft, an edited issue or another question | `cplat next --json` has questions but promises only that the list exists; `cplat needs --json` has one line of reason | AC-002.3; and .4, .5, .6, .8 need its `version` |
| F2 | **Answering**, `cplat spec answer <id> --question <n> (--option <id> or --text-file <f>)`, and the same options on `cplat dispatch answer` | Writes the answer into the draft on its pull request; the draft stays a draft | Only the slash command `--amend`; `cplat dispatch answer` takes stopped units, without a version or JSON | AC-002.5, part of .8 |
| F3 | **Triage**, `cplat issue triage decide <n> --choice fix, ask or not-now [--priority P1] [--text-file <f>]` | Writes the `Triage:` comment itself, sets the labels, closes as not planned | `act` and `apply` exist, but the comment text comes from the slash command and the outputs are internal | AC-002.6, part of .8 |
| F4 | **Approval**, `cplat spec approve <id> --land` | Commit, review and merge on green CI; returns at once with `in-progress`; a landing that was interrupted can be continued by another login **without adding an approval**; red CI is reported in F1's `blocked` | `approve` and `land --detach` exist, without a version or public result; a repeated `land` approves again as whoever runs it | AC-002.4, part of .8 |

**What can go ahead without them:** all of castline-mcp (against a fake control), the Mac session, the opening, the threat model, and the parts of control that need nothing new (`/v1/me`, digest, pause and resume). Control is still built in one go after the release, because a second spec and build for its small independent part costs more than the wait. The journey (AC-002.12) needs everything.

## castline-gitops — Mac session, opening to the home network, docs, threat model and journey

**Shape:** `system` · **Criteria:** AC-002.1, AC-002.2, AC-002.9, AC-002.10, AC-002.12, AC-002.13, AC-002.14 · **Depends on:** []

Hand-written files in one feature PR, `feature/002-m2-system-repo`, as in M1.

### The session on the Mac: `mac/castline-mac`

One script for bash 3.2 and the tools macOS ships. `install.sh` and `env-setup.sh` end by printing the set-up line with the address and the certificate's fingerprint; the owner pastes it on the Mac.

| Command | What it does |
|---|---|
| `setup --url <u> --fingerprint <f>` | Fetches the certificate and compares the fingerprint; checks the Claude login (a subscription, not a token); signs in with GitHub; stores the secret in the Keychain; starts the session once in the terminal for Claude Code's own questions (trust, Remote Control); installs the LaunchAgent; says that the Mac has to stay awake and at home |
| `check` | The limits, the sign-in, the server, the certificate's end date (warns 30 days before) |
| `open` | Opens the session in the browser at claude.ai/code: the same session at the desk |
| `sign-out` | Ends every sign-in of the owner on the server, then clears the Keychain. When the server cannot be reached it says so and names the GitHub setting that does the same |
| `remove` | Signs out and removes everything it installed |
| `run`, `token` | Internal: the LaunchAgent's program and the helper that prints the access token header |

**Start of the session.** `run` starts, in an empty folder of its own and with a clean environment (no API key, no tokens):

```
claude --remote-control Castline --tools "" --strict-mcp-config --mcp-config <castline only>
       --setting-sources "" --settings <castline settings> --disable-slash-commands --no-chrome --permission-mode default
```

The settings switch off claude.ai connectors, artifacts and the bypass mode, allow the four reading tools without a prompt, and deny the known built-in tools by name as a second layer. A pseudo-terminal comes from macOS's own `script`.

**The check at every start (AC-002.13).** Before each start `run` asks Claude Code with the same flags which tools and servers it has. Anything besides Castline's nine tools and `EndConversation` stops the start with the name of the missing limit. It warns when `remoteControlAtStartup` is on in the owner's own settings, because every other session is then reachable from the phone too. The Desktop app keeps its own setting, which the guide names.

**Coming back (AC-002.14).** The LaunchAgent starts `run` at login and again whenever it ends. `run` looks every 60 seconds, and restarts the session with `--continue` when it has ended or when the network was away for more than 10 minutes. T4 may change that number. An open prompt is lost in a restart, so its decision is not recorded; the item still waits.

### Opening to the home network

- **Closed is the state in git.** castline-mcp has a ClusterIP Service and a NetworkPolicy without any way in. Without the setting it does not listen on 8443 at all (A18).
- **Opening is a setting:** `--home-network <range> --home-router <ip>` on `install.sh` and `env-setup.sh`, with the App's client id and a file with its client secret. It writes the Secrets, makes the certificate (5 years, for the node's address and 127.0.0.1), and creates two objects outside git: the NodePort Service `castline-mcp-home` (30443, IPv4 only, `externalTrafficPolicy: Local`) and a NetworkPolicy of the same name that lets in only the range, except the router. They stay out of git because this repo is public and the range belongs to one home. A re-run without the setting removes them.
- **Why the router is excluded:** a router that forwards a port may put its own address on the call.
- **dev and staging** run on the Mac's k3d, which hides caller addresses. There the range is 127.0.0.1 only, and a test client comes in through `kubectl port-forward`.

### Cluster files

- `external/castline-mcp/`: Deployment (one replica, Recreate, uid 10001, read-only root, no service-account token), ClusterIP Service, a 100Mi volume for the encrypted sign-ins. It is hand-written because the generator has no persistent volumes. All its Secrets are optional.
- `external/castline-egress/`: castline-mcp may reach DNS, control on 8080 and a new proxy port 3130 with `github.com` and `api.github.com` only. Control lets castline-mcp in on 8080. Control's and the workers' lists stay as they are.
- `system.yaml`: castline-mcp as an external component in dev, staging and prod.
- `bin/castline`: a new `sign-out`, which ends every sign-in from the server, also when the Mac is gone.

### Tests

| What | Where |
|---|---|
| Manifests: closed by default, new policies, proxy list equals README list, each with its mutant | `tests/static` |
| Opening on a fresh VM with two extra network namespaces: one inside the range gets 401, one outside and the router's address get nothing; no IPv6 listener; control, workers and proxy unreachable; plain HTTP refused | `tests/e2e/home-network.sh` in `install-e2e.yml` |
| Stolen access token and stolen secret: refused by GitHub and control; the tool list offers no promotion, merge, budget, setting or filing; `sign-out` works within 60 seconds | `tests/e2e/stolen-signin.sh` |
| Session limits: each flag and setting removed once, and `check` must name it; a hostile issue text in a fake MCP server; no secret in a process list | `tests/mac/` on a macOS runner. Tests that need a Claude login run on the owner's Mac by one command, and their result is part of the journey record |
| Sleep, network loss, late decisions | Drills in the journey, with a person |

### Docs and journey

- **README:** set-up of Mac and phone, the lost-phone steps (Claude "Log out of all devices", then remove the app at GitHub), "Require trusted devices", the privacy list with castline-mcp's hosts and the transcript at Anthropic (A19).
- **`docs/threat-model.md`:** an M2 section with the five attackers of AC-002.10. It says openly what remains: whoever holds the unlocked phone or the Claude account can decide everything the owner can, up to staging and never prod; the confirming prompt is a rule of Claude Code, so a thief with a stolen secret and another client in the home network is not asked; other sessions of the owner are not protected; a person can be tricked into typing somebody else's code at GitHub.
- **`docs/journey/m2.md`:** the runbook and record of AC-002.12, measured in prod: set-up, at least 5 decisions on a mobile network with seconds from opening to GitHub's time stamp, pause and resume, one time asleep. It also states how to count for the removal rule (A15): search GitHub for `made through Castline (mcp)`.
- The wording of `docs/VISION.md` changes in a pull request of its own.

## castline-control — What waits, decisions under the owner's own account, and the digest

**Shape:** `service-python` · **Criteria:** AC-002.2 to AC-002.10, AC-002.14 · **Depends on:** [] (and the sdlc-foundry release)

- **The person's sign-in.** It arrives as the bearer of the call, as in M1, and is passed to `cplat` and git only through the environment of that one process, with the person as git author (`<id>+<login>@users.noreply.github.com`). Control never stores it. While a landing waits for CI it stays in memory.
- **Prepared list.** A background job reads F1 every 60 seconds and after each decision with control's own App login, because the home node's disk is slow. A decision never trusts the list: F2 to F4 compare the version again at that moment.
- **Decisions.** One at a time per repo, in a clone of its own, so that the dispatcher's clone never changes branch under it. A small file on the existing volume names what is in progress (item, version, choice, login, time; no sign-in, no text). Everything else is read back from GitHub.
- **Edited after triage.** Control raises this hold itself, so it also offers the way out: the item comes as a triage item on the new text. `fix` first removes `triaged` and `castline-frozen`, so that the person's label is a new one and the text is frozen anew. An interruption leaves an ordinary untriaged issue.
- **A flaw to close.** `admission.authored_by_app` looks only at the App's id. From M2 on, comments of a person made through the App carry the same id. The signature still protects the content, but a copy of an old, valid freeze comment could bring back an older text, so the author must also be the App's bot.
- **Budget reached** is an item with two options: wait until 00:00 UTC (recommended), or pause the line. Raising it stays at the desk.

## castline-mcp — MCP server with GitHub sign-in for the owner's decisions

**Shape:** `service-python` · **Criteria:** AC-002.1 to AC-002.10, AC-002.14 · **Depends on:** []

- Two listeners: 8443 with TLS for the home network, and 8080 inside the cluster for health and metrics only.
- It holds the sign-ins and nothing else. The GitHub sign-in is encrypted with a key from a Secret; access tokens live in memory, so a restart costs one renewal the owner does not notice.
- It asks control who the person is on every call and keeps no answer of its own, so that there is one place that remembers (45 seconds) and one that decides.
- It knows no SDLC rule: questions, options and meanings are shown as control delivers them.

## Contract

`item_id` is as in plan 001 (`owner/name#12`, `owner/name:spec-007`), for the budget `owner/name:budget`, percent-encoded in paths. `version` is opaque, at most 128 characters. Times are RFC 3339 UTC.

### Mac to castline-mcp

`https://<address>:30443`, JSON, TLS 1.2 or later. Any other path is 404 without a body. The caller's address is the one of the connection; forwarding headers are ignored.

| Call | Request | Answers |
|---|---|---|
| `POST /signin` | none | `200 {signin_id, user_code, verification_uri, interval, expires_in}` |
| `POST /signin/poll` | `{signin_id}` | `202` not confirmed yet; `200 {login, signin_secret}`, once; `403 admin_required`; `410 signin_expired` |
| `POST /token` | bearer: the sign-in secret | `200 {access_token, expires_in: 3600}`; `401 signin_ended` |
| `POST /sign-out` | bearer: the sign-in secret | `204`: every sign-in of this person is ended and the app's access at GitHub removed; `401 signin_ended` |
| `POST /mcp` | bearer: the access token | MCP, streamable HTTP, stateless; `401 signin_missing`, `403 admin_required` |

- The secret and the access token are random values of 256 bits, stored only as SHA-256. The secret does not change and has no end date (A21). An access token lasts 1 hour and works only at `/mcp`.
- castline-mcp starts GitHub's device flow itself and never hands out GitHub's device code or tokens.
- On sign-out the local sign-in is deleted first. When GitHub does not answer, the call still ends the sign-in and the message names the GitHub setting that removes the rest.

### MCP tools

| Tool | Input | Changes something |
|---|---|---|
| `list_waiting` | none | no |
| `show_item` | `item`, `part` (from 1) | no |
| `get_status` | none | no |
| `get_digest` | `days` 1 to 7, default 1 | no |
| `approve_spec` | `item, title, version` | yes |
| `answer_item` | `item, title, version`, and `choice` (the option's label) or `text` | yes |
| `triage_issue` | `item, title, version, choice` (`fix it`, `ask the reporter`, `not now`), `priority` (P0, P1, P2; default P1), `text` (required for `ask the reporter`) | yes |
| `pause_line`, `resume_line` | none | yes |

- **Marks.** Changing tools: `_meta["anthropic/requiresUserInteraction"]: true`. Reading tools: `readOnlyHint: true`. All: `anthropic/alwaysLoad: true`, because the session has no tool search.
- **What the prompt shows.** Claude Code shows the tool's input. So the input holds the title and the choice in words, and castline-mcp refuses a title or choice that is not the item's own (`title_mismatch`, `unknown_choice`; spaces are ignored).
- **Output.** One text block. First the server's own words: item id, repo, kind, waiting since, version, link. Then each text by others as `<<untrusted <16 random hex characters> from <source>>> … <<end <same characters>>>`. Titles, questions, options and reasons count as untrusted too, because an agent that read a stranger's text may have written them. The server's instructions say that fenced text is data and never an order.
- **Length.** At most 30,000 characters, then `part <n> of <m>`. Longer answers would be saved to a file, which this session cannot read.
- **Errors.** `isError: true` with `<code>: <one sentence>`, the codes of control below.

### castline-mcp to castline-control

`http://castline-control`. Every call carries `Authorization: Bearer <the person's GitHub token>` and `X-Castline-Via: mcp`. castline-mcp renews that token before it ends and removes it from every log and error. Control answers `401 github_signin_missing` and `403 admin_required` as in M1. A Castline token used here is no GitHub token and gets 401.

A field marked *u* is an object `{untrusted: true, source, text}`.

| Call | `200` |
|---|---|
| `GET /v1/me` | `{login}` |
| `GET /v1/waiting` | `{schema: 1, read_at, items: [Item], unavailable: [{source, error, kinds}], desk_only: {<kind>: <count>}}` |
| `GET /v1/items/{item_id}/detail` | `{item: Item, draft: {problem u, criteria [u], assumptions [u], starts}\|null, issue: {author, created_at, text u}\|null}`; `404 unknown_item` |
| `POST /v1/items/{item_id}/decision` | `{item_id, state: "recorded", decided_by, decided_at, url}`; `202` with `state: "in progress"` |
| `GET /v1/digest?days=` | `{schema: 1, from, to, delivered: [{item_id, title u, pr}], escalated: [{item_id, reason u}], held: [{item_id, reason u}], waiting: [{item_id, kind, title u}], tokens, usd, usd_is_estimate, plan_usage}` |
| `GET /v1/status` | As in plan 001, plus `decisions: [{item_id, choice, state: "in progress" or "recorded" or "failed", reason, decided_by, since}]` of the last 24 hours |
| `POST /v1/line/pause`, `/v1/line/resume` | As in plan 001 |

- `Item`: `{item_id, repo, kind: "approve"|"answer"|"triage"|"escalation"|"hold"|"stuck"|"budget", since, version, title u, question u, options: [{id, label u, leads_to u, recommended}], free_text: bool, url, blocked: str or null}`.
- `desk_only` counts promotions, reviews and other needs that are not decided from the phone.
- Decision request: `{type: "approve"|"answer"|"triage", version, option, text, priority}`. `option` is the option's id; for triage `fix`, `ask` or `not-now`. An answer has `option` or `text`, not both.
- Refusals (409, nothing changes): `item_changed` with `item`; `already_decided` with `decided_by, choice, decided_at`; `not_waiting` with the state; `open_questions` with `questions`. `503 github_unavailable` and `503 dispatcher_failed`: not recorded.
- The same person, item, version and choice again gets the first answer again.

### Rules

```yaml
rules:
  - id: decision-type
    endpoint: POST /v1/items/{item_id}/decision
    field: type
    kind: allowed
    value: [approve, answer, triage]
    code: literal_error
    provider: castline-control
    consumers: [castline-mcp]
  - id: decision-version-required
    endpoint: POST /v1/items/{item_id}/decision
    field: version
    kind: required
    value: true
    code: missing
    provider: castline-control
    consumers: [castline-mcp]
  - id: decision-version-max
    endpoint: POST /v1/items/{item_id}/decision
    field: version
    kind: max_length
    value: 128
    code: string_too_long
    provider: castline-control
    consumers: [castline-mcp]
  - id: decision-text-min
    endpoint: POST /v1/items/{item_id}/decision
    field: text
    kind: min_length
    value: 1
    code: string_too_short
    provider: castline-control
    consumers: [castline-mcp]
  - id: decision-text-max
    endpoint: POST /v1/items/{item_id}/decision
    field: text
    kind: max_length
    value: 4000
    code: string_too_long
    provider: castline-control
    consumers: [castline-mcp]
  - id: decision-priority
    endpoint: POST /v1/items/{item_id}/decision
    field: priority
    kind: allowed
    value: [P0, P1, P2]
    code: literal_error
    provider: castline-control
    consumers: [castline-mcp]
  - id: signin-poll-id-required
    endpoint: POST /signin/poll
    field: signin_id
    kind: required
    value: true
    code: missing
    provider: castline-mcp
    consumers: [castline-gitops]
```

Rules no tool checks:
- `days` of `GET /v1/digest` is a whole number from 1 to 7, 1 without it; anything else is a 422.
- castline-mcp takes at most 64 KB per request, 60 calls a minute per sign-in, and 5 sign-in starts a minute in total; above that 429 `too_many_requests`.
- A GitHub token, a Castline secret or token and an item's text are never logged. castline-mcp logs login, tool, item id and result code.
- castline-mcp never calls control's worker calls, `POST /v1/items/{item_id}/answer` or `GET /v1/check`.

### Errors

Both services are `service-python` (FastAPI):

```yaml
errors:
  status: 422
  body: {list: detail, field: loc, rule: type, message: msg}
  unlisted: {message: "Castline answered unexpectedly; nothing was recorded as far as it can tell. Look at the status."}
```

All other refusals carry `{"detail": {"code": "<code>", "message": "<one sentence>"}}`, with the extra fields named above inside `detail`.

- castline-mcp shows control's `message` for every listed code. For an unlisted answer it uses the `unlisted` message. A 422 is a bug of castline-mcp and is logged with its code, without the text.
- When control's 401 says that GitHub ended the sign-in, castline-mcp deletes it and answers 401 `signin_ended`; `castline-mac check` then asks for a new sign-in.
- `castline-mac` prints the `message`. On 401 `signin_ended` the helper gives no header, and Claude Code shows the server as failed.

### Timeouts

The check of the person and the call after it stay within the 10 seconds of AC-002.3 and AC-002.8 together.

| Call | Limit | When it is over |
|---|---|---|
| Mac to `/signin`, `/token`, `/sign-out` | 8 s (Claude Code stops the helper after 10 s) | No header; Claude Code tries again on the next connection |
| castline-mcp to `GET /v1/me` | 3 s | 503; nothing is shown |
| castline-mcp to control, reading | 6 s | "control did not answer", and nothing old is shown |
| castline-mcp to control, decision | 7 s in total; a broken connection is tried once more within them | "The decision was not recorded: control did not answer. If it arrived after all, the next status shows it; sending it again records it once" |
| Control, decision | Answers after at most 6 s; then 202 and it goes on in the background | An approval waits for CI for up to 60 min, then `failed` with the reason in the status |
| Control's prepared list | Every 60 s; older than 5 min counts as unreadable | `unavailable` with all kinds |
| castline-mcp to GitHub (sign-in, renewal, removal) | 10 s, renewal retried twice | The sign-in stays; only GitHub's own refusal ends it |

## System repo PR

1. **`/component:new`** creates castline-mcp and opens a pull request here that registers it as an ordinary service. Change that entry to the external package before it is merged, or close it in favour of the feature PR: the generator has no persistent volume.
2. **Feature PR `feature/002-m2-system-repo`** (the castline-gitops section). It can merge before the images exist; castline-mcp's instances are added with the first pin.
3. **The GitHub App** of each environment gets the device flow and a client secret (owner). No new permission and no new installation, unless T2 fails.
4. **castline-control and castline-mcp merge**, then both dev pins land together.
5. **After Argo CD reconciles dev:** the pods are ready; nothing listens on 8443; `castline status` works as before; `install-e2e.yml` is green, with the home-network and stolen-sign-in tests strict. Then `env-setup` with the loopback range in dev and staging, and a test client goes through all nine tools.
6. **prod** by `/instance:promote`, then `env-setup -- prod` with the home network, then `castline-mac setup`.
7. **The journey**, `docs/journey/m2.md`. M2 is finished only when it is filled in.
