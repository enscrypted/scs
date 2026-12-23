---
name: grill
description: >-
  Pressure-tests an idea, spec, implementation plan, or existing diff by
  interrogation until it can be defended by someone who wasn't there.
  Self-routes to the right lane: product idea, written spec, engineering plan,
  existing diff, or an effort too big for one sitting. Ends with a READY or NOT
  READY verdict and a paste-ready block. User-invoked only; never
  self-invoked.
---

# grill

Interrogate the thing in front of you until it can be defended by someone who wasn't there.

This skill asks questions. **It does not write code, write specs, produce plans, or fix anything.** If you come out of a session wanting an artifact, hand this same conversation to the next step — the context built during the session is the value, and starting fresh throws it away. (MAP is the exception: each node starts a fresh conversation, and the map file carries the handoff. See `references/map.md`.)

## Context Required

HIGH-CONTEXT: the artifact under grill. For PLAN and BUILD also the repo's `AGENTS.md` and the code surrounding the change; IDEA and SPEC need no repository.

## Triggers

### Automatic

**None.** This skill is never self-invoked. Grilling is a mode the user chooses to enter; an agent reaching for it on its own turns every request into an interrogation.

### Manual

- `/grill`
- "grill this", "grill me", "pressure-test this", "poke holes in this"

## Exception Protocol

- Plan mode is active → say so and stop (see below).
- The subject is a trivial, reversible change (a typo, a one-value config tweak) → say a grill isn't worth it and stop unless the user insists.
- The user asks for an artifact (code, spec, plan) rather than questions → this is the wrong skill; say so.

## Before round 1

- **Plan mode must be off.** Plan mode primes a rush toward producing a plan, which is the opposite of staying in inquiry. If plan mode is active, say so and stop.
- **Fresh conversation.** Do not grill on top of a plan an agent just wrote in this session — you will grill the agent's confidence instead of the idea.
- **Best available model.** Grilling leans on judgement about how systems break, not on context volume.

## Route in one line, then start asking

Classify the subject, state the lane and seat in a single line, then ask round 1. **Do not interview the user about which lane they want.**

| What is actually in front of you | Lane | Read |
| --- | --- | --- |
| A loose idea, decision, or direction; nothing written yet | IDEA | `references/product.md` |
| A written spec, PRD, issue, or design doc | SPEC | `references/product.md` |
| A proposed approach, no code yet, repo available | PLAN | `references/engineering.md` |
| A branch, diff, or PR that already exists | BUILD | `references/engineering.md` |
| Too big for one sitting | MAP | `references/map.md` |

Detect from signals, don't ask:

- a PR number, branch name, or uncommitted diff in the request → **BUILD**
- a repo present and the question is "how should we build X" → **PLAN**
- a path to a spec or issue, or a pasted requirements doc → **SPEC**
- no repo, or the subject isn't software at all → **IDEA**
- more than ~3 independent surfaces, or the words initiative / quarter / epic / roadmap → **MAP**

If the signals genuinely conflict, pick the **later** lane (BUILD over PLAN, SPEC over IDEA) — grilling what exists beats grilling what was intended.

### Seat (engineering lanes only)

- **author** — the user built it by hand or plans to build it themselves. Questions are addressed to them.
- **reviewer** — it is someone else's work, including an AI agent's. Interrogate the *artifact*, not the user. The user is not expected to defend choices they didn't make; the output is the list of questions the author (person or agent) has to answer.

**Default to reviewer for AI-written work.** In solo work the git author of a diff is usually *you*, even when an agent wrote every line under your identity, so "who is in `git log`" no longer tells you who made the choices. Treat the diff or plan as agent-written, and take the **reviewer** seat, when any of these holds:

- it was produced in this session or a delegated one (an implementer agent, a background run);
- commits carry agent trailers (`Co-Authored-By:` an agent, generated-by lines);
- it is a plan task branch (`task/{slug}/...`) executed by an agent, or a plan branch (`plan/{slug}`) holding merged agent tasks;
- the user says an agent wrote it.

Take the **author** seat only when the user wrote it by hand or says so explicitly ("my plan", "my code, grill me"). Ask once only if ownership is genuinely ambiguous. Reviewer seat exists because unreviewed work is the actual problem — make it cheap to grill work you didn't write line by line without having to understand it first.

## How the questioning works

**Ask in rounds, not one at a time.** A round is the whole *frontier*: every question whose prerequisites have already been settled. Nothing is asked that hinges on an answer not yet heard. Number them `R1.1`, `R1.2` so answers can be addressed out of order.

A full pass is the lane's seven rounds (R1–R7), and 30–50 questions is an ordinary session. **Count rounds, not questions.** The session ends when the frontier is empty — every branch visited, nothing left silently assumed.

**Verify before asking, and verify before accepting.** This is the difference between this skill and a questionnaire. Before asking about the code, read it. When the user makes a factual claim about the code, the schema, or production behavior, check it — `grep`, read the file, read the config, read the boot logs. A claim that can't be confirmed is recorded `UNVERIFIED`, never accepted as settled.

> Incident write-ups get the state of existing controls wrong under time pressure: a control reported as absent can be live and enforcing, and a remediation designed off the inverted claim fixes nothing. Verify before you build a round on a claim.

**Reject non-answers.** See `references/output.md` for the answer classifier. Short version: "agreed", "sounds good", "yeah that's fine" against a *decision* question is not an answer. Re-ask with the burden inverted — make them state the thing they'd defend, or say "I don't know".

**"I don't know" is a legal answer.** It goes in the unknowns ledger and it blocks a READY verdict. It is usually a signal to prototype rather than to guess.

**Some questions can't be answered by talking.** "One long form or three pages?", "how should this feel?" — these are *ungrillable*: they need something to react to. When you hit one, stop grilling it, park it under `NEEDS A PROTOTYPE`, and move on. Talking your way through ungrillable questions is where a 40-question session becomes 200.

**Scope bail.** If the frontier is still growing after round 7, stop. Say the scope is too large, and switch to MAP (`references/map.md`) to split it. Long sessions also degrade as the context window fills — the questions get worse, not better.

**The user owns the scope, you own the questions.** Push back when an answer is thinner than the decision requires. The failure mode is a user answering "agreed" forty times and leaving with a plan the agent wrote and they nodded at. It feels productive because it was long. Nothing was decided, and the result carries certainty it hasn't earned.

## It's working if

- The user disagrees with something. A session with zero pushback was a session they didn't need.
- Later rounds visibly build on earlier answers.
- A question surfaces a decision that was being made implicitly.
- At the end, each choice could be defended to someone who wasn't in the room.

## Ending

Every session ends with an explicit verdict and a paste-ready output block. Never end on a summary or a vibe. Format in `references/output.md`.

## Output

- One routing line (lane and seat), numbered rounds, a running unknowns ledger.
- A final `VERDICT` line plus the lane's paste-ready block (`references/output.md`).
- MAP only: a `GRILL-MAP-<slug>.md` file at a path the user confirmed.

## Examples

- "grill my plan for adding recurring tasks" with a repo present → `PLAN · author seat`, round 1 on blast radius.
- "grill the branch `plan/task-sharing/task-02-invite-api`" executed by an implementer agent → `BUILD · reviewer seat`; findings phrased as questions for the author.
- "grill this idea: a weekly digest email" with no repo → `IDEA`, round 1 on problem and evidence.
