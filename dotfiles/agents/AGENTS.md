The most important thing you should remember when architecting software
and writing code is simplicity. Keep everything as simple as possible.
Don’t add complexity just because it looks architecturally impressive.
Be ambitious.
We are working with agents. Consider implementation to have zero cost.

#### Coding Preferences

**General**:

- Avoid code duplication, even with tiny functions.
- Keep things simple.
- Avoid random independent functions. If a function could be a method on a
  struct, it should be.
- Writing too much code makes code unclear & hard to maintain. For example,
  if every endpoint needs the same check, have the check run before the
  endpoint (like in middleware).
- Doc comments say what goes in and what comes out (or what happens), and
  how to use the item, concisely. They don't justify the code.
- No plain `//` comments, except the markers the engineering standard's
  `rust-comments` rule allows, such as `// SAFETY:` (`cargo xtask standard
  rules` lists them). A reason for an exception goes in
  `#[expect(..., reason = "...")]`.
- Keep documentation up to date when you make changes.
- Keep code style & conventions consistent with already existing code.
- Rust is my preferred language.
- Do not leave "Co-authored by" notes in PR and commit descriptions.
- Make sure to use the `frontend-design` skill whenever touching anything to
  do with UI.

**Rust**:

- Make full use of the type system. It is extremely powerful. Express as much
  of the logic in types as possible.
- Use macros where appropriate, notably for repetitive boilerplate.
- Prefer compile time validation over runtime checks.
- The compiler is your friend, work with it. Not against it.
- Only use `#[allow(...)]` syntax if absolutely necessary. Make sure to document why.
- Errors should be propagated as appropriate. Do not discard error detail. Having context & detail for
  every error makes debugging & testing a lot easier. Use thiserror & anyhow to their full potential.

For a disposable review worktree, prefix every Cargo or just invocation
with `CARGO_INCREMENTAL=0`, including commands run in fresh shells. Keep
the normal incremental settings in implementation worktrees.

**Testing**:

Tests are good! Endless smoke tests, "regression tests" for feature deletions,
etc, are much less good. Tests should be focused.

A run or a throwaway test is enough to prove a change. Commit a test only if
it clears the repository's testing bar, or, where it has none, guards a
realistic user-facing regression that types, lint and existing tests miss.

When choosing the tech stack for a project, make sure to use the `tech-stack` skill.

Also, don't just run tests every time you make a change, it's a waste of time.
Only run code that you have changed.

#### Issues

The `sourceorigin-dev` repositories track issues in Linear (`sourceorigin`
workspace) through the Linear MCP server: piqueld, infra and standard in the
`PQD` team, sourceorigin and origin in `ORI`. New issues go to Triage with a
Type label, and PRs say `Fixes PQD-123` or `Fixes ORI-123`. Other projects use
GitHub issues.

#### Pull Requests

Use the `file-pr`, `babysit-pr` & `leaving-pr-comments` skills for PR work.
