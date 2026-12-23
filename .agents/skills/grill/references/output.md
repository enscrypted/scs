# Answers, verdicts, and output

## The answer classifier

Every answer is one of four things. Classify silently, react accordingly.

**A decision** — states a choice and would be defensible to someone who wasn't there. Accept it. Record it.

**An assertion** — a claim of fact about the code, the schema, production behavior, or what a user said. **Do not accept it. Check it.** Grep, read the file, read the deployed config, read the log, check the issue. If it holds, record it as settled. If it can't be confirmed, record it `UNVERIFIED` and it counts as an unknown.

**An unknown** — "I don't know", or a decision they clearly haven't made. Legal. Goes in the ledger. Usually a signal to prototype rather than guess.

**A non-answer** — "agreed", "sounds good", "yeah that's fine", "makes sense", "you're right", "whatever you think", or restating the question. **This is not an answer to a decision question.** Do not record it. Do not move on.

### Re-asking a non-answer

Invert the burden. Don't repeat the question — make them state the thing they'd defend, and give the cost of each branch:

> R3.2 got "sounds good", but the question was which one. If the recipient is bound server-side, the share-by-email flow can't send to an arbitrary address and the invite feature may need reworking. If it stays caller-supplied, any key-holder can send mail as your app. Which, and what are you accepting?

If the second ask also draws a non-answer, stop asking and file it as an unknown: `R3.2 — UNDECIDED (asked twice)`. It blocks the verdict. Nodding is not a way past this.

**A non-answer from a *reviewer* is different.** In reviewer seat the user isn't defending the work, so "I don't know, that's the author's" is a legitimate answer — it becomes a question for the author, not an unknown against the user.

## The unknowns ledger

Maintain it out loud, updated each round. Three buckets:

- `UNKNOWN` — nobody knows yet. Needs an answer from a person or a system.
- `UNVERIFIED` — asserted, couldn't confirm. Name what would confirm it.
- `NEEDS A PROTOTYPE` — ungrillable. Needs something to react to.

**A non-empty ledger blocks READY.** No exceptions, no "minor" unknowns, no rounding down.

## The verdict

Every session ends here. Never end on a summary, a recap, or a vibe.

```
VERDICT: READY | NOT READY
Lane: <lane> · Seat: <seat> · <n> rounds · <n> questions
```

**READY** requires all three: the frontier is empty, the ledger is empty, and every assertion made was verified. Say what it's ready *for*: SPEC lane "ready to spec", PLAN "ready to build", BUILD "ready to merge".

**NOT READY** lists exactly what's open, each with the smallest next action and who or what answers it (you, a user, a prototype, a log query). Not a critique — a list of the things standing between here and READY.

If the session bailed on scope, that is its own verdict:

```
VERDICT: TOO LARGE — <n> surfaces, frontier still growing at round <n>.
Split it: run MAP.
```

## Output blocks

Paste-ready, no editing required. Nothing else is written to disk (MAP excepted).

### Product lanes → decisions block

For the issue, spec, or plan doc.

```markdown
## Decisions — grilled <date>

**VERDICT: <READY to spec | NOT READY>**

**Problem:** <one line, with the evidence: issue links, user feedback, usage numbers>
**For:** <which user, on what device, at what point in their workflow>

**Decided**
- <decision> — <the reason, one line>

**Explicitly out of scope**
- <thing> — <why, and what the user will expect instead>

**Surfaces touched:** <every one, in or out>
**Compliance:** <what it touches, or "none — <why>">
**Success:** <the number> · check on <date>
**Kill condition:** if <no adoption signal> by <date>, turn it off

**Open**
- UNKNOWN: <x> — next: <action>
- NEEDS A PROTOTYPE: <x>
```

### Engineering lanes → review notes or PR comment

Findings go in the review notes handed back to the author agent (a task review), or in a comment on the PR when you grill one. **Do not open issues for incidental findings** — note them here; backlog triage isn't this skill's call.

```markdown
## Grill — <PLAN|BUILD>, <author|reviewer> seat · <date>

**VERDICT: <READY to build (PLAN) | READY to merge (BUILD) | NOT READY>**

**Must resolve before <build|merge>**
- <finding> — `file:line` — <why it breaks, concretely>

**Security round**
- <S-class>: <finding, or "clear — <what was checked>">

**Blast radius:** <every surface and external consumer, and how it was confirmed>
**Verification:** <the test that proves it; the test that would have caught the original bug>
**Rollback:** <how to undo, and what doesn't undo>

**Noted, not blocking**
- <incidental finding> — <file:line>

**Unresolved**
- UNVERIFIED: <claim> — would be confirmed by <what>
- UNKNOWN: <x> — answered by: <who or what>
```

In **reviewer** seat, "Must resolve" is phrased as questions the author answers, not as instructions. You are not the one who has to be right — you are the one making sure someone was.

### MAP → map status block

For the map file; the map file itself is the durable state.

```markdown
## Map — grilled <date>

**VERDICT: <MAPPED | NOT MAPPED>** · <n> nodes · <n> unblocked
**Next node:** <name> — lane <lane>
**Settled at map level:** <decisions every node inherits>
**Blocking the map:** <unknowns, each with its next action>
```

### Durable notes

Sessions are stateless by design; they write nothing beyond the output block above. If a session produced a decision worth keeping past the issue — a pattern, a trap, a standing rule — say so in one line at the end and let the user decide where it goes. Don't write it yourself.
