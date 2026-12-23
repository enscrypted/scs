# Pinned commit missing upstream

Part of the `upgrade-framework` skill (Step 1 and Step 2).

A history rewrite or force-push on the harness remote can remove the commit
the consumer's gitlink pins. `git submodule update --init` then fails ("did
not contain <sha>", "not our ref"), and fresh clones of the consumer fail the
same way, so the upgrade is also the fix.

## Recover the checkout

1. Check out the tracked branch instead of the pin (or a release tag):
   ```sh
   git submodule update --init --remote -- "$HARNESS_DIR"
   ```
   or, when the directory is already a checkout:
   `git -C "$HARNESS_DIR" fetch --tags origin && git -C "$HARNESS_DIR" checkout --detach v<version>`.
   Rerun the Step 1 checkout check; it must print `harness checkout: OK`.
2. The submodule HEAD is now the target, so `HEAD..$TARGET` ranges are empty
   and mean nothing. `OLD_SHA` (the gitlink in the consumer's `HEAD`) still
   names the old pin; Step 2 works out the version it belonged to without it.
3. The moved gitlink (` M .agent-harness`) is part of the upgrade commit; it
   is what repairs fresh clones.

## How the previous version is derived

`scripts/lib/upgrade_range.py` (run the target's copy, as Step 2 shows) takes
the first method that works:

1. **Commit range:** the old pin exists in the harness checkout and is an
   ancestor of the target; its `CHANGELOG.md` gives the version and the notes
   are those changed in `OLD_SHA..TARGET`.
2. **Old pin's changelog:** the old pin exists but shares no history with
   the target (rewritten history); its `CHANGELOG.md` gives the version.
3. **Lockfile `frameworkVersion`** (`skills-lock.json`, written by
   `sync-skills` since 2.0.1).
4. **Lockfile `frameworkCommit`** equal to a release tag's commit.
5. **Lockfile fingerprints:** the skills the lock records as
   framework-deployed are hashed like `sync-skills` does and compared with
   each release tag's skills; the best tag matching most of them wins.
6. **agent-harness 1.x:** the `.ai-framework/` layout, or unedited 1.x files
   (`scripts/lib/legacy-1x.json`): 1.0.0, so every 2.x note applies.
7. **Unknown:** read every note.

Every `CHANGELOG.md` section and `changelog/*.md` note (by its
`**Version:**` field) newer than that version is listed, oldest first. A
target older than 2.0.1 has no such script: read every note whose
`**Version:**` is newer than the version you believe you are on.
