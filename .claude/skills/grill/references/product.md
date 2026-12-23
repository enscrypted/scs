# Product lanes — IDEA and SPEC

**IDEA** = nothing written, grill the thinking. **SPEC** = a document exists, grill the document *and* the evidence under it.

Same seven rounds. In SPEC, read the doc first and quote it back — a question that cites the spec's own line gets a real answer; a generic question gets a generic one.

## Read before round 1 (SPEC)

The spec, the linked issue or design doc, and whatever evidence they cite. Then check the evidence yourself. A spec that says "users are asking for this" with no source is a spec whose first round is about evidence, not scope.

---

## R1 — Problem and evidence

- Who is this for — you, a specific user, a market? Name them, not a segment.
- Who hit this problem, and where is it written down — an issue, a user message, your own usage notes, a review, an analytics query?
- How many, and how often? What does it cost them when it happens?
- What are they doing today instead? Every real problem has a workaround; if there's no workaround, question whether there's a problem.
- Is this one person's request wearing a market's clothes — or your own itch wearing a user's?

**Verify, don't accept.** Open the issue, the feedback thread, the analytics, the store reviews. "Users want it" is rejected without a source. And watch the difference between *someone told you* and *you have not heard from them* — silence is not agreement, and a user with no signals often just hasn't been asked.

## R2 — Scope boundary

- What is explicitly **out**? Write the list.
- Enumerate every surface the behavior touches: web, mobile, desktop, offline, notifications, email, exports, the public API, settings, any assistant or automation. For each one — in or out, and if out, does the product still make sense?
- What does a user reasonably expect to work that you're not building? That's not scope creep, that's the bug report you're pre-writing.

**Why the enumeration is mandatory:** a notification preference that covers only some of the places that send notifications ships whenever the "out of scope" section is written before anyone lists the senders. Enumerate first, then cut.

## R3 — Users and workflow

- Which user, in which role? If there are several (for a task tracker: the person who creates a task, the assignee, someone who only reads it), which one is this for?
- Where are they and on what device when they use it? Ask whether offline, mobile, or low-bandwidth use matters — don't assume either way.
- What happens at the point in the workflow *before* this, and *after*?
- Who is the second user who sees the output, and do they know what it means?

## R4 — Compliance and consequence

Mandatory in this lane. Take the legal, privacy, platform-store, or contractual rules that govern the output from the repo's `AGENTS.md`; if there is no repo or it is silent, ask what rules apply.

- If this produces or modifies a record someone relies on, what happens when it's wrong?
- Who outside the product sees the output — a platform reviewer, an auditor, a customer's customer? Does this change what they expect to receive?
- Can a wrong answer here look like success when it is a failure?
- Personal data, retention, deletion, consent, immutability — does anything here touch data that must be protected, kept, or never changed after the fact?

## R5 — Success and falsifiability

- What number moves, and where do you read it?
- **What would tell you this failed?** If nothing could, this isn't a decision, it's a preference.
- When do you check? Put a date on it.
- **What turns it off if nobody uses it?** Name the date and what "nobody" means in numbers.

**Why the kill-condition is a real question:** a surface built for one intended consumer that never adopts it doesn't sit there harmlessly. Nobody checks adoption, so nobody notices there is nothing to keep, and the only traffic it may ever see is hostile. Unused surface isn't neutral; it is liability that still has to be maintained and defended.

## R6 — Cost of being wrong

- What does this displace? Your time is the budget: every yes is a no elsewhere — name it.
- What does it cost to reverse after people are using it?
- What does it commit you to supporting forever?
- If this is wrong, do you find out in a week or in a year?

## R7 — Ungrillable flush

End every product session here. Ask what's left that **can't** be settled by talking:

- layout, density, how many screens, how the interaction feels
- anything where the honest answer is "I'd have to see it"

Park those under `NEEDS A PROTOTYPE` and stop. Do not guess at them, and do not let the conversation keep rephrasing them — that's where a 40-question session turns into 200 and the scope grows to fill the uncertainty. Build the throwaway, look at it, come back and answer in one line.

---

## Handing off

The value of the session is the context just built. To write the spec, continue in **this same conversation** — do not start fresh. If the grilled thing turns out to need an engineering plan, switch to `references/engineering.md` in the same conversation too.
