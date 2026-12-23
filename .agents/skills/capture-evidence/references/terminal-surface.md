# Terminal as the second surface

When a scenario's trigger has no UI yet (an API call, a runner script), record a real terminal window
that narrates the call and streams the worker log, so the viewer sees cause and effect in one frame.
This is a desktop (macOS) technique: record the terminal with `evidence.sh rec <name>-b --driver desktop
--window <terminal app> --title EVIDENCE` alongside the device recording `<name>-a`, then
`stitch <name>`.

## Making the window findable

`--window`/`--title` match the window by owner app and title. Terminal apps title the window after
the **foreground job**, so:

1. Symlink the shell under a distinctive name:
   `mkdir -p "${TMPDIR:-/tmp}/agent-harness-evidence-bin" && ln -sf /bin/sh "${TMPDIR:-/tmp}/agent-harness-evidence-bin/EVIDENCE"`.
2. Open the window running `EVIDENCE -c 'read go < "$FIFO"; sh scenario.sh; read end < "$FIFO"'`.
   While blocked on a shell builtin, the title reads `EVIDENCE`.
3. Start the recordings, then `echo go > "$FIFO"` to release it; `echo end > "$FIFO"` closes it.

Size the terminal large enough to read next to a phone-shaped clip. <!-- CUSTOMIZE: terminal app -->

## Inside the scenario script

- A fresh terminal may not load your language version manager. Export its shims first (rbenv, nvm,
  pyenv, asdf, mise). <!-- CUSTOMIZE -->
- Print each step with a UTC timestamp, run it, and `tail -n0 -F` the worker log in the background,
  filtered to the lines that matter (`started`, `waiting`, `published`, `failed`) and prefixed
  `[worker]`.
- Never print secrets: read tokens from the environment, and redact them from echoed commands.
- End by waiting a few seconds for the device, then touch a done marker the driver polls.

## Driver loop

`init` → open the window → `rec <name>-a` (device) and `rec <name>-b --driver desktop --window ...` (terminal) →
release the FIFO → poll the worker log for the proof line → `shot` → poll the done marker → `stop`
→ close the window → `stitch <name>`.

Keep your scenario runner and driver scripts next to the repo's other QA tools (for example
`.qa/tools/`), and copy this pattern rather than importing it.
