---
name: Allow --no-verify for pushes
description: User approves using --no-verify when pushing to remote, due to pre-existing test failures in pre-push hook
type: feedback
---

User allows `git push --no-verify` when pushing branches to remote.

**Why:** The pre-push hook runs the full test suite, but there are pre-existing test failures (4 suites fail due to unresolved `@setel/platform-sdk-v2` imports) that block all pushes regardless of the changes.

**How to apply:** Use `--no-verify` on `git push` commands in this repo. Still respect pre-commit hooks (lint-staged) which work fine.
