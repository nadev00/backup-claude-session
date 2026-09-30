---
name: Save plans in repo docs directory
description: User wants plan/spec files saved in the repo's docs/ directory, not in .claude/plans/
type: feedback
---

Save plan and spec files to the repo's `docs/` directory, not to `.claude/plans/`. The user expects to find planning documents alongside the codebase.

**Why:** User couldn't find the plan file because it was in `.claude/plans/` instead of the project's `docs/` directory where they were looking.

**How to apply:** When writing plan or spec documents, always save them to the repo's `docs/` directory (or a subdirectory within it).
