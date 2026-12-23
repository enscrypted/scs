# Prompting Principles

Rules every generated prompt follows, for Claude Code, Codex and Cursor alike.
Each rule names its basis: first-party vendor docs, or the harness's own
design (hooks, roles, the review loop). Vendors retune their guidance per
model, so re-check the sources when a model alias or CLI major version moves.
To test a wording question on your own models, the harness ships an A/B runner
in `evals/prompt-adherence/`; trust your measurement over a vendor claim, and
record the claim as a claim.

## Wording

1. **Mechanisms beat emphasis.** Louder wording (MUST / NEVER / CRITICAL) is
   not a reliable lever: what reliably changes behavior is mechanical — a role
   agent that fits the job, a prompt that names it, a hook or check that
   enforces the rule. So:
   - Write rules plainly with their reason by default; keep the repo's existing
     emphatic style where it already exists rather than churning it.
   - Reserve absolutes for invariants (the repo's data-scoping rules from
     AGENTS.md, destructive-action gates, required output fields).
   - When a rule keeps being missed, make it a hook, a named role, or a check,
     not louder text.
   *Vendor guidance:* Anthropic says emphasis makes current Claude models
   over-apply rules (prompting best practices; Claude Code best practices);
   OpenAI reserves absolutes for invariants (GPT-5.5 guidance); Cursor
   documents nothing on it.
2. **Give the reason in one clause.** "Run only the affected tests while
   iterating, because full-suite logs flood the context." A model that knows why
   generalizes correctly to cases the rule does not name. *Source: Anthropic
   best practices; Prompting Claude Fable 5.*
3. **Say what to do, not only what to avoid.** Turn stylistic "don't" rules into
   the behavior you want. Keep negatives for scope and safety boundaries.
   *Source: Anthropic best practices.*
4. **State scope explicitly.** Current models apply an instruction to exactly
   what it names and do not silently extend it to similar items. Write "every
   query in these three files", not "the query". *Source: Prompting Claude Opus
   4.8; Cursor on OpenAI models being literal.*
5. **No exhortations.** Drop "think hard", "be thorough", "don't be lazy",
   "keep going", "double-check everything". Vendors report they cause over-work
   and extra tool calls on current models. Depth is controlled by the agent's
   effort setting, not by prose. *Sources: Claude Code best practices; Anthropic effort docs;
   OpenAI via Cursor on GPT-5.*
6. **Never ask a Claude model to reproduce its reasoning in the response.** It
   can trigger a reasoning-extraction refusal on Fable 5, Opus 5 and Sonnet 5.5.
   Ask for a short explanation or a summary of actions instead. *Source:
   Prompting Claude Fable 5 / Opus 5 / Sonnet 5.5.*

## Structure

7. **Goal, Context, Constraints, Done when.** Lead with the outcome and why it
   matters, then the facts the agent cannot find itself, then constraints, then
   the check that proves completion. Describe the outcome; prescribe steps only
   when the exact path matters. *Sources: OpenAI Codex best practices; GPT-5.5
   prompt guidance; Anthropic context engineering.*
8. **Smallest prompt that keeps the contract.** Kickoff prompts are usually a
   few dozen lines, briefs fewer. Add an instruction when you have seen the
   failure it prevents, not in advance. *Sources: OpenAI GPT-5.5; Anthropic
   context engineering ("start minimal").*
9. **Cite instruction files and hooks; do not restate them.** AGENTS.md,
   CLAUDE.md and skills already load. Repeating their rules wastes context and
   creates contradictions, which hurt literal followers most. Rules that must
   hold every time belong in a hook, a deny rule or CI, not in louder prompt
   text. *Sources: Claude Code memory + best practices; Codex AGENTS.md docs;
   OpenAI archived GPT-5 guide on contradictory instructions.*
10. **Long material first, the ask last.** When pasting large documents or logs
    (roughly 20k+ tokens), put them at the top inside descriptive XML tags
    (`<ticket>`, `<review_findings>`) and the task at the end. For short
    prompts, Markdown headings are enough. *Source: Anthropic best practices.*
11. **Examples are diverse and labeled.** Use a few varied examples in
    `<example>` tags, or none. A single example gets copied too closely.
    *Source: Anthropic best practices; context engineering.*

## Agentic behavior

12. **Done when is a runnable check.** Name the command and the expected
    result, and ask for the command plus its output as evidence. If a check
    cannot run, the agent says which one and why. For bugs, require the
    regression test to fail on the base commit first. *Sources: Claude Code best
    practices; OpenAI Codex best practices; Cursor agent best practices.*
13. **Claims are audited against tool results.** Ask the agent to check each
    status claim against a tool result from the session before reporting.
    *Source: Prompting Claude Fable 5.*
14. **Scope guard.** "Deliver what was asked. Report adjacent bugs, refactors
    and missing tests at the end instead of doing them." *Sources: Prompting
    Claude Sonnet 5.5 / Fable 5.1; OpenAI GPT-6 guidance on tests.*
15. **Ask vs proceed matches the session.** Interactive: ask about genuine
    product decisions. Unattended: the user is not watching, so proceed on
    reversible choices and record them, and stop only for destructive actions,
    real scope changes, or input only the user has. Always confirm before
    destructive, irreversible or outward-facing actions. Omit "keep going"
    lines from interactive prompts. *Sources: Prompting Claude Fable 5 / 5.1;
    Claude Code best practices.*
16. **State survives the context window.** Long runs name a progress file and
    use git as the checkpoint. On restart: read the progress file, the tests and
    `git log`. Do not show the model token countdowns. *Source: Anthropic best
    practices (multi-context-window workflows); Prompting Claude Fable 5.*

## Delegation

17. **Briefs are self-contained.** A subagent does not see the parent
    conversation. Give it the objective, output format, tools and sources,
    and task boundaries (what is not its job). *Sources: Anthropic multi-agent
    research system; Claude Code sub-agents; Cursor subagents.*
18. **Name the agent and its tier.** Write "use the implementer subagent", not
    "spawn an agent". A generic agent inherits the parent's model and skips the
    role's tier. Harnesses differ in how readily they pick a role from its
    description alone, so naming the role is the portable form. The subagent
    guard hook blocks generic agents without an explicit model (it fails open
    on errors, and Codex loads it only in trusted projects). *Sources: Claude
    Code sub-agents; Codex subagents; Cursor subagents.*
19. **Delegate for parallelism or a fresh pair of eyes, not for a smarter
    answer.** The same model on the same task gives the same answer. Fan out
    independent work in one turn, and do work directly when a few tool calls
    will do. Subagent runs cost more tokens than single-agent runs. *Sources:
    Claude Code best practices; Prompting Claude Opus 5; Codex and Cursor
    subagent docs.*
20. **Fresh agent per fix round.** A resumed agent re-sends its whole history
    on every call. Start a new one with the findings, files and constraints.
    Resume only when the fix depends on that agent's reasoning. *Source: the
    orchestrator Delegation Rules.*
21. **Ask reviewers for coverage, then filter.** "Report every finding with
    severity and confidence." A reviewer told "only high severity" follows it
    literally and misses real bugs. Require `file:line` and a concrete failure
    scenario for each finding. *Source: Prompting Claude Opus 4.8 / Opus 5.*
22. **Summaries back, evidence for the pivot.** Ask for a short, outcome-first
    return sized to the task (the brief's Return section sets it), with the raw command output for any
    claim the parent will act on. The parent re-runs the decisive check itself.
    *Source: Anthropic context engineering.*
23. **A different kind of reviewer for AI-written code, and a round cap.**
    The same model tends to share its own blind spots (principle 19), so
    prompts that produce code name the shared review loop
    (`execute-task/references/review-loop.md`): fresh-context reviewer plus a
    cross-agent reviewer, at most 3 rounds. Cite it; do not restate it.
    *Source: agent-harness review policy.*

## Sources

- Anthropic: [prompting best practices](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices),
  [effort](https://platform.claude.com/docs/en/build-with-claude/effort),
  per-model pages (Fable 5 / 5.1, Opus 5, Opus 4.8, Sonnet 5.5),
  [context engineering](https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents),
  [multi-agent research system](https://www.anthropic.com/engineering/multi-agent-research-system)
- Your own measurements: `evals/prompt-adherence/` (runner and README; no
  results are shipped)
- Claude Code: [best practices](https://code.claude.com/docs/en/best-practices),
  [sub-agents](https://code.claude.com/docs/en/sub-agents),
  [memory](https://code.claude.com/docs/en/memory),
  [skills](https://code.claude.com/docs/en/skills)
- OpenAI: [GPT-5.5 prompt guidance](https://developers.openai.com/api/docs/guides/prompt-guidance?model=gpt-5.5),
  [Codex subagents](https://learn.chatgpt.com/docs/agent-configuration/subagents),
  [Codex AGENTS.md](https://learn.chatgpt.com/docs/agent-configuration/agents-md),
  [Codex best practices](https://learn.chatgpt.com/guides/best-practices)
- Cursor: [subagents](https://cursor.com/docs/subagents),
  [rules](https://cursor.com/docs/context/rules),
  [agent best practices](https://cursor.com/blog/agent-best-practices)
