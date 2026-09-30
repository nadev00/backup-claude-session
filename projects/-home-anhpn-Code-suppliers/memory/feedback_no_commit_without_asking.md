---
name: Do not commit without explicit request
description: Never create git commits unless the user explicitly asks to commit — just write files and let user decide
type: feedback
---

Never create git commits unless the user explicitly asks to commit. Just write/edit files and leave them unstaged.

**Why:** User wants full control over their git history. Unsolicited commits are disruptive and need to be reverted.

**How to apply:** After writing files, just confirm they exist. Don't run `git add` or `git commit`. Wait for the user to say "commit" or use /commit.
