---
name: No auto commit or push
description: Never commit or push without explicit user request — pre-commit hook exists that blocks unauthorized commits
type: feedback
originSessionId: 879551ba-f96d-44dd-9079-4c4b30581d5d
---
Never commit or push code unless the user explicitly asks. Instead, suggest a commit message following the convention `fix(BR-XXX): ...` or `feat(BR-XXX): ...` with the branch/issue number.

**Why:** The user has a pre-commit hook that runs tests. Committing without being asked wastes time on hook runs and takes control away from the user. The user wants to decide when to commit.

**How to apply:** After completing a fix or feature, present a suggested commit message in the convention format (e.g., `fix(BR-214): ...`) and wait for the user to ask you to commit. Same for push — never push unless explicitly requested.
