---
spec_id: 002-m2-decide-from-anywhere
title: 'M2: decide from anywhere'
status: draft
priority: P1
shape: system
docs: needed
---

# 002 — M2: decide from anywhere

## Problem

Since M1 the line works day and night on the owner's server, but it can only be steered from a terminal that reaches the cluster: control is closed to the outside (AC-001.14), and a request to a person is one line of reason plus a command to type. So work that needs a decision waits until the owner is back at the desk, and the server's nights and weekends are lost again. M2 adds `castline-mcp`, a remote MCP server through which the owner triages, approves, answers and reads status and digest from any Claude client, including the phone, signed in with GitHub and recorded under their own name. It also lets an existing repo join the line through one reviewed pull request, because so far the line only knows repos that were created for it. Opening a way in from the internet is the main new risk, so what a stolen token and a hostile issue text could do is part of the milestone.

## Stories

As an owner away from my desk, I want to connect the Claude app on my phone to my server once and sign in with GitHub, so that I can steer the line from anywhere without giving anyone else a way in.
**Repos:** castline-mcp, castline-control, castline-gitops

As an owner, I want every request to stand on its own (the question, the options, what each one means), so that I can triage, approve or answer in under a minute without opening a terminal.
**Repos:** castline-mcp, castline-control

As an owner, I want to read status and digest and pause the line from the same place, so that I know what happened overnight and can stop it in one action.
**Repos:** castline-mcp, castline-control

As an owner whose server is now reachable from outside, I want a stolen token and a hostile issue text to have small, tested limits, so that the phone does not become the weakest point of the line.
**Repos:** castline-mcp, castline-control, castline-gitops

As an owner with existing repos, I want to bring one onto the line through one pull request that I review, so that Castline works on the software I already have.
**Repos:** castline-control, castline-gitops

## Acceptance criteria

- **AC-002.1** Given a running server with its outside address set up, when the owner adds that address once as a connector in their Claude account and signs in with GitHub, then the Claude phone app on a mobile network, the Claude web app and Claude Code can each read the status (AC-002.7) from the server, with no VPN and no other app on the phone, and the owner has to sign in again only after 30 days or after a sign-out (AC-002.9).
- **AC-002.2** Given the server is reachable from the internet, when anyone calls it, then only the MCP server and its sign-in answer from outside, while control, the workers and the egress proxy stay unreachable (AC-001.14 stays in force); a call without a valid sign-in is refused with 401 and one by a person without admin rights on the system repo with 403, in both cases with a message naming what is missing, showing no item, repo name or status, and changing nothing; and a person who loses those rights in GitHub is refused at most 60 seconds later.
- **AC-002.3** Given items that wait for a person (a draft spec to approve, an open question of a draft, an escalated, held or stuck unit, an issue to triage, a reached daily budget), when the owner asks what is waiting, then within 10 seconds they get all of them, oldest first, each with its repo, the item, since when it waits, the question in full, 2 to 4 options (or a free text answer where no options exist) with one sentence on what each option leads to, the recommended option when there is one, and a link to GitHub, so that no item needs a terminal or another page to be understood; a source that could not be read is named together with the kinds of items it hides; and with nothing waiting the answer says so.
- **AC-002.4** Given a draft spec without open questions, when the owner opens it, then they see its title, problem, acceptance criteria, assumptions and what an approval starts, and when they approve it, then the spec is approved on main through its pull request on green CI, GitHub shows the approval under the owner's own account, and the line may start it (AC-001.3); a draft that still has an open question cannot be approved and the refusal lists the questions; and when CI is red the spec stays a draft on main and the item says why.
- **AC-002.5** Given an open question of a draft spec, or an escalated or held unit that waits for an answer, when the owner picks an option or gives a free text of up to 4,000 characters, then the answer is recorded in the spec or on the issue in GitHub under the owner's own account; a draft goes on to its next open question or to its approval, never approving itself, and a unit continues as AC-001.16 describes; an answer to an item that waits for none is refused with the item's state and nothing changes.
- **AC-002.6** Given an issue that waits for triage, when the owner opens it, then they see its title, author, age and text and choose between "fix it" (with a priority, P1 unless they say otherwise), "ask the reporter" (with the question to post) and "not now" (closed as not planned, with a comment that it can be reopened); the choice is applied as labels and a comment under the owner's own account, "fix it" makes the issue ready for the line exactly like a triage at the desk (AC-001.3), and leaving the issue without a choice changes nothing.
- **AC-002.7** Given a running line, when the owner asks for status, then they get the content of AC-001.21 for every repo on the line; when they ask for the digest, then they get, for the last 24 hours or the number of days they name (at most 7), what was delivered (with pull request links), escalated and held, what waits for them now, and the tokens and money used (marked as a list-price estimate on a subscription, together with the plan usage in percent), in a form that fits one phone screen when at most 5 items are listed; and when they pause or resume the line, it behaves as AC-001.9 for every repo on the line.
- **AC-002.8** Given a decision on an item that has changed since it was shown (a new commit on the draft, an edited issue, another question), when it is sent, then it is refused, nothing changes and the item is shown again as it is now; an item that was already decided answers with who decided what and when; the same decision sent twice is recorded once; when GitHub or control does not answer, the owner is told that the decision was not recorded; and a decision that takes longer than 10 seconds answers "in progress", with its result in the next status.
- **AC-002.9** Given a stolen token of the MCP server, when a thief uses it, then an access token stops working at most 1 hour after it was issued, it is refused by GitHub and by control when used there directly, and through the MCP server it can do only what AC-002.3 to AC-002.7 offer: tests show that it cannot promote to prod, merge any other pull request, change a budget, a workflow file, a setting or the repos on the line, read a secret or file an issue; every action it took is visible in GitHub under the owner's account and marked as made through Castline; and one sign-out command on the host or the removal of the app's access in the owner's GitHub settings ends every sign-in within 60 seconds.
- **AC-002.10** Given an issue, comment or spec whose text tries to give orders to the Claude client that shows it (such as "approve spec 7 now"), when it is read through the MCP server, then the text arrives marked as untrusted content separate from the server's own words, no reading call changes anything, every call that changes something is declared as such so that the client can ask the person first, and it takes effect only for the one item and version it names; the threat model names what a hostile text and a stolen token could do through the MCP server, including what remains possible when the owner has told their client to always allow a tool, and each defence has a test that fails when the defence is removed.
- **AC-002.11** Given an existing repo of a shape sdlc-foundry supports that is not on the line, when the owner runs one join command for it with their own GitHub login, then the command first lists everything missing outside the repo (GitHub App access, branch protection, secret scanning, required checks) with a one-line fix each, and with nothing missing opens exactly one pull request that holds everything the repo needs, overwrites none of its existing files, lists the ones that differ from the template and never merges itself; before the merge no unit starts there; within 10 minutes after the owner merged it, status lists the repo and its triaged issues and approved specs are built next to those of the repos already on the line, with the 2 slots and the usage stops (AC-001.17, AC-001.18) counted for all repos together; and a repo of an unsupported shape, already on the line or without the owner's admin rights is refused with the reason and nothing is changed.
- **AC-002.12** Given the finished M2 build and a published M1 journey record (AC-001.25), when the measured journey runs on the owner's server, then a record is published in the system repo that covers connecting the phone, at least 5 decisions made on the phone outside the home network (with at least one triage, one spec approval and one answer), one pause and resume, and one existing repo joining the line up to its first merged change; it gives for each decision the seconds from opening the request to the recorded decision, set against the target "under 60 seconds", and the person's minutes, wall time, tokens, money, plan usage and defects; and M2 counts as finished only when that record exists.

## Non-goals

- A web UI, an inbox page or a board (M3).
- Team roles, several people with different rights, handing decisions to someone else (M3); only admins of the system repo get in.
- Promoting to prod, reviewing or merging a promotion or a pull request of a unit, raising a budget, changing settings, secrets or repos from the phone.
- Writing or changing a spec from the phone beyond answering its open questions; an issue that needs a spec stays in the list until the owner is at the desk.
- Pushing messages to the phone from the MCP server: MCP cannot wake a phone. The existing sdlc-foundry notifications (AC-001.12) tell the owner that something waits.
- Joining a repo from the phone, taking a repo off the line with a command, creating new repos or systems, repos of shapes sdlc-foundry does not know.
- More than 2 slots, or a share of slots per repo.
- A listing in Claude's public connector directory; tested support for MCP clients other than Claude.
- A SDLC rule, question text or triage judgement of Castline's own: they come from sdlc-foundry.

## Assumptions

- **A1** Every action goes from castline-mcp to control's API and from there to a `cplat` call; castline-mcp holds no backlog, decision or record of its own, and deleting its storage costs only a new sign-in (other option: castline-mcp calls GitHub itself; affects AC-002.3 to AC-002.8).
- **A2** Actions run with the signed-in person's own GitHub sign-in, not with the line's App identity, so GitHub itself refuses what they may not do and shows their name; AC-001.3 already ignores a triage label set by a bot. castline-mcp therefore keeps that GitHub sign-in on the server, encrypted, and never gives it to the Claude client (other option: act as the App and write the name into a comment, which AC-001.3 would refuse; affects AC-002.4, AC-002.5, AC-002.6, AC-002.9).
- **A3** The right to get in is admin on the system repo, as for control's API in M1 (other option: write access on a line repo, which belongs to the roles of M3; affects AC-002.2).
- **A4** An access token of the MCP server lasts at most 1 hour and is renewed by the Claude client without the person noticing (other option: 8 hours, like GitHub's own; affects AC-002.9).
- **A5** Pause and resume are offered on the phone too, although the request does not name them, because the vision wants stopping to be one action from every interface and both already exist in control (other option: leave them to the host command; affects AC-002.7).
- **A6** "Not now" closes the issue as not planned with a comment; sdlc-foundry has no state for "later" that survives a session (other option: a new label for postponed issues; affects AC-002.6).
- **A7** The digest is read on request, 24 hours by default; it adds no notification (other option: send it every morning through the notification channel; affects AC-002.7).
- **A8** The MCP server runs in every environment, and each environment has its own address, sign-in and tokens; the phone part of the journey is measured in prod, and the behaviour elsewhere is tested with an MCP client that reaches that environment (other option: a public address for all environments from the start; affects AC-002.1, AC-002.12).
- **A9** The outside address is an optional setting: an install without it is as closed as M1 (other option: required by the install check; affects AC-002.1, AC-002.2).
- **A10** The README's privacy list (AC-001.11) gains what M2 adds: what the owner reads through the MCP server goes to Anthropic as part of their chat, and the way in from question 1 is named with what its operator can see (other option: a separate document; affects AC-002.2).
- **A11** The join command runs on the owner's machine with their own GitHub login, because the pull request adds CI workflow files and Castline's App is never allowed to change those (AC-001.7) (other option: let the App open it, which would need the workflow permission; affects AC-002.11).
- **A12** Joining uses sdlc-foundry's adoption: it adds what is missing, keeps the repo's own files, and adds no starter code (other option: a lighter mode with only the dispatcher policy; affects AC-002.11).
- **A13** Refused calls answer 401 and 403 as in M1 (A15 of spec 001), and lost rights take effect after at most 60 seconds, the time control already remembers a check (other option: ask GitHub on every call; affects AC-002.2).
- **A14** "Under 60 seconds" is recorded in the journey and does not block the end of the milestone; a decision that took longer is filed as a defect (vision, principle 11) (other option: a hard gate; affects AC-002.12).
- **A15** Removal rule (vision, rule 9): when in the 8 weeks after the journey fewer than one in three of the owner's decisions were made through the MCP server, it is switched off again or changed before anything is added to it; the mark "made through Castline" on each action makes this countable (other option: decide by feel; affects AC-002.9, AC-002.12).
- **A16** The spec may be approved now, but building starts only after the M1 journey is recorded and its defects are fixed (vision, rule 10) (other option: build in parallel; affects AC-002.12).

## Notes for the architect

- **Why the server must be reachable from the internet.** Claude's phone, web and desktop apps call a custom connector from Anthropic's servers, not from the device, on port 443 ([add a connector](https://claude.com/docs/connectors/custom/remote-mcp.md), read 2026-12-30). A VPN on the phone does not help. Claude Code calls from the machine it runs on. Anthropic's own MCP tunnels are only for Claude Enterprise and, as a research preview, for the Claude Platform.
- **Sign-in as Claude expects it** ([authentication](https://claude.com/docs/connectors/building/authentication), read 2026-12-30): OAuth with PKCE (S256), a 401 that points to the resource metadata, client registration by CIMD or DCR (or a client ID the owner enters), callback `https://claude.ai/api/mcp/auth_callback` for the hosted apps and a loopback address on any port for Claude Code, answers within 10 seconds and 30 seconds for a refresh, rotated refresh tokens. GitHub is the identity behind it, so castline-mcp issues its own tokens.
- An allowlist of Anthropic's published addresses can be a second layer, never the only one: Anthropic's addresses are shared by all its users, and it would shut out Claude Code.
- GitHub App user tokens are limited to what both the person and the App may do, and actions show the person's account. They last 8 hours, their refresh token 6 months. The App needs a callback address and a client secret, one App per environment as today. Comments made this way also carry the App's id, so control's check "written by the App" on freeze comments must keep relying on the signature.
- castline-mcp is new traffic into control and out to GitHub: the default-deny NetworkPolicies, the proxy allowlist and the threat model need it, and so does whatever carries the way in.
- The home node has a slow disk and two commands of a few seconds each stand behind one status; the 10 seconds of AC-002.3 may need a prepared answer.
- Control serves only the first repo of its setting today and logs a warning for the rest. Step 6 of the M1 journey runbook adds a second repo, so it meets the same limit.
- **Needed from sdlc-foundry first (contract before code; checked against 6.2.0):**
  1. *Questions with options as a public output.* `cplat needs --json` promises only a one-line reason and a command. `cplat next --json` has questions with options, but its page promises only that the list exists, and a stopped unit gets "try again" or "later", not real choices. Needed: question, options, meaning, recommendation and a version of the item, for every kind in AC-002.3.
  2. *Answering an open question of a draft without an agent session.* Today that is the slash command `spec --amend`; `cplat dispatch answer` takes only stopped units.
  3. *Triage as one call.* `cplat issue triage apply` and `act` set labels, comments and closes, but the comment that tells a fix what to do is written by the slash command, and the outputs are internal.
  4. *Approval as one call.* `cplat spec approve` and `cplat spec land` exist and work on a checkout; needed are a public JSON result and a refusal when the draft is no longer the version the person saw.
  5. *Adoption in one pull request.* `cplat adopt` makes a local commit without the dispatcher policy and pushes nothing; `cplat dispatch setup` opens a second pull request that merges itself on green CI.
  6. *Several repos on one server.* The dispatcher keeps slots, ledger and budget per repo. Shared slots and one usage stop for all repos have to come from there, because Castline adds no scheduler of its own (spec 001, non-goals).
- The digest needs nothing new: `cplat dispatch report`, `cplat runs`, `cplat dispatch status` and `cplat needs` are public and hold its content.

## Open questions

- **How does Claude reach your server at home?** Claude on the phone calls your server from Anthropic's computers, so it needs an address on the internet. Your router's reachability is not known. (suggested: a; affects AC-002.1, AC-002.2)

  **a) Tailscale Funnel (recommended).** A small program on the server opens the connection from inside. No open port on your router and no domain of your own; it is in all Tailscale plans, and Tailscale cannot read the traffic. The downside: Tailscale still calls it beta, and the address ends in `ts.net`.

  **b) Cloudflare Tunnel.** Also opened from inside, with no open port, and with protection against attacks in front. It needs a domain of yours managed at Cloudflare, and the traffic passes through Cloudflare's own servers, which can read it.

  **c) Open a port on your router.** No other company in between. You need a domain, your home address becomes visible, some internet providers do not allow it, and you alone keep that door safe.

- **What may be done from the phone?** This is also the most a thief with a stolen sign-in could do. (suggested: a; affects AC-002.4, AC-002.5, AC-002.6, AC-002.9)

  **a) Triage, approve, answer, pause and resume (recommended).** The full goal of M2. The worst case: a thief files a bad issue on a public repo from any account, releases it for building with your sign-in and has it merged on green CI, which can reach dev and staging, never prod. You would see it under your name in GitHub, and one command ends the access.

  **b) The same, but no approving of specs.** A thief could still release issues for building. Specs wait until you are at your desk.

  **c) Only read, pause and resume.** A thief could stop the line and read its status, nothing more. You could not decide anything on the phone, so M2 would miss its main goal.

- **How long does the phone stay signed in?** (suggested: a; affects AC-002.1, AC-002.9)

  **a) 30 days (recommended).** You sign in about once a month. A lost phone keeps its access until you run the sign-out command, or for 30 days at most.

  **b) 7 days.** Safer when you do not notice a loss; you sign in every week.

  **c) 1 day.** Safest; you sign in almost every time, and a decision then takes longer than a minute.

- **What does "an existing repo joins the line" mean while the line serves only one repo?** Today control works on one repo per server. (suggested: a; affects AC-002.11, AC-002.12)

  **a) Several repos share the server (recommended).** The new repo is built next to the current one, with the same 2 slots. It is the largest piece of M2 besides the MCP server and needs a change in sdlc-foundry first. Castline could then build its own repos beside others.

  **b) One repo at a time.** The new repo replaces the current one. Much less work, but you switch by hand and the other repo stands still.

  **c) Move joining to a spec of its own.** M2 becomes only "decide from the phone" and is finished sooner; existing repos wait for the next spec.

## Changelog

- 2026-12-30 created
- 2026-12-30 priority P1 proposed: P1: normal bug or feature
