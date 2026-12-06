---
name: patch-fork
description: >
  Land a change on our patched fork so it stays replayable onto upstream — the
  "patches" branch model. Use when the user says to patch the fork, land it on
  our fork, commit it for the rebase, or rebase our patches onto main, and
  before committing anything that must survive the next upstream rebase.
  Triggers: "patch our fork", "patch the fork", "land it on our fork",
  "rebase my patches onto main", rebase conflicts, maintaining a fork.
---

# Patching a fork

The branch is the *delta* against upstream, not a product. Its health is how mechanically it
replays. **Upstream is never merged in** — a merge makes every later rebase replay a merge.

## The loop

1. Change the branch directly.
2. Verify (typecheck + the feature's test), then commit one behaviour.
3. Replay onto upstream.
4. Verify the replay.
5. Install and restart as one action.
6. Push with a lease.

## Commits decide the rebase

- **One behaviour per commit.** Five commits on one file conflict five times.
- **Commit before you stop.** Uncommitted work cannot be rebased; it gets resolved twice.
- **Prefer new files to edits.** Every edit to an upstream file is a standing conflict.
- **Regenerate generated output** (lockfiles, catalogs, budgets, icons) instead of hand-editing it.
- **Renames stay separate from behaviour**, or the merge picks one by accident.

## Read the repo before replaying

Every run; a stored ledger rots.

- Verify command: what CI runs on a PR.
- Hot files: `git log origin/main..HEAD --name-only | sort | uniq -c | sort -rn | head -20` — that is
  where conflicts land.
- Numbered sequences upstream also advances (migrations, enums, ordered lists): the data hazard.
- Generated artifacts in the delta, and the install path with any DB-copy check it performs.

## The rebase

```sh
git status --short                                    # empty: commit or stash first
git rev-parse HEAD                                    # old tip: rollback is reset --hard
git fetch origin --prune
GIT_EDITOR=true GIT_SEQUENCE_EDITOR=true git rebase origin/main
```

`GIT_EDITOR=true` is not decoration: `--continue` can amend with `commit -e`, and an editor on a
TTY-less stdin waits forever. Per stop, read the commit before resolving it:

```sh
git show "$(cat "$(git rev-parse --git-path rebase-merge)/stopped-sha")"   # what it is for
git add -A && GIT_EDITOR=true git rebase --continue
```

`git rebase --abort` returns to the old tip. Never leave a half-resolved rebase behind.

## Resolving

**Upstream's structure, our intent.**

- Keep upstream's branches and flow, insert ours into them. Never "keep ours" wholesale: that is how
  a feature vanishes behind a green build.
- Keep upstream's tests; apply the rename to them instead of deleting them.
- `--ours` mid-rebase is *upstream*; `--theirs` is the replay. Prefer `git checkout origin/main -- <file>`.
- **Numbered ids**: when the project skips ids at or below the highest recorded one, a downstream id
  at upstream's head makes the live database skip upstream's schema. Move ours above it, wire the
  manifest, use the project's reconcile hook, and prove it on a **copy** of the database.
- If upstream absorbed the patch, `git rebase --skip` it.

## Verify, install, push

1. Run a failing test on `git checkout --detach origin/main`: if it fails there too, it is not yours.
2. Install if the lockfile moved.
3. Install through the project's own path **as one action**: stage, check it opens a copy of the
   database, quit, swap, relaunch, roll back on failure. Do not kill the app first — that forfeits
   the rollback. From inside the app, run it detached with its delay flag.
4. If it fails, fix and squash: `--amend` at the tip, else `--fixup=<sha>` + `rebase -i --autosquash`.
5. `git push --force-with-lease <remote> <branch>`: a replay rewrites history, the lease is the guard.

## Symptom → move

| Symptom | Move |
| --- | --- |
| Rebase hangs, no output | an editor on a TTY-less stdin: `GIT_EDITOR=true` |
| Live database misses upstream's tables | a downstream id at/below upstream's head: move it up, reconcile, verify on a copy |
| Typecheck cannot resolve modules | install, then rerun |
| A UI shows thousands of changed files | its diff base predates the rewrite; `git status` is clean |
