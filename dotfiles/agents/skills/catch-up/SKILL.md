---
name: catch-up
description: Trigger this if the user says 'catch up' or 'catch me up'.
---

# Catch Up

Get the user back into flow on an old thread with minimal cognitive load, or
clear it out if the work is no longer needed.

A "catch up" request authorizes rebasing with `--force-with-lease`, and on
Drop: closing this thread's own PRs and issues, posting the teammate handoff
comment, cleaning up task-started resources, and settling. Never merge or close
a teammate's PR. Use `leaving-pr-comments` for every GitHub comment.

## 1. Check if the work is still needed

Read this thread with `t3_thread_read` (`threadId` is `$T3CODE_THREAD_ID`),
including the user's later corrections.
Fetch the latest `origin` and verify against live GitHub and the current
default branch:

- Was our PR already merged or closed?
- Does the problem still exist on the default branch (not fixed, removed, or
  obsoleted by newer architecture)?
- Is a core teammate already further along (merged fix or further-along open
  PR)?
- Is it still significant enough to deserve the user's attention?

Choose **DROP** only when the evidence is clear. Choose **CONTINUE** when the
work is still needed or when dropping is a borderline call.

## 2A. DROP: close, notify, clean up, settle

1. **Close:** Close this thread's open PRs and obsolete issues we opened, with
   a one-line reason. If closing in favor of a teammate's open PR, leave the
   shared issue open for their PR to close.
2. **Notify:** If closed in favor of a teammate's open PR, comment on their PR
   saying ours (link it) was closed in favor of theirs, and ask them to tell
   the user directly if theirs won't merge.
3. **Clean up:** Stop task-started processes and resources (dev servers,
   watchers, tunnels, temp databases or branches) strictly by recorded handle
   (task ID, PID after checking its command line, database or branch name),
   never by port, process name, or pattern. Leave shared data, unrecorded
   items, and user-owned dirty worktree files untouched, and note them. Call
   `unwatch_pull_request` if watching.
4. **Settle:** If every close and comment succeeded, call `t3_thread_organize`
   with `settle` as your last tool call, then post a brief receipt. On any
   failure, report the blocker and leave the thread unsettled.

## 2B. CONTINUE: modernize and ELI5

1. **Modernize** with the `modernize` skill. With no PR yet, rebase a clean
   local branch onto the latest base and leave dirty edits untouched. If
   `modernize` returns CLOSE and the evidence is clear, switch to 2A;
   otherwise make CLOSE the Next step. The ELI5 replaces `modernize`'s report.
2. **ELI5:** Leave the thread unsettled and summarize in plain English so the
   user can scan it in 15 seconds (no commit logs or diff play-by-play):
   - **What this is:** one sentence on the problem and why it still matters.
   - **Where it's at:** PR or issue link, what's built, the `modernize`
     disposition, and live CI and review state.
   - **What's left:** 1–3 bullets on actual blockers or remaining work.
   - **Next step:** one concrete action or single decision, recommendation
     first.
