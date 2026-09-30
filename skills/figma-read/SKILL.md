---
name: figma-read
description: Read a Figma design file or FigJam board (user flows, screen mockups, field labels, helper text, annotations, arrow order) cheaply on a free or view-only Figma account, and turn it into a text report for ticket analysis. Use whenever the user shares a figma.com link (board, design, file, proto) or says "check the Figma", "read the design", "look at the user flow / handoff", even when it is buried in a Jira ticket description. Always runs in an sn subagent, never in the main thread.
---

# Figma read

Goal: get everything a developer needs from a Figma or FigJam link (every screen, field,
default, button state, message, and which screen leads to which) as a text report on
disk, while spending as few tokens and Figma API calls as possible.

The expensive way (zoom, pan, and full-page screenshots in a loop) cost about 153k
subagent tokens and 66 tool calls for one 10-frame flow (BR-727, 2026-09-29). Everything
below exists to beat that.

## Rule 1: never in the main thread

The main session does not drive Playwright or call the Figma API. It dispatches one
`sn` subagent (Agent tool, `subagent_type: sn`, no `model` argument) with the brief
below, then reads the report file the agent writes. The main session still reviews the
report and spot-checks one or two screenshots itself before using it in any analysis.

## Rule 2: read-only

Never edit, comment on, move, or resolve anything in Figma. Never print, log, or copy
the Figma token into chat, reports, or repo files.

## Dispatch brief (fill in the angle brackets)

```
Read the Figma link below using the figma-read skill procedure in
~/.claude/skills/figma-read/references/procedure.md. Follow it step by step
(method ladder, token discipline, report format). Read-only: change nothing in Figma.

Link: <figma URL>
Context: <ticket key and one or two lines on what the design is for>
Scope: <which part of the board matters, e.g. "the single service flow";
        what to only summarise, e.g. "group and child rows, one line each">
Questions to answer: <anything specific the main session needs, optional>
Output dir: <repo>/.scratch/<TICKET>/   (report: figma-flow.md, images: figma/)
Viewport: 1600 x 1000 (the clip numbers in the procedure assume it)
Login fallback: <path to a credentials file if the user named one, else "ask me">

When done, append a dated entry to ~/.claude/skills/figma-read/references/field-notes.md
(method used, which probes worked or failed, tool calls, screenshots read, anything that
surprised you). Return only a summary of 200 words or fewer plus the report path.
```

## After the agent returns

1. Read `figma-flow.md` yourself (it is text, cheap).
2. Open one or two of the screenshots that carry the most important facts and check them
   against the report.
3. If field notes show a probe newly worked or failed, tell the user: the ladder in
   `procedure.md` may need reordering.
