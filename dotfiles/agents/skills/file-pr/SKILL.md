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
`fix(web): new threads no longer spike CPU`. If the repository has a
`standard.toml`, take the scope from its `scopes` under `[pr-checks]`, or
leave it out when that lists none: its `pr-title` check rejects any other. Prefer a concise, human-readable title that explains why the change matters:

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

Add a brief `## Verification` section that shows how you proved the change:
repro command output, a temporary test run before cleanup, a scenario run, or
before/after captures. When no permanent test cleared the repo's testing bar,
write `Tests kept: none` and show the proof instead. Put it before
`## Council review`, if there is one.

Show UI changes with screenshots or recordings. T3's PR tools can't upload
files, so add them with `gh` once the PR exists. Save each capture next to a
body file that references it by relative path, then upload them together:

```sh
# body.md contains ![Login page after the fix](./after.png)
gh pr edit <number> --body-file body.md --attach ./after.png
```

`gh` swaps each local path for the uploaded URL, which renders even in private
repos, and appends attached files the body doesn't reference. It takes png,
jpg, gif, webp, svg, mp4 and mov, needs write access, and can't undo an upload.

End the description with a note naming the public model and harness that made
the changes:

```md
> [!NOTE]
> <action> by <model> in <harness> (via T3 Code)
```

For example: `written by Claude Opus 5.5 in Claude Code and reviewed by Gemini 4
Neon and GPT 6.3 Astra (via T3 Code)`. Include subagent models that wrote or
reviewed part of the change. Use the human-readable model name reported by the
harness, runtime info, or model catalog rather than a raw slug. Treat models
reported by the harness as public; do not omit or replace a known model name
because it is newer than your training cutoff or unfamiliar. Name the harness
alone only when it does not expose a model identity, and never substitute
another model's name.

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
