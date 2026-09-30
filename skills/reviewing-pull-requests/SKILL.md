---
name: reviewing-pull-requests
description: Use when asked to review a pull request, PR, or merge request against a ticket, or to draft or post review comments on a colleague's PR as a senior or staff engineer.
---

# Reviewing Pull Requests

## Overview

A staff-level review checks the change against the ticket, the surrounding code, and the
consumers of its contracts, then delivers findings the author can act on in one pass.
Every finding carries a severity label, a why with file:line evidence, and a fix when the
fix is cheap. Sources: Google Engineering Practices reviewer guide, Microsoft Code With
Engineering Playbook, Conventional Comments spec, GitHub PR review docs.

## Evidence gathering (do this yourself, not via subagent)

1. **Ticket.** Read the acceptance criteria and any linked tickets. Note the ticket key.
2. **PR metadata.** `gh pr view N --json title,body,headRefName,headRefOid,commits,files,reviews`.
   Record the head SHA; every comment anchors to it.
3. **Diff, non-test first.** `git fetch origin <head>` then `git diff origin/<base>...origin/<head>`.
   Read the full functions the diff touches, not just the hunks.
4. **Contracts.** For every new call to another service, event, or queue, find the
   consumer or producer in sibling repos and compare the shape with existing usages.
5. **Data exposure.** For every object serialised to a client, log, event, or webhook,
   open the schema and list the fields. Credentials, keys, and PII in a whole-document
   dump are a blocking finding.
6. **Tests and CI.** Read the test diff for coverage of each new branch. Check CI status.
7. **Hygiene.** Ticket key matches title and branch, PR body exists, no unrelated files,
   no drive-by reformatting, no changes that collide with recently merged PRs.

## Finding classification

| Label | Decoration | Use for |
|---|---|---|
| issue | (blocking) | Security leak, data loss, ticket AC not met, wrong behaviour |
| question | (blocking) | Unverified contract the change depends on; author must prove it |
| chore | (blocking) | Unrelated or conflicting changes to remove before merge |
| suggestion | (non-blocking) | Better approach with a reason; author may decline |
| note | (non-blocking) | Behaviour change outside ticket scope to disclose |
| nitpick | | Typos, style, naming |
| praise | | At least one per review, on something specific |

Any `(blocking)` finding means the review verdict is Request changes.

## Comment recipe

Each inline comment has three parts, in this order, with no part labels:

```
issue (blocking): this publishes the merchant `apiKey` to the customer device.

`OtacPayment` stores `apiKey` as a required field (otac-payment.schema.ts:119) and
`db2api` only strips `_`-prefixed keys, so every failure event ships the credential
over the user-scoped channel.

Suggest an explicit whitelist (id, code, amount, merchantId, appliedVouchers) rather
than the whole document, so fields added later stay out by default.
```

The first line is `label (decoration): one-line claim`. The second paragraph states the
observable fact with the file:line that proves it and the consequence. The third
paragraph gives the fix, as a ```suggestion block when it is a few lines on the anchored
line, otherwise one sentence. The second and third paragraphs are ordinary prose and
begin with a normal sentence, exactly as in the example above.

Rules of form for the whole review, summary included:
- Talk about the code ("this line", "this map"), never the person.
- Cite the ticket AC or the existing pattern the code departs from.
- Use `question` when there may be a good reason you cannot see.
- Plain text: no blockquotes, no em dashes or en dashes, no arrows, no headings inside comments.

The review summary is four lines at most: one `praise:` line naming something specific,
one line listing the blockers by claim, one line for open questions, one line for hygiene
items such as a retitle. Reasoning lives only in the inline comments.

## Delivery

1. Present the full write-up to the user first: verdict, findings by severity, what looks good.
2. When asked to comment, draft every comment with its file and line on the head SHA and
   confirm the line is on the RIGHT side of the diff.
2a. Self-check the whole draft before showing it. Search it for each of these and rewrite
   any hit: the characters `—` and `–`, the strings `->` and `=>` outside code, a line
   beginning with `>`, and a paragraph beginning with `why:` or `fix:`. The draft is
   ready only when all six searches return nothing.
3. Posting is outward-facing. End the draft message with exactly this offer and stop:
   "Nothing has been posted. Say go and I will submit these as one Request changes review
   on #N anchored to <sha>." Never post before that go arrives.
4. After the go, submit as one review, not scattered comments. See posting-review.md.
5. Report the review URL and the list of anchored comments back to the user.

## Common mistakes

| Mistake | Fix |
|---|---|
| Severity in free text ("Blocking, security.") | Use the label table; labels are parseable and consistent |
| Claim without evidence | Add the file:line that proves it |
| Whole-document serialisation waved through | Open the schema; whitelist fields |
| Unmapped fallback path ignored | Trace the default branch of every map or switch to its user-visible outcome |
| Comments anchored by file only | Anchor to head SHA and line, or they land on the wrong code after a push |
| Posting without a go | Drafts first, one review after approval |
