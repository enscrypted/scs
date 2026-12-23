# The security round

Runs in **both** engineering lanes (PLAN and BUILD). **Not skippable.** If the user says "there are no security implications here," ask S1 and S2 anyway.

Every class below is drawn from a real incident, and each is phrased so that a generic security checklist would have **passed** the thing that broke. That is the point of the round: the standard checklist questions were all answerable, and the endpoint was still an open relay.

## The standard that matters

A passing answer is **structural**, not validating. "We check the address is well-formed" fails. "The recipient is derived server-side from the record and the caller cannot influence it" passes. Validation filters a bad shape; binding removes the shape.

## S1 — Caller-controlled destination

Does anything the caller supplies decide *who receives* this, or *where the data goes*? Recipient addresses, message subject and body, webhook URLs, redirect and callback targets, upload destinations, phone numbers, export targets, `reply-to`.

An endpoint that accepts a recipient, a subject and a body from its caller is not a sending endpoint with a bug — it is an open relay wearing the feature's clothes, and it lends out the sender's mail reputation.

**Passing:** the destination is derived server-side from the record. If the caller must choose, it picks by id from a set already associated with that record — never a free-text address.

## S2 — Identity, attribution, and scope

After this runs, can you name the human who did it? Is there a *scope* check, or only an *auth* check?

A credential that is scoped to a whole account or organization, carries no user identity, and is checked only for authenticity means every action is attributable to "someone with a key" and nothing finer. Authentication is not authorization.

**Passing:** a named principal reaches the audit trail, and the endpoint checks what that principal may *do*.

## S3 — Wrong surface, when a safer contract already exists

Who is the actual consumer? If it is one internal caller, why is this on a general-purpose, externally-issued credential surface?

**Grep for an existing narrower namespace or credential class before answering.** Mounting on the general surface when a constrained one already exists — one that requires a system credential and carries real user attribution — is the most common shape of this failure. Moving the endpoint to the narrower contract doesn't patch the dangerous shape, it deletes it.

**Passing:** the endpoint sits on the narrowest credential class its real consumer can present.

## S4 — Conditional authorization

Is any authorization check conditional on something other than identity and role — request format, XHR vs. full page, `Accept` header, referrer, a flag, `params[:format]`?

A permission check skipped for one request format is a straight path from a low-privilege account to whatever that endpoint returns. Read the actual filter, including its `if:`/`unless:` and any `skip_` lines.

**Passing:** the check is unconditional. If it varies, name every branch and what each permits.

## S5 — What the published spec hands an attacker

What will the public API documentation tell a credential holder about this that they didn't already know?

A public, unauthenticated spec that documents an endpoint's abusable fields by name and purpose is a build guide for the tool that abuses it. Treat generated docs as attack surface.

**Passing:** either the endpoint is safe to document in full, or it is not on a documented public surface.

## S6 — Cap the side effect, not the request

Does the limit cap the *consequence* — messages sent, dollars moved, records created — or only requests per minute?

**Do the arithmetic out loud:** `requests/min × side-effects/request × 1440`. A request-rate limit that feels strict routinely authorises a per-day side-effect volume nobody would sign off on. An attacker operating an order of magnitude *under* every request ceiling can still exhaust the side effect entirely. Request-rate limiting and volume limiting are different controls; only one of them is about the damage.

**Passing:** a volume cap on the side effect, per account and per credential, at a number justified against real usage.

## S7 — Dead limits

Does every throttle key on something that actually exists for this caller?

A limit keyed on a browser session is inert for API callers, where that session is `nil`. A limit that silently matches nothing is indistinguishable from a working one in both code and config.

**Passing:** for each limit, name the key and confirm it is populated on this code path — from a log line or a test, not from reading the config.

## S8 — Credential lifecycle

How does this credential die? Default expiry, storage at rest, rotation path, and what surfaces the fact that it is unused?

Compromise does not require a weakness in the credential itself. Long-lived credentials that were issued, never used, and never expired leak off-platform and arrive working, with no failed attempts to detect on the way in — so detection cannot come from attempt volume. It has to come from lifecycle.

**Passing:** a default expiry, hashed at rest, a rotation path, and a report of issued-but-unused credentials.

## S9 — Adoption kill-condition

If the intended consumer never calls this, what turns it off, and on what date?

An external surface built for a single consumer that never adopts it is not neutral. It is an attack surface being maintained for nobody, and the first traffic it ever sees may be hostile.

**Passing:** a date and the check that runs on it. New external surfaces ship with an adoption check; zero usage by that date means it gets disabled. This is the engineering half of the product lane's falsifiability round.

## S10 — Blast radius on compromise

Assume the credential leaks off-platform tomorrow. Enumerate what it can read, write, and send. **Write the list.**

Read access is the half people estimate; write access is the half they forget. A caller that can create records can manufacture the object it needs in order to trigger the thing you were worried about.

**Passing:** an explicit list. If it is long, that is the finding.

## S11 — Cleanup path

When this is abused, what has to be deleted, and who owns that?

Code weaknesses get attention; the data an attacker leaves behind does not. A patch closes the door and leaves the furniture. In reviewer seat this belongs in the output whether or not the author raised it.

**Passing:** a written cleanup step and a query that identifies the affected rows.

---

## Verify claims about production

Before repeating any assertion about how production behaves — whether a control is enabled, what the limits are, how much traffic something gets, who called what — check it against the deployed config, the boot log, or the APM. Incident write-ups get this wrong under time pressure, and a remediation designed off an inverted claim about an existing control fixes nothing.

## Worked examples

This skill is shared across repos, so no incident specifics are in it. If a round needs a concrete case — the endpoint, the numbers, the exact bypass — ask the user whether an incident record exists for this codebase and read it before relying on it.
