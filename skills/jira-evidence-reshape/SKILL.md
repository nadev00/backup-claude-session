---
name: jira-evidence-reshape
description: Post or reshape developer test evidence on a Jira ticket as a very short comment - one verdict line, one results table, then each screenshot under a one-line caption - keeping every existing inline image. Works on an existing evidence comment (screenshots with loose captions like "before", "after changed in web-admin") or on new local screenshots captured in this session. Use this whenever the user shares a Jira comment link (focusedCommentId) or ticket key and asks to reshape, reformat, restructure, clean up, tidy, or make evidence/screenshots easier to read, or asks to "post the evidence", "format the dev evidence", "prepare evidence for QA", or "make the verification comment look professional", even if they don't say "reshape".
---

# Jira evidence reshape

Turn test evidence into a comment a QA, reviewer, or PM reads in ten seconds: the
verdict, a results table, and the screenshots. Nothing else.

The first rule is length. Earlier versions of this skill posted walls of text that
nobody read, so the comment is the table and the images, and prose is the exception.
The other two rules protect the team: never lose an image, and never write to Jira until
the user has seen the preview and said yes.

## The comment, and its limits

1. **Verdict line.** `Dev verification: PASSED` (or `PASSED WITH GAPS` / `FAILED`),
   environment, date, and the PR link if known. One line.
2. **Results table.** Columns `#`, `Scenario`, `Result`. The scenario cell is one short
   phrase holding the setup and the expected result ("Approve from another origin:
   ignored, modal stays open"). At most 6 rows, at most 15 words per cell.
3. **Screenshots.** Each one sits under a one-line caption that starts with its row
   number ("2. After fix: modal still open"). At most 12 words per caption.
4. **Gaps, only if there are any.** One line each: what is not covered and who covers it.

Hard limits, checked before every preview:

- No intro paragraph, no "what changed" summary, no root cause, no code, no explanation
  of how the test was run. That belongs in the PR, and the verdict line links to it.
- No headings per scenario and no Given/When/Then blocks.
- No id lists, logs, payloads, or step-by-step mechanics. Keep those in a local file and
  give them only when asked.
- Outside the table and the captions: at most 3 lines of text in the whole comment.
- Never build a page of captured API responses and screenshot it. For API results,
  give the Grafana log link for that request in a `Grafana` column instead. Screenshots
  are only for real app or Grafana screens.
- New evidence: at most 2 screenshots per row, and only the ones that prove the row.
  Reshaping an existing comment is different: every original image stays.
- If something feels worth explaining, it is not. Cut it and offer it to the user in
  chat instead.

## Workflow

### 1. Locate the ticket and the evidence

- From a URL like `.../browse/BR-705?focusedCommentId=502914`, the key is `BR-705` and
  the comment id is `502914`. With only a key and a reshape request, pick the most recent
  comment by the current user (`atlassianUserInfo`) that contains media, and confirm it.
- Fetch the ticket with `getJiraIssue` (`view: "evidence"`) for the summary and
  acceptance criteria.
- Reshape: fetch comments with `listJiraIssueComments`, `responseContentFormat: "html"`.
  HTML is required: markdown drops the media nodes.
- New evidence: the source is the local screenshots and results from this session. Skip
  steps 2 and 3.

### 2. Back up the original (reshape only)

Save the fetched comment HTML verbatim to
`~/.claude/jira-evidence-backups/<KEY>-<commentId>-<YYYYMMDD-HHMMSS>.html` before
anything else.

### 3. Inventory the images (reshape only)

List every media node (`<figure data-type="media-single">` and
`<div data-type="media-group">`) with its `data-id`, `data-alt`, and the caption text
right before it. You cannot see these images, so the author's captions are the only
source for what each one shows. Do not describe content you were not told about.

### 4. Build the table rows

- One row per behaviour the ticket asked for, plus one for what must stay unchanged.
- A row is PASS only when the evidence shows the expected result. If the ticket asks for
  something nothing covers, mark it NEEDS EVIDENCE. Never guess PASS.
- Map each screenshot to one row.

### 5. Preview in chat and wait for a yes

Show the comment as it will read, in plain markdown, with each image named by its file
or caption. Add one line saying where it goes: edit comment `<id>` in place if the
current user wrote it, otherwise a new comment (never rewrite someone else's comment).

Then stop and ask. Do not call any Jira write tool, including the upload, before an
explicit confirmation in the user's own message.

### 6. Write the comment

Build the HTML from `references/html-template.md`.

Existing images (reshape):

- Move each original media node into its new place **byte-identical**: same `data-id`,
  attributes, and `data-local-id`. Jira resolves images by `data-id` alone.
- Never invent a `data-id`. Every media node from the original appears exactly once.

New local screenshots:

- Find `uploadAttachmentToJiraIssue` with `discover`. Run phase 1 only for each file
  (`filePath`, then the returned upload command) to get a `fileId` and its collection.
- Read the body format guide once (`getContentFormatGuide` for
  `addOrEditJiraIssueComment`) and place each file as a media node under its caption.
  Do not use `inlineFileId` for more than one image: it appends at the end, away from
  the captions.

Both: no column layouts (`<section data-type="layout-*">`). Call
`addOrEditJiraIssueComment` with `contentFormat: "html"` and the full body.

### 7. Verify

Check the echoed body (or re-fetch as HTML): every `data-id` from the backup or the
uploads is present. Jira may drop `data-local-id` and `data-collection`; compare
`data-id`s only. If one is missing on a reshape, restore from the backup at once and
tell the user. Then report the comment link and the verdict in one or two lines.

## Wording

- Short, plain sentences. No em dashes and no arrow characters; use commas, colons, or
  "then".
- Keep the team's own words for screens, billers, and statuses.
- Write in the ticket's language (usually English).
