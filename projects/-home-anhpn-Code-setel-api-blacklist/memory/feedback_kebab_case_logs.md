---
name: kebab-case-log-context
description: Use kebab-case for log context/message strings, not camelCase or PascalCase
type: feedback
---

Use kebab-case for log context strings in this project.

**Why:** Team convention for log messages — makes them consistent and easier to search in Grafana.

**How to apply:** When writing log messages, use kebab-case for the message string (second arg). Log context object keys (first arg) should use camelCase shorthand: `{userId, referenceType}`. The user changed their mind from kebab-case keys to camelCase keys.
