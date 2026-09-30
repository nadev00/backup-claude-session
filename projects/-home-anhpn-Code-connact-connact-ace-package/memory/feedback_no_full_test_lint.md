---
name: No full test or lint runs
description: Never run full npm run test:unit or npm run lint — only lint changed files
type: feedback
---

Do not run `npm run test:unit` or `npm run lint` on the full project after code changes. Only lint the specific files that were changed.

**Why:** The full test suite and full lint are unreliable and slow. The user explicitly requested scoped verification only.

**How to apply:** After making code changes, run ESLint only on the changed component files, e.g. `npx eslint force-app/main/default/lwc/<componentName>/**/*.js`. Prettier runs automatically via Husky pre-commit hook.
