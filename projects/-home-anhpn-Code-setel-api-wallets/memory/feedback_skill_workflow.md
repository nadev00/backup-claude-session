---
name: Follow SKILL.md workflow from api-blacklist
description: User follows the AI-assisted coding workflow from api-blacklist/.cursor/skills/SKILL.md — brainstorm → spec.md → implementation → review
type: feedback
---

Always follow the SKILL.md workflow when working together:
1. **Brainstorming** — discuss, analyze, agree on approach (do not jump to code)
2. **spec.md** — create a spec document in the project repo capturing the agreed approach before implementing
3. **Implementation** — execute the plan
4. **Review** — human reviews all changes before merge/commit

**Why:** This is the user's preferred collaboration style. Skipping straight to ExitPlanMode/implementation without a project-level spec.md violates the workflow.

**How to apply:** After brainstorming is done, create a `spec.md` file in the project (or feature branch) documenting acceptance criteria, edge cases, tasks, and decisions — BEFORE writing any implementation code. Also: do NOT add comments to code unless they add real value — "SHOULD NOT: Comment unnecessary" per SKILL.md.
