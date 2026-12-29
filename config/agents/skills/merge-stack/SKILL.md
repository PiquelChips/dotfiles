---
name: merge-stack
description: >-
  Use when the user asks you to merge a stack of PRs. Can be used alongside
  `full-send` when dealing with a stack.
---

# Merge Stack

When a repository has a merge queue, merging RPs one by one from a stack is
obnoxious and an enormous waste of time.

What is important is that the code on main is correct.
Thus, all you have to do is make sure the CI on the tip of the stack is correct.
You can then disable the merge queue (if there is any) and just merge the entire
stack in one go. Use the same tools as you would when managing any other PRs,
except here its a stack.
To make your life easier (and let you merge the whole stack atomically), use
the native Github stack commands. If you have no tools available for it, use
the `gh stack` command.
