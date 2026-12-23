# Harness Blocks

Every generated prompt shares one body and ends with exactly one block from this
file, chosen by `--harness` (default: the harness running promptcraft). The
block covers what differs between harnesses: how agents are named and spawned,
where model and effort are pinned, how instruction files load, and what can be
enforced by a hook instead of prompt text.

Measured on Claude Code 2.1.296 and Codex CLI 0.164.0.
Cursor rows come from Cursor's docs and are not live-tested. Re-run
`evals/prompt-adherence/run.py` after a major CLI upgrade.

## Cross-harness facts

| | Claude Code | Codex | Cursor |
|---|---|---|---|
| Instruction files | `CLAUDE.md` (here: `@AGENTS.md` import), delivered as a user message, plus `~/.claude/CLAUDE.md`. Subagents load it too, except Explore/Plan and `omitClaudeMd` agents | `AGENTS.md` chain root→cwd, one file per directory, 32 KiB combined cap, built once at startup. The system prompt tells the model to obey it | `.cursor/rules/*.mdc` (`alwaysApply` / `description` / `globs`), plus root and nested `AGENTS.md`; the CLI also reads `CLAUDE.md` |
| When it delegates | On its own, from agent `description`s ("use proactively") | Only when a prompt, AGENTS.md or skill asks for it | On its own, from `description`s ("use proactively", "always use for") |
| Naming an agent | "Use the implementer subagent to ...", `@agent-implementer`; `claude --agent orchestrator` runs the whole session as that agent | "Have the implementer agent ..." (matched by the TOML `name`) | `/implementer ...` or "Use the implementer subagent to ..." |
| Model / effort | Agent frontmatter `model` + `effort`. A general-purpose agent inherits the parent's model | Agent TOML `model` + `model_reasoning_effort` (wins over spawn defaults); otherwise inherits the parent | Agent frontmatter `model` (`inherit` or an ID, e.g. `[effort=high]`) |
| Agent files | `.claude/agents/*.md` | `.codex/agents/*.toml` | `.cursor/agents/*.md`; also reads `.claude/agents/` and `.codex/agents/` |
| Skills | `/skill-name`; auto by description | `$skill-name`; auto by description | `/skill-name`; auto by description |
| Hard enforcement | `PreToolUse` hook on `Agent` can deny by `subagent_type`, even under bypass permissions. The agent-harness subagent guard does this | `PreToolUse` on `collaborationspawn_agent` (matchers are full-match), deny JSON with **exit 0**, trusted `.codex/` only. The agent-harness subagent guard does this | `subagentStart` hook (`subagent_type`, `subagent_model`); exit 2 or `permission: deny` blocks. Guard wired, not yet live-tested |
| Headless test | `claude -p --output-format stream-json --verbose` | `codex exec --json -C <dir> "<prompt>" </dev/null` (not `--ephemeral`, see gotchas) | `cursor-agent -p --output-format stream-json --workspace <dir> --trust --force` |

## Block: Claude Code

Paste under `## Harness: Claude Code`, filling in the role names:

```markdown
- Delegate by role, by name: "use the implementer subagent", "use the reviewer
  subagent", not "spawn an agent". Each role pins its own model and effort; a
  general-purpose agent runs on this session's model at this session's cost.
  Use one only when no role fits, and set `model` on the call.
- Fan out independent work in one turn. Do small lookups yourself instead of
  spawning an agent for a couple of tool calls.
- Each fix round gets a fresh agent with a short brief (findings, files,
  constraints). Resume an agent only when the fix depends on its reasoning.
- Subagents load CLAUDE.md/AGENTS.md (except Explore and Plan), so briefs carry
  task facts, not repo rules.
```

Launch a kickoff as the orchestrator itself so its model and rules apply to the
main thread: `claude --agent orchestrator "$(cat prompt.md)"`.

## Block: Codex

Paste under `## Harness: Codex`:

```markdown
- Delegate explicitly: Codex only spawns agents when asked, and only uses a
  custom agent's model and instructions when the spawn names its agent type.
  Name the agent and the work: "Have the implementer agent add X and run the
  tests; wait for it, then have the reviewer agent check the diff." Say whether
  to wait for all agents before continuing.
- Agents are defined in `.codex/agents/*.toml` and load only in a trusted
  project. A generic (`default`/`worker`) spawn without a model runs on this
  session's model; the agent-harness subagent guard blocks it.
- Each fix round gets a fresh agent with a short brief (findings, files,
  constraints).
- The user's instructions take precedence over skill and AGENTS.md guidance
  where they conflict; say so when you deviate.
- Implement reversible choices with reasonable assumptions; the
  "Asking vs proceeding" section of this prompt governs product decisions and
  destructive actions.
```

Keep the rest of the prompt outcome-first (goal, success criteria, allowed side
effects, stop rule) and avoid long step lists and plan/preamble mandates, which
can make Codex-tuned models stop early (OpenAI Codex prompting guide).

## Block: Cursor

Paste under `## Harness: Cursor`. Cursor guidance comes from its docs and has
not been live-tested here.

```markdown
- Delegate by name: "/implementer add X" or "use the implementer subagent".
  Subagents start clean, so give each one the full task facts. A subagent cannot
  launch further subagents.
- The agent-harness Cursor agents use `model: inherit` (the session's model);
  pick the session model accordingly. A `generalPurpose` subagent on the
  parent's model is blocked by the subagent guard.
- Each fix round gets a fresh subagent with a short brief.
- Parallel subagents cost tokens roughly in proportion to their number; start
  with two or three focused ones.
- Say exactly when to call a tool or agent; a tool definition alone does not
  make the model use it (Cursor on Codex models).
```

Parallel isolation: Claude Code agents accept `isolation: worktree`; on Codex
(`codex exec --worktree` for headless runs) and Cursor, create worktrees with
`git worktree add` and give each agent its own path.

## Cross-agent review

The commands for running a reviewer on another harness, and when a
same-harness reviewer on a different model is acceptable, live in the shared
review loop: `execute-task/references/review-loop.md`. Name that file in the
prompt rather than pasting its commands, so there is one copy to keep
current.

## Gotchas found while testing

- **Codex matchers are full-match.** `spawn_agent` does not match the tool,
  which 0.164.0 names `collaborationspawn_agent`; use
  `collaborationspawn_agent|spawn_agent`.
- **Codex ignores a deny that exits 2.** A JSON deny with exit 2 is logged as
  `PreToolUse Failed` and the command runs anyway. Exit 0 for JSON decisions.
- **Untrusted Codex projects load nothing from `.codex/`.** No custom agents,
  no hooks, no error. `--ignore-user-config` drops trust; in scripts pass
  `-c 'projects={"<dir>"={trust_level="trusted"}}'`.
  Use the inline-table form: the dotted-key form `projects."<dir>".trust_level`
  splits paths at periods and silently leaves them untrusted.
- **Claude `plan` mode and Codex agent `sandbox_mode` do not stop Bash from
  writing.** A read-only role with Bash is read-only by instruction only.

- **Codex `--ephemeral` breaks subagents.** With `codex exec --ephemeral`
  (0.164.0), spawning fails with `collab spawn failed ... no rollout found for
  thread id`, and the parent quietly does the work itself. Do not use it for
  delegation tests or unattended runs that delegate.
- **Codex `--json` does not emit the spawn call.** Only `collab_tool_call`
  `wait` items appear. The child is visible as a rollout under
  `~/.codex/sessions/` whose `session_meta` has `parent_thread_id` and
  `agent_path` (for example `/root/implementer`).
- **`codex exec` waits on stdin** when it is not a TTY ("Reading additional
  input from stdin..."). Redirect `</dev/null` in scripts.
- **Headless `claude -p` still loads `~/.claude/CLAUDE.md`** even with
  `--setting-sources project`. Tests measure the developer's real environment
  unless run with `--bare` (which needs an API key and skips CLAUDE.md).

## Sources

- Claude Code: [sub-agents](https://code.claude.com/docs/en/sub-agents),
  [hooks](https://code.claude.com/docs/en/hooks),
  [memory](https://code.claude.com/docs/en/memory),
  [headless](https://code.claude.com/docs/en/headless)
- Codex: [subagents](https://learn.chatgpt.com/docs/agent-configuration/subagents),
  [AGENTS.md](https://learn.chatgpt.com/docs/agent-configuration/agents-md),
  [hooks](https://learn.chatgpt.com/docs/hooks),
  [skills](https://learn.chatgpt.com/docs/build-skills),
  [prompting guide](https://developers.openai.com/cookbook/examples/gpt-5/codex_prompting_guide),
  [latest model](https://developers.openai.com/api/docs/guides/latest-model)
- Cursor: [subagents](https://cursor.com/docs/context/subagents),
  [rules](https://cursor.com/docs/context/rules),
  [hooks](https://cursor.com/docs/hooks),
  [headless CLI](https://cursor.com/docs/cli/headless),
  [Codex model harness](https://cursor.com/blog/codex-model-harness)
