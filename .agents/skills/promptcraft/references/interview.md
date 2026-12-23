# Interview Mode (`--interview`)

Opt-in. Before writing the prompt, ask the user about the gaps that would
otherwise be guessed. Skip any question the input, the issue, the plan or the
repo already answers, and say what you inferred instead.

Ask in one batch of at most four questions per round, each with 2-4 concrete
options and a recommended default. Use the harness's structured question tool
where it has one (Claude Code's AskUserQuestion); otherwise ask in plain text.
Stop after two rounds; anything still open goes into the prompt as an explicit
assumption the agent should confirm.

## Question bank (in priority order)

| Gap | Ask |
|---|---|
| Outcome | What should be different for the user when this is done? |
| Done when | Which check proves it: a test, a command, a screen you can click through? |
| Scope | What is explicitly out of scope, and which files or repos must not change? |
| Decisions | What is already decided that the agent must not reopen? |
| Risk | Does it touch auth, money, migrations, limits, privacy or external integrations? (Sets review depth.) |
| Attendance | Will you be at the keyboard, or is this unattended? |
| Harness | Claude Code, Codex or Cursor? (Default: the current harness.) Which other harness is available for the cross-agent review? |
| Delegation | Single agent, orchestrated roles, or a batch kit for a plan? |
| Tracker | Issue key, if any (`PROJ-123`, `#123`), and how is the result verified? |

Do not ask about things the harness already fixes (model tiers, commit
conventions, pre-commit checks, the review-round cap); cite them instead.
