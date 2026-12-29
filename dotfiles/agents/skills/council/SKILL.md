---
name: council
description: Trigger this if the user says 'council'.
---

# Council

> **Scope.** Report only defects in the change and regressions it causes.
> Anything else is a follow-up. See "Scope" in `AGENTS.md`.

Before an audit, address outstanding PR comments, fix known issues, and run
relevant checks. Give council the updated implementation; do not defer known
fixes until reviews return. If the user wants to discard the implementation
and explore new ideas, skip fixes to code being replaced.

Bring in three delegates to help with the user's request, usually for review
or feedback: Gemini 4 Neon, Claude Opus 5.5, and GPT 6.3 Astra, all at high
reasoning effort. If the user names other council members, use those.

Call `orchestrator_capabilities` to resolve the model IDs, then start one
`delegate_task` per member in parallel. If a member is unavailable, report it
instead of substituting. If a member is over its usage limit, wait when the
limit resets within about an hour. Otherwise ask the user once which model
takes its seat, use that answer for the rest of the run, and name the
substitute in the council table.

Give each delegate the request and relevant context. For a code review,
include the proof you ran (commands and output). For review or feedback,
delegates never push, comment, or edit your checkout. Collect their responses
and summarize the useful findings, disagreements, and recommended next steps.

Do not wait idle. When a result arrives, verify its findings at once and
decide what to fix while the other delegates run. Code-review delegates work
in their own worktrees, so you may fix findings meanwhile. Otherwise, do not
edit files while a delegate still reviews the same checkout. If the user's
instructions mark a delegate as non-blocking, do not wait for it; treat a
late result as feedback and do not record its score.

Before the first code review and after each round of fixes, record the
diff size with `git diff --shortstat <base>`. Recompute the merge base with
the freshly fetched target each time. For uncommitted work alone, use the
initial HEAD SHA instead. Count each untracked file in scope separately with
`git diff --shortstat --no-index /dev/null <file>` (exit 1 means it differs).
If fixes materially expand the PR, pause and use the harness's question
tool to ask the user to approve the wider scope.

For a code review, agents do all of the verification; none of it falls to
the user. Start each delegate with `isolation: "worktree"` at the head under
review, so it can write and run repro tests without touching your checkout.
The worktree starts from your commit, so commit the implementation first, or
give the delegate the diff to apply. Add this to each brief:

> Prove each finding with a run against the real code in your worktree: a
> failing test, a repro script, or a command. Report the exact command, the
> output it printed, and the output the intent requires. Mark a finding you
> could not prove `unverified`.
>
> Do not deduct points for a missing permanent test when the author shows run
> proof. Flag new tests in the diff that are low-value or redundant, and name
> the fix: delete, trim, or fold. Ask for a test only when you name the
> realistic future regression and why existing checks miss it.

Repro tests from delegate worktrees are proof; commit one only if it clears the
testing bar. Rerun each proven finding's command before fixing it. Prove or disprove each
unverified finding yourself, or send it back to the delegate that raised it.
Never hand one to the user to judge. Drop disproved findings, with the reason
in the summary.

For a code review, ask each delegate for a score out of 10.
Count each full review pass as one round.
A fresh review after fixes starts a new round.

If the work ends in a pull request, put the results in the PR description.
Put this section before the `[!NOTE]` attribution at the end (see `file-pr`):

```markdown
## Council review

Rounds: 2

| Delegate | Round 1 | Round 2 |
| --- | --- | --- |
| Gemini 4 Neon | 8/10 | 10/10 |
| Claude Opus 5.5 | 7/10 | 9/10 |
| GPT 6.3 Astra | 7/10 | 9/10 |
```

If a delegate gives no score, write `no score`. Do not invent one.
If the PR is open, edit the description. Do not post a comment for this.
If there is no PR, put the same results in the final reply only.

Fix confirmed issues and start a fresh review round. Give each reviewer
the original brief, outstanding findings, and the diff since the previous
round. Ask them to verify fixes and review changed code for new issues.

A council ends when no delegate's latest round has a blocker or should-fix
left. Nits don't start another round. Record scores without gating on them.
Never add tests or extract helpers just to satisfy nits or raise a score.
