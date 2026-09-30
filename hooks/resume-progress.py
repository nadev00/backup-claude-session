#!/usr/bin/env python3
"""SessionStart(compact) hook.

After an auto-compact (or manual /compact), earlier turns are summarized and
detail is lost. This re-injects a concise progress handoff so the fresh agent
continues without re-discovery.

It finds the active progress markdown for the current project — a root
PROGRESS.md/TODO.md, or the newest superpowers plan file under
docs/superpowers/plans/ — and injects it as SessionStart additionalContext,
alongside a standing reminder of what to re-establish.

Fails open: any error just skips injection (exit 0, no output).
"""

import json
import os
import sys
from pathlib import Path

MAX_CHARS = 12000  # cap the embedded excerpt so a huge plan file can't bloat context


def project_root(payload):
    for candidate in (payload.get("cwd"), os.environ.get("CLAUDE_PROJECT_DIR"), os.getcwd()):
        if candidate and Path(candidate).is_dir():
            return Path(candidate)

    return Path.cwd()


def find_progress_file(root):
    candidates = []

    for name in ("PROGRESS.md", "TODO.md"):
        path = root / name

        if path.is_file():
            candidates.append(path)

    plans = root / "docs" / "superpowers" / "plans"

    if plans.is_dir():
        candidates.extend(path for path in plans.rglob("*.md") if path.is_file())

    if not candidates:
        return None

    return max(candidates, key=lambda path: path.stat().st_mtime)


REMINDER = (
    "Auto-compact just ran, so earlier turns were summarized and detail was lost. "
    "Before doing anything else, re-establish and keep working from: the current "
    "implementation phase, the markdown / plan files we created or discussed, what is "
    "DONE, what is IN PROGRESS, what was left behind, and the remaining TODO. Do not "
    "re-discover work already recorded — pick up exactly where we left off."
)


def build_context(progress_file):
    if progress_file is None:
        return (
            REMINDER
            + "\n\nNo PROGRESS.md or superpowers plan file was found here. If we were "
            "mid-task, reconstruct the above from the compaction summary and state it "
            "back to me before proceeding."
        )

    try:
        text = progress_file.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return REMINDER

    excerpt = text[:MAX_CHARS]
    truncated = "\n\n[...truncated — read the full file for the rest...]" if len(text) > MAX_CHARS else ""

    return (
        REMINDER
        + f"\n\nActive progress file (source of truth): {progress_file}\n"
        + "----- begin file -----\n"
        + excerpt
        + truncated
        + "\n----- end file -----"
    )


def main():
    try:
        payload = json.load(sys.stdin)
    except (json.JSONDecodeError, ValueError):
        payload = {}

    context = build_context(find_progress_file(project_root(payload)))

    output = {
        "hookSpecificOutput": {
            "hookEventName": "SessionStart",
            "additionalContext": context,
        }
    }

    print(json.dumps(output))


if __name__ == "__main__":
    main()
