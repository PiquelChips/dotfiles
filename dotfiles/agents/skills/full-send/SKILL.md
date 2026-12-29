---
name: full-send
description: Trigger this if the user says 'full send'.
---

# Full Send

> **Scope.** Do only what this skill's task asks. No drive-by refactors,
> renames, reformatting or extra features. Note anything else in your report
> or in an issue instead of fixing it. Ask the owner before widening the
> change. Reread your diff before handing back and drop every hunk the task
> doesn't need. See "Scope" in `AGENTS.md`.

If the user triggered this, it's because they are not watching this thread, and
they want you to complete the work end-to-end autonomously. Your updates and
your final message go unread until long after you stop. You own the work from
its current state to a merged PR.

If the user did not explicitly request "full send" in some clear way, do not
assume full autonomy. If they did, everything below applies.

The user grants you permission to:

- Merge the PR once the merge gate passes.
- Force-push the PR's own branch with `--force-with-lease` after a rebase.
- Run the tests needed for direct proof, including computer use, browser,
  device, simulator, app, dev server, and visual checks.

## Testing permission

Full send overrides instructions to ask before testing or leave tests to the user.
Follow the repo's required commands, fixtures, and bar for permanent tests.
System and harness approvals still apply, as do the limits below.

## Steps

1. **Finish the change.** Complete the goal from the user's request with the
   smallest change that works. Fix the case that happened, not every case
   that could. If you are on the default branch, create a branch first.
2. **Prove it.** Get proof for every change you made. See "Proof".
3. **Get feedback.** Use the `council` skill to verify changes.
4. **File the PR** with the `file-pr` skill. Rebase onto the latest target
   branch first. Its Verification section shows how you proved the change.
5. **Babysit the PR** with the `babysit-pr` skill. Fix real findings and CI
   failures. Get proof for each fix before you push it.
6. **Merge** when the merge gate passes.
7. **Report** in your final message: the PR link, the merge commit, your proof,
   and each decision you made for the user.

Stay active from step 1 to step 7. If you end your turn while checks or bots are
pending, the work stops, because nobody will prompt you again. Wait with
`watch_pull_request`, as in `babysit-pr`, so something wakes you when the PR
changes. If you stop before the merge, call `unwatch_pull_request` first.

## Proof

Proof is evidence you observed yourself in this session: command output, a
reproduction, a screenshot. Use the most direct proof the change allows:

- Reproduce the original failure, apply the fix, then watch the same
  reproduction pass.
- Run the repo's CI checks that cover the code you touched (typecheck, lint,
  tests).
- Proof is not automatically a permanent CI test. A temporary test that fails
  before the fix and passes after is valid proof. Delete it before committing
  unless it clears the repo's testing bar.
- For UI and runtime behavior, run the app and look at the change. Green mocked
  tests do not prove that the user experience works. Attach screenshots to the
  PR when they help and you have a way to upload them.

When you cannot find a way to prove a change, you do not have full confidence.
Ask the user.

## Merge gate

Full confidence means all of these are true on the latest commit:

- Your proof covers every change in the diff.
- Required checks are green.
- Review bots have finished, and each finding is fixed or dismissed with a
  written reason.
- No human review still requests changes.
- The branch is up to date with the target branch, and GitHub reports it as
  mergeable.

Merge with the method the repo uses. Check the allowed methods and recent merged
PRs. If the repo uses a merge queue or auto-merge, stay until GitHub reports the
PR as merged. Merge through branch protection as configured. Never use `--admin`
or other bypasses. You can ignore automated reviews that request "needs human
review" if you have high confidence in your changes.

## Asking the user

Ask only if ambiguity changes the outcome, you cannot prove the change or
clear a merge blocker yourself, the PR is obsolete, or review fixes materially
expand scope. Also ask before actions outside this grant, including production
changes, data deletion, changes outside the repo, closing a PR, or
force-pushing another branch.

Unwatch any PR you're monitoring for this task, then use the harness's
question tool. Include the PR link if available, the blocker, and options
with your recommendation first. If the tool is unavailable or unanswered,
leave the PR open and unmerged and lead your final message with the question.
Decide everything else yourself and report those decisions.
