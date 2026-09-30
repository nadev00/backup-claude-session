---
name: No direct push to master
description: Never push commits directly to master/main — create a separate branch and let user handle the push/PR
type: feedback
---

Never push directly to master. Create a separate branch for changes and let the user handle pushing and PR creation.

**Why:** User prefers to control what goes to remote master. They want to review before pushing.

**How to apply:** After committing, create a feature branch (e.g., `docs/feature-name` or `feat/feature-name`). Never run `git push` to master unless explicitly asked.
