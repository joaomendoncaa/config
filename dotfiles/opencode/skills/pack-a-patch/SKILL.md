---
name: pack-a-patch
description: "Land code changes on our fork's `patches` branch so each commit stays replayable onto upstream. Use when asked to patch or rebase our fork, land a change on it, or commit anything that must survive the next upstream rebase (`patch our fork`, `rebase my patches onto main`, rebase conflicts, maintaining a fork`)."
---

# Pack-a-patch

Our changes are code commits on a `patches` branch of our fork. Said commits are always rebased onto upstream, never merged. Where applicable, parallelize non-conflicting work, and at the end write a brief of the changes pulled from upstream.

### Commits

- One behaviour per commit, verified by the project's checks (tests, lint, typecheck); keep renames separate.
- Prefer new files over edits to upstream files.
- Regenerate generated files; never hand-resolve them.
- Commit before stopping.
- Before replaying, note the files most of our commits touch, numbered sequences that upstream also advances (migrations, enums, ordered lists), and generated artifacts or data-copy steps in the install/deploy path.

### Rebase

Fetch upstream's default branch and rebase `patches` onto it. Replay each commit onto the new code, preserving its intent rather than its text; drop a commit if upstream already carries that intent. Resolve conflicts commit by commit; finish or abort, never leave it half-done.

- Keep upstream's structure and flow and fit our intent into it. Never take our side wholesale.
- Mid-rebase, `--ours` is upstream and `--theirs` is ours.
- **Migrations, enums, ordered lists:** if upstream added items too, number ours above upstream's highest. A system that has applied a higher number will otherwise skip ours as already applied. Update the record of applied items, apply our change to live data that missed it, and test on a copy.
- Run non-interactively; an editor can hang waiting for input.

### Parallelize

- Fan out read-only scouting with subagents (e.g: upstream changes by area, each commit's intent, conflict hotspots and hazards).
- After the replay, fan out checks and reviews by area; keep concurrent runs from sharing caches, ports, or data.
- Keep one writer for the rebase, conflict resolution, install, and push, in the current checkout. Parallel agents report findings, or give support for well scoped non-conflicting work; they do not write.

### Verify and ship

- Re-run the project's checks. A failure that also reproduces on upstream alone is not ours.
- If dependencies changed, install them. For an install or deploy that replaces a running service, use the project's own path as one action with rollback: verify it against a copy of the data, and never stop the running service first.
- Squash fixes into the commit they belong to, then force-push with `--force-with-lease`.
- Your work is never finished if the project doesn't build successfully after a rebase.

### Upstream brief

Save the merge-base with upstream before fetching. After shipping, report the old base..new upstream range in 3–5 plain-English theme bullets derived from `git log` and `git diff --stat`: what changed and what it means for our patches. Say which of ours upstream absorbed; skip the commit list.
