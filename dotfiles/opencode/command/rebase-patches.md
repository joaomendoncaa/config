---
description: Run the weekly jm/patches rebase automation now
---

Run the scheduled task titled "Weekly jm/patches rebase" now with `run_scheduled_task_now`; find its id with `list_scheduled_tasks`. The task starts a fresh thread and owns the pipeline (fetch, rebase, resolve, verify, build, deferred relaunch if the app is open, force-push).

If the scheduled task cannot be started, do the same pipeline directly in this thread: work on `/home/joao/lab/clankers`, branch `jm/patches`; fetch `origin` and `fork`; fast-forward `main`; record the old head with `git rev-parse --short jm/patches`; rebase onto `main`; resolve conflicts keeping the fork's intent; run `vp i`, `vp run check:changed`, `vp run build`; if the app is running run `clankers-rebuild --delay 600` and wait only for "rebuild: staged; restarting in"; then `git push --force-with-lease fork jm/patches`. Begin the final report with a "What's new upstream" briefing: bullets grouped by area (web, mobile, desktop, providers, server/CLI) covering what the rebase pulled in, built from `git log --no-merges --format='%s' $(git merge-base <old head> main)..main` — commit count, feat/perf headlines, user-visible fixes, no hashes. Do not push unless everything is green. Do not create backup branches; `ORIG_HEAD` and `git reflog show jm/patches` cover recovery, and only `main` and `jm/patches` should remain.

Never wait for `clankers-rebuild` to relaunch from inside the app: the restart kills the session running it. Use `--delay`, push and report, then end the turn; the detached rebuild reopens the app after the delay.
