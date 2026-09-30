#!/bin/sh
# Removes claude-mem's PreToolUse "file-context" hook, which silently rewrites a
# Read call to `limit: 1` and substitutes stored notes for the real file.
# Pull-based memory (get_observations / smart_search) is untouched.
#
# Re-run this after every claude-mem plugin update — the fix lives inside the
# plugin cache and is overwritten on upgrade.
#   sh ~/.claude/hooks/claude-mem-strip-read-hook.sh
set -e

ROOT=$(ls -dt "$HOME"/.claude/plugins/cache/thedotmack/claude-mem/[0-9]*/ 2>/dev/null | head -1)
[ -n "$ROOT" ] || { echo "claude-mem not installed — nothing to do."; exit 0; }

HOOKS="${ROOT}hooks/hooks.json"
[ -f "$HOOKS" ] || { echo "no hooks.json at $HOOKS"; exit 0; }
[ -f "$HOOKS.orig" ] || cp "$HOOKS" "$HOOKS.orig"

python3 - "$HOOKS" <<'PY'
import json, sys

path = sys.argv[1]
with open(path) as fh:
    data = json.load(fh)

hooks = data.get("hooks", {})
removed = 0

for event in list(hooks):
    groups = []

    for group in hooks[event]:
        kept = [h for h in group.get("hooks", []) if "file-context" not in h.get("command", "")]
        removed += len(group.get("hooks", [])) - len(kept)

        if kept:
            group["hooks"] = kept
            groups.append(group)

    if groups:
        hooks[event] = groups
    else:
        del hooks[event]

if removed:
    with open(path, "w") as fh:
        json.dump(data, fh, indent=2)

print(f"file-context hooks removed: {removed}")
print("remaining events:", ", ".join(sorted(hooks)))
PY

echo "backup: $HOOKS.orig"
echo "Restart Claude Code for this to take effect."
