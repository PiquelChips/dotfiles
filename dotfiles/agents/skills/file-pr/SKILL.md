---
name: file-pr
description: File a concise pull request. Use when the user asks to file, open, or create a PR.
---

# File PR

> **Scope.** Do only what this skill's task asks. No drive-by refactors,
> renames, reformatting or extra features. Note anything else in your report
> or in an issue instead of fixing it. Ask the owner before widening the
> change. Reread your diff before handing back and drop every hunk the task
> doesn't need. See "Scope" in `AGENTS.md`.

Before filing, check whether a PR for this branch already exists. Rebase onto
the latest base branch (usually `origin/main`): stale branches conflict and
waste a review round.

If the repository has `.agents/skills/docs/references/doc-comment-review.md`
and the diff adds or changes `///` or `//!` lines, give that brief to a fresh
subagent (a native subagent or `delegate_task`) and apply the findings you
accept.

Review the diff locally against the base branch to make sure its contents
match the goal.

PR titles usually become commit messages, so follow the repository's title
conventions. Look at recently merged PRs and Git history for examples. Use
conventional commit style in projects that use it, for example
`fix(web): new threads no longer spike CPU`. Prefer a concise, human-readable title that explains why the change matters:

BAD

> ❌ perf(server): negotiate permessage-deflate on the websocket

GOOD

> ✅ perf(server): cut websocket frame size by 70%+ with gzipping

Open the description with a simple explanation of the problem based on the
user's original prompt, then briefly explain the solution. Do not lead with an
implementation inventory:

BAD

> ❌ Removed implicit workspace carry-over from every "new thread" entry point (cmd+n / cmd+shift+o, sidebar v1/v2 buttons, command palette). New threads inherit only the project from context; branch, worktree, and env mode always come from the configured defaults. Deleted buildContextualThreadOptions, startNewThreadInProjectFromContext, and the v1 sidebar's seed-context machinery.

GOOD

> ✅ My "new worktree" default was ignored when starting new threads on existing worktrees. Super unintuitive. Now your preferences always apply.

End the description with a note naming the public model and harness that made
the changes:

```md
> [!NOTE]
> <action> by <model> in <harness> (via T3 Code)
```

For example: `written by Claude Opus 5.5 in Claude Code and reviewed by GPT 6.2
Sol and Claude Fable 5.2 (via T3 Code)`. Include subagent models that wrote or
reviewed part of the change. Use the model name the harness reports. If model
identity is unavailable, name the harness without guessing a model.

Before submission, check the title, description, quotes, and attachments for
secrets and private details.

Open a draft if the repository's instructions say to, and mark it ready when
they say. Otherwise open a real PR rather than a draft, so review bots run.
If `gh pr create` fails because the GraphQL rate limit is used up, open it
through REST with
`gh api repos/<owner>/<repo>/pulls -f title=... -f head=... -f base=... -F body=@<file>`,
adding `-F draft=true` for a draft. If the user also asked to babysit it,
continue with the `babysit-pr` skill.

Do not post a follow-up PR comment unless it serves the user's request. When a
comment is needed, use the `leaving-pr-comments` skill.
