---
name: jira-evidence-reshape
description: Reshape a developer's test-evidence comment on a Jira ticket (screenshots with loose captions like "before", "after changed in web-admin") into a scannable verification report - verdict line, builds, results table, then Given/When/Then per scenario with each screenshot under the scenario it proves - while keeping every existing inline image, and flag evidence gaps against the ticket. Use this whenever the user shares a Jira comment link (focusedCommentId) or ticket key and asks to reshape, reformat, restructure, clean up, tidy, or make evidence/screenshots easier to read, or asks to "format the dev evidence", "prepare evidence for QA", or "make the verification comment look professional", even if they don't say "reshape".
---

# Jira evidence reshape

Turn a messy evidence comment into something a QA, reviewer, or PM can scan in ten
seconds: the verdict first, a results table second, and the proof (screenshots) under
the scenario it proves. The layout follows how test documentation is normally
structured: precondition, action, expected result (Gherkin Given/When/Then, ISO/IEC/IEEE
29119-3), with a summary before details.

The comment is visible to the whole team and holds screenshots that cannot be recreated
from the API, so the two things that matter most are: never lose an image, and never
write to Jira until the user has seen the preview and said yes.

## Workflow

### 1. Locate the ticket and the comment

- From a URL like `.../browse/BR-705?focusedCommentId=502914`, the key is `BR-705` and
  the comment id is `502914`. With only a key, pick the most recent comment by the
  current user (`atlassianUserInfo`) that contains media, and confirm it with the user.
- Fetch the ticket with `getJiraIssue` (`view: "evidence"`) for the summary,
  description, and any acceptance criteria.
- Fetch comments with `executeRead` + `listJiraIssueComments`,
  `responseContentFormat: "html"`. HTML is required: markdown drops the media nodes,
  and writing markdown back would delete the screenshots.

### 2. Back up the original before anything else

Save the fetched comment HTML verbatim to
`~/.claude/jira-evidence-backups/<KEY>-<commentId>-<YYYYMMDD-HHMMSS>.html`. This is the
undo button if the edit goes wrong, so do it even though you will ask before editing.

### 3. Inventory the evidence

List every media node (`<figure data-type="media-single">...</figure>` and
`<div data-type="media-group">`) with its `data-id`, its `data-alt`, and the caption text
that sits right before it. You cannot see the images, so the author's captions and alt
text are your only source for what each one shows. Do not describe image content you
have not been told about.

### 4. Build scenarios and find gaps

- Derive the scenarios from the ticket: what behaviour did it ask for, and what must
  stay unchanged? Each becomes a Given/When/Then.
  - **Given:** the starting state (the data or setup that exists).
  - **When:** the single action taken.
  - **Then:** the observable expected result.
- Map each screenshot to the scenario and step it proves (usually Before goes under
  Given, the admin/config change under When, After under Then).
- A scenario is PASS only when its captions show the expected result. If the ticket asks
  for something no screenshot covers (for example, the exact bug case, or "stored data is
  unchanged"), mark it NEEDS EVIDENCE and say what to capture. Guessing PASS here is the
  one thing that makes the whole comment untrustworthy.
- Add automated test results or build info only if they are known from this session or
  can be read from the local repo (`git log -1 --format=%h`, branch name,
  `gh pr list --head <branch>`). Omit a row rather than invent it.

### 5. Preview in chat and wait for a yes

Show the user, in plain markdown (not a code block):

1. The reshaped comment as it will read.
2. The screenshot mapping: which caption goes under which scenario and step.
3. The gaps: each NEEDS EVIDENCE item and exactly what to capture. Offer to drop them:
   often the user only wants the existing evidence reformatted, and then the verdict
   is based on what the screenshots show.
4. Where it will be written: edit comment `<id>` in place if the current user wrote
   it; otherwise a new comment (never rewrite someone else's comment).

Then stop and ask. Do not call any Jira write tool before an explicit confirmation in the
user's own message.

### 6. Write the comment

Build the HTML from `references/html-template.md`. The rules that protect the images:

- Move each original media node into its new place **byte-identical**: same `data-id`,
  attributes, and `data-local-id`. Jira resolves images by `data-id` alone and strips
  `data-collection` on save, so a fetched node can be written back as-is.
- Never invent a `data-id`. For a missing screenshot, put a warning-panel placeholder
  saying what to add; the user drops the image in afterwards.
- Every media node from the original must appear exactly once in the new body.
- No column layouts (`<section data-type="layout-*">`): Jira refuses them.

Call `addOrEditJiraIssueComment` with `commentId` (or none, for a new comment),
`contentFormat: "html"`, and the full body.

### 7. Verify

The write response echoes the stored body, so check it (or re-fetch the comment as HTML)
for every `data-id` from the backup. Jira may drop `data-local-id` on figures and
`data-collection` on media; that is expected and harmless, so compare `data-id`s only.
If any are missing, restore from the backup file immediately and tell the user. Then
report: the link to the comment, the verdict, and the remaining gaps.

## Keep it short

A verification comment is read in under a minute or not at all. Say each fact once:

- The results table carries the expected result. Do not repeat it in prose below.
- Under the table, give each screenshot one or two caption lines (setup, then what the
  image proves). Use a full Given/When/Then block only when the scenario cannot be
  understood from its table row.
- Leave out long id lists, per-record change logs, and step-by-step test mechanics.
  Summarise them in one line ("10 test plans, all cancelled") and keep the detail in a
  local file the user can share on request.
- Cases with no evidence get one line each: why not, and what covers them instead.
- If the draft is longer than about one screen of text plus the images, cut again
  before previewing.

## Writing style for the comment

- Verdict line: `Dev verification: PASSED` only if every scenario is PASS; otherwise
  `Dev verification: PASSED WITH GAPS` or `FAILED`, plus the environment and the date.
- Short, plain sentences. No em dashes and no arrow characters; use commas, colons, or
  "then".
- Keep the author's own domain words (operator names, screens) so the team recognises
  the evidence.
- Keep the comment in the ticket's language (usually English).
