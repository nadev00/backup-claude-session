---
name: change-review-page
description: >
  Build one self-contained HTML page that explains a finished ticket, PR or
  branch to the reviewer and to the engineer who did it: verdict first, then
  before and after numbers, the reviewer's feedback mapped to changes, one flow
  and one real record before and after, acceptance criteria with proof, a
  before/after chart, decisions, files, open items, risk and rollback, and the
  commands to re-check everything. Use this whenever someone asks to "visualize
  what we did", "explain this ticket/PR to the reviewer", "help NAME understand
  what we finished", "make a review page / review summary / HTML report of the
  change", "show the before and after", or wants a reviewer to trust a change
  quickly, even if they never say HTML. Not for manager-level summaries (use
  manager-brief) and not for reviewing someone else's PR (use
  reviewing-pull-requests).
---

# Change review page

A reviewer opens this page with three questions: what changed, why, and how do I know it works. The page answers them in that order, and every claim on it points at something the reviewer can re-run. It is a proof document, so its credibility comes from real output and honest gaps, not from polish.

Assets in this skill:

- `assets/template.html`: the page skeleton with all CSS (light, dark, print). Start from it.
- `assets/example-log-optimization.html`: a finished page (BR-764, log cleanup in a NestJS service). Open it to see the target quality and tone.
- `scripts/dumbbell.py`: turns a JSON spec of before/after counts into an accessible SVG dumbbell chart plus table view.
- `scripts/render-check.sh`: screenshots the page in light, dark and narrow widths, slices it for viewing, and counts em dashes and external assets.
- `references/sections.md`: every section, when to include it, what goes in it, and why. Read before writing.
- `references/design-rules.md`: picking a visual, color, accessibility, print, and the pitfalls list. Read when adding a visual or fixing a render issue.
- `references/sources/research-2026-11-13.md`: the research behind both references, with URLs.

## Workflow

### 1. Gather facts (do this yourself, don't delegate the reading)

Collect these before writing a word. Each becomes a cited number or row on the page.

- **Ticket**: acceptance criteria as written, epic, links. If a ticket tracker is connected, read it; otherwise ask for the ACs.
- **Code state**: branch, base, commit shas, `git diff --stat <base>...HEAD` (files, plus and minus lines), and any uncommitted changes. The page must say exactly which state it describes.
- **Reviewer feedback**: PR comments, chat quotes the user pasted, earlier rounds. One row each.
- **Before and after measurements**: whatever the work's own tooling produces (audit scripts, test counts, probe output, benchmark, query plans, bundle size). Run them on both the base and the branch. Note anything the tool undercounts or misses.
- **Tests**: what ran, pass counts on both sides, and what could not run locally and why.
- **A real record**: run the changed code on a synthetic fixture to capture one real "after" output (log line, API response, event). The "before" side may be reconstructed from the base code if it can't be run; label which is which.
- **Open items**: uncommitted fixes, approvals not given, unmeasured prod effects, judgement calls, things deliberately left alone.

Never paste real secrets, tokens or personal data into the page, even from logs. Use reserved example values.

### 2. Plan the page

Read `references/sections.md`. Pick the sections that have real content; drop the rest and renumber. Write the verdict sentence first: if you can't state it in two sentences, the page will wander.

### 3. Write it from the template

Copy `assets/template.html` to the output path (default: next to the ticket's other notes, for example `.scratch/<feature>/<ticket>-review.html`). Replace every `[...]` placeholder. Then:

- For the chart, write a spec and paste the script output into the chart section:
  ```bash
  python3 ~/.claude/skills/change-review-page/scripts/dumbbell.py spec.json > chart.html
  ```
  Spec shape: `{"id": "scan", "title": "...", "caption": "...", "before_label": "develop", "after_label": "this branch", "table_summary": "Table view", "rows": [{"label": "short axis label", "title": "full name", "before": 60, "after": 9, "note_html": "what is left"}]}`.
- Use the user's writing rules (for example no em dashes, no arrows) and plain words. Explain jargon once.
- Link evidence: feedback rows point at the section that proves them; criteria rows name the test or command.

### 4. Render and look

```bash
bash ~/.claude/skills/change-review-page/scripts/render-check.sh <page.html> <tmp-dir>
```

Read the slices it writes (light, dark, narrow). Look for clipped code, wrapped tiles, label collisions in the chart, unreadable dark-mode text, and tables squeezed into tall narrow columns. Fix and re-render until clean. The script also reports em dashes and external assets; both should be zero.

### 5. Self-check before handing over

- Every number has a source on the page (tile note, table, method footer) and matches the latest code state.
- Every `<summary>` count matches its list.
- The "after" record is real output, and the text says how it was made.
- Gaps are visible: not measured, not run locally, not committed, needs approval.
- Measured, read-from-code and not-measured are separated in the footer.

### 6. Report

Give the user the file path and a `file://` link to open, a 3 to 5 line summary of what the page claims and its main gaps, and anything you could not verify. Offer to export it (for example as a PR comment summary or to Confluence) rather than doing it, since that publishes it.

## Tone

Write for a senior engineer who is busy but careful. Short sentences, active voice, concrete names (`http.request.completed`, not "the new log"). Say "we" for the work. When the change differs from what a reviewer asked for, say so directly and give the reason; a reviewer trusts a page that shows its disagreements more than one where everything is green.
