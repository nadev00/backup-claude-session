---
name: No repo mentions in commit messages
description: Never reference other repos (api-wallets, api-payments, etc.) in commit messages
type: feedback
---

Do not mention other Setel repos in commit messages. Commit messages should describe what changed, not where the pattern came from.

**Why:** Commit history should be self-contained. Referencing other repos adds noise and creates confusing cross-references.

**How to apply:** Instead of "align with api-wallets convention", say "align Kafka config with platform convention" or just describe the change itself.
