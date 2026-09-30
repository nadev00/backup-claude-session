---
name: No auto-committing docs or spec files
description: Never commit design docs/specs automatically — keep them local, only provide commit message suggestions
type: feedback
---

Do not commit design docs, spec files, or any documentation files automatically. Keep them local in the project only.

**Why:** User wants control over what gets committed. Docs/specs should stay local and uncommitted.

**How to apply:** When writing spec or design files, just write the file locally. If the user wants a commit message, suggest one in the chat but do NOT run `git commit`. This applies to all docs in `docs/superpowers/specs/`, `docs/superpowers/plans/`, and similar locations. Never include doc files in `git add`.
