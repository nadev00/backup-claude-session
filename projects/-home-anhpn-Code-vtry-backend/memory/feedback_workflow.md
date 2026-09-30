---
name: Workflow preferences
description: User preferences for docs location, branching, and commit timing
type: feedback
---

1. Write design docs and plans to `./docs` in the current working directory (vtry-backend), not to vtry-doc or other repos.
   **Why:** User wants specs/plans co-located with the code.
   **How to apply:** Use `docs/superpowers/specs/` and `docs/superpowers/plans/` under vtry-backend.

2. Checkout from main to a new feature branch before making changes.
   **Why:** User wants clean branch separation.
   **How to apply:** Always `git checkout -b feat/<feature-name>` from main before starting work.

3. Do NOT commit until the user has reviewed the changes and approved.
   **Why:** User wants to review diffs before any commit happens.
   **How to apply:** Make file changes, then ask user to review. Only commit after explicit approval.

4. Always run code-simplifier after finishing implementation.
   **Why:** User wants clean, consistent code before review.
   **How to apply:** After implementation is done, invoke the simplify skill scoped to new changes only.

5. Always run code-reviewer on new changes before committing.
   **Why:** User wants a quality gate before any commit.
   **How to apply:** After code-simplifier, run code-reviewer scoped to the branch diff only — never review/modify existing code.
