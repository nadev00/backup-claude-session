---
name: NPM script naming convention
description: Use kebab-case for npm scripts, follow best practice over existing camelCase convention
type: feedback
---

Use kebab-case for npm script names (e.g. `cron:abandoned-flow` not `cron:abandonedFlow`), following npm best practice.

**Why:** User prefers following official docs/best practices over existing codebase conventions when they conflict. The existing `cron:expirePendingOrders` is legacy — new scripts should use kebab-case.

**How to apply:** Any new npm scripts should use kebab-case. Don't rename existing ones (separate refactor concern).
