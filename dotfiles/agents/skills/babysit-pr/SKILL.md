---
name: babysit-pr
description: Monitor a pull request through review and CI. Use when the user asks to monitor, watch, or babysit a PR.
---

# Babysit PR

> **Scope.** Do only what this skill's task asks. No drive-by refactors,
> renames, reformatting or extra features. Note anything else in your report
> or in an issue instead of fixing it. Ask the owner before widening the
> change. Reread your diff before handing back and drop every hunk the task
> doesn't need. See "Scope" in `AGENTS.md`.
> When reviewing, report only defects in the change and regressions it
> causes. Anything else is a follow-up.

Many repos have AI review bots. They're helpful, even if they are not always
right.

## Waiting

Never write your own watcher, polling loop, or `sleep` loop. Use one
`watch_pull_request` per PR. Every watcher on a GitHub account shares one rate
limit.

Handle the existing checks and comments first. Then call
`watch_pull_request` and end your turn. T3 Code wakes you with a message when
a check fails, the required checks pass, someone comments or reviews, or the
branch conflicts.

- **Only the thread that owns the PR watches it.** If you are a delegated
  child task (a reviewer, a council member, any `delegate_task` child), never call
  `watch_pull_request`. The parent owns the PR. Do not watch PRs you are not
  working on.
- **A wake is news, not a merge decision.** Check readiness yourself.
- **Unwatch when you hand off.** A watched thread stays in Working and out of
  the user's inbox. When you stop (ready, blocked, or asking the user a question),
  call `unwatch_pull_request` first. A merge or close ends the watch on its
  own.
- **"Stopped watching, could not read it"** usually means GitHub's rate limit
  is used up. Run `gh api rate_limit --jq .resources.graphql` before you
  watch again. If `remaining` is near 0, wait for `reset` with one background
  command, then watch again. Never watch again in a tight loop.

When an event needs no action, end your turn without a message. Never post or
say "still waiting".

## GitHub rate limits

`gh pr create`, `gh pr view`, and `gh pr checks` use GraphQL. When GraphQL is
used up, the REST limit is separate and usually still has room. Use
`gh api repos/<owner>/<repo>/pulls/<n>` to read a PR, and
`gh api repos/<owner>/<repo>/commits/<sha>/check-runs` for checks.

## Reviews

Only act on checks and comments newer than the latest push. Verify every bot
finding against the source before changing code. Fix real findings and CI
failures, distinguish repository failures from infrastructure flakes, and reply
with a written reason when dismissing false positives.

A push, a description edit or marking a draft ready can start a new run that
cancels the one before it. The cancelled run's jobs show as cancelled, and a
summary job that needs them can report a failure. That isn't a real failure:
read the checks of the newest run on the head commit.

If the repo has `.macroscope/check-run-agents/*.md`, read those rules before you
reply to a Macroscope finding. Its findings cite them.

CodeRabbit is advisory. Treat its findings like any other finding, but never
wait for it and never hold a merge for it.

If a review bot leaves feedback you believe is not worth addressing, reply with
a written reason and resolve the comment. Use the `leaving-pr-comments` skill
for every comment posted on the user's behalf.

Screenshots and videos help as well, when you have a way to upload them.

Keep the PR at the size the user's goal needs. Review loops tend to grow a
PR one cheap-looking fix at a time. Fix real bugs in the intended case.
Prove each fix before pushing, and commit a new test only if it clears the
repo's testing bar. Decline the rest with a written reason (citing that bar
when declining test asks), and list them as follow-ups:
unneeded tests, guards for edge cases that do not matter, extra integration
or compatibility, and small performance costs. Prefer the fix that deletes or
narrows code. If review fixes materially expand the PR, unwatch and use
the harness's question tool to ask for approval before continuing.

## Base branch and merging

Before declaring readiness and again immediately before merging, fetch the
PR's actual base branch with `git fetch <remote> <base>` and recheck the live
PR. The watcher reports conflicts only. If the branch is BEHIND or DIRTY,
or new base commits since the last green run touch this PR's files, rebase,
push, and wait for green again.

If an overlapping PR makes this one obsolete, stop monitoring, report it to the
user, and ask before closing the PR unless closure was explicitly authorized.

If nothing has changed, stay quiet rather than posting filler comments. The PR
is ready when, on the latest head, required checks are green, the review bots
the repo uses finished, no review thread is unresolved, and the branch is
neither BEHIND nor DIRTY. Only wait for bots (Greptile, Macroscope) that
actually review this repo: look for their checks or comments on recent PRs.
Stop there. Merge only when the user explicitly requested it; otherwise report
that the PR is ready.
