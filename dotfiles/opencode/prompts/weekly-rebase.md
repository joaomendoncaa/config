Weekly rebase of the Clankers fork onto upstream main. Work in
`/home/joao/lab/clankers` on branch `jm/patches`. Run the whole pipeline; do
not stop after the rebase.

1. State: confirm `git status --porcelain` is empty on `jm/patches`. If dirty,
   stop and report what is dirty; do not stash or discard user work.
2. Fetch: `git fetch origin main && git fetch fork`. Fast-forward local `main`
   (`git checkout main && git merge --ff-only origin/main`), then return to
   `jm/patches`. If the fast-forward fails, stop and report.
3. Record the old head: `OLD=$(git rev-parse --short jm/patches)`. Do not create
   backup branches; `ORIG_HEAD` and `git reflog show jm/patches` cover recovery.
4. Rebase: `git rebase main`. Resolve conflicts with the fork's intent (Clankers
   rebrand, differ canvas/tree, pin project, HTML render, node-pty pin) while
   keeping upstream behavior changes. Read both sides, update tests and
   migrations, `git add`, `git rebase --continue`; repeat. Fold fallout repairs
   into the final "fix: repair rebase fallout" commit (amend it) when it exists,
   otherwise add one.
5. Verify: `PATH="$PWD/node_modules/.bin:$PATH" vp i`, then
   `vp run check:changed` and `vp run build`. Fix every failure until all are
   green. Watch for upstream changes that reintroduce the t3 binary or product
   name into surfaces the rebrand owns, and re-measure
   `apps/server/src/provider/agentContextBudget.json` if its test drifts.
6. Relaunch only when the app is running (`pgrep -f 'clankers[.]app/t3code'`).
   This run may be hosted inside that app, so a restart kills the turn: never
   run `clankers-rebuild` and wait for the relaunch. Run
   `clankers-rebuild --delay 600`, wait only for "rebuild: staged; restarting
   in" or a failure in `~/.local/share/opencode/shell/clankers.log`, then push
   and report. The detached rebuild swaps and reopens the app after this turn.
   Never kill app processes yourself and never launch the app when it was not
   running.
7. Push only when checks, build, and (if it was running) the staged rebuild are
   green: `git push --force-with-lease fork jm/patches`. If the lease fails,
   fetch and report instead of forcing.
8. Report in the session: old head -> new head, commits rebased, conflicts
   resolved, checks/build results, the staged or skipped rebuild, and push
   result. Start with a "What's new upstream" briefing grouped by area (web,
   mobile, desktop, providers, server/CLI), derived from
   `git log --no-merges --format='%s' $(git merge-base <OLD> main)..main`:
   commit count, then feat and perf headlines plus the user-visible fixes in
   plain language, without commit hashes; say when an area is quiet. Do not
   open a PR.
9. Notify: finish with

   ```bash
   /home/joao/.config.jmmm.sh/bin/fyi "Clankers rebase: <OLD> -> <NEW>" "<pushed | failed at step N: reason>" normal 30
   ```

   Keep the body on one line. A failed run must notify with the failing step.
10. Leave only `main` and `jm/patches` as local branches and no extra
    worktrees. Never create branches or worktrees of your own.

Do not push unless everything is green.
