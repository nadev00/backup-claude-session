---
name: reviewing-pull-requests
description: Use when asked to review a pull request, PR, or merge request against a ticket, or to draft or post review comments on a colleague's PR as a senior or staff engineer.
---

# Reviewing Pull Requests

## Overview

A staff-level review checks the change against the ticket, the surrounding code, and the
consumers of its contracts, then delivers findings the author can act on in one pass.
Every finding has a severity (used for the verdict only), a why with file:line evidence,
and a fix when the fix is cheap. Sources: Google Engineering Practices reviewer guide, Microsoft Code With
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

| Kind | Blocking | Use for |
|---|---|---|
| issue | yes | Security leak, data loss, ticket AC not met, wrong behaviour |
| question | yes | Unverified contract the change depends on; author must prove it |
| chore | yes | Unrelated or conflicting changes to remove before merge |
| suggestion | no | Better approach with a reason; author may decline |
| note | no | Behaviour change outside ticket scope to disclose |
| nitpick | no | Typos, style, naming |
| praise | no | At least one per review, on something specific |

Any blocking finding means the review verdict is Request changes.

This table is for the verdict and for the write-up shown to the user. Never write the
kind into a posted comment: no `issue (blocking):`, `suggestion (non-blocking):`,
`praise:` or any other prefix. A comment reads like a colleague wrote it.

## Comment recipe

Each inline comment has three short parts, in this order, with no labels and no prefix:

```
This publishes the merchant `apiKey` to the customer device.

`OtacPayment` stores `apiKey` (otac-payment.schema.ts:119) and `db2api` only strips
`_`-prefixed keys, so every failure event ships it over the user-scoped channel.

Suggest an explicit whitelist of fields instead of the whole document.
```

The first line is the claim in plain words, one sentence. The second paragraph states the
observable fact with the file:line that proves it and the consequence, in at most two
sentences. The third paragraph gives the fix, as a ```suggestion block when it is a few
lines on the anchored line, otherwise one sentence. Keep the whole comment under about
60 words: simple words, short sentences, the way one colleague writes to another. If a
blocker must be marked, say it in words in the fix sentence ("this needs fixing before
merge"), never as a prefix.

Rules of form for the whole review, summary included:
- Talk about the code ("this line", "this map"), never the person.
- Cite the ticket AC or the existing pattern the code departs from.
- Ask a plain question when there may be a good reason you cannot see.
- Plain text: no blockquotes, no em dashes or en dashes, no arrows, no headings inside comments.

The review summary is four lines at most: one line naming something specific that is good,
one line listing the blockers by claim, one line for open questions, one line for hygiene
items such as a retitle. Reasoning lives only in the inline comments.

## Delivery

1. Present the full write-up to the user first: verdict, findings by severity, what looks good.
2. When asked to comment, draft every comment with its file and line on the head SHA and
   confirm the line is on the RIGHT side of the diff.
2a. Self-check the whole draft before showing it. Search it for each of these and rewrite
   any hit: the characters `—` and `–`, the strings `->` and `=>` outside code, a line
   beginning with `>`, a paragraph beginning with `why:` or `fix:`, and a comment or
   summary line beginning with a kind prefix (`issue`, `question`, `chore`, `suggestion`,
   `note`, `nitpick`, `praise`, with or without `(blocking)`). The draft is ready only
   when all seven searches return nothing.
3. Posting is outward-facing. End the draft message with exactly this offer and stop:
   "Nothing has been posted. Say go and I will submit these as one Request changes review
   on #N anchored to <sha>." Never post before that go arrives.
4. After the go, submit as one review, not scattered comments. See posting-review.md.
5. Report the review URL and the list of anchored comments back to the user.

## Common mistakes

| Mistake | Fix |
|---|---|
| Kind prefix on a comment (`issue (blocking):`, `praise:`) | Remove it; start with the claim in plain words |
| Comment longer than about 60 words | Cut to claim, proof, fix; details go in the chat with the user, not on the PR |
| Claim without evidence | Add the file:line that proves it |
| Whole-document serialisation waved through | Open the schema; whitelist fields |
| Unmapped fallback path ignored | Trace the default branch of every map or switch to its user-visible outcome |
| Comments anchored by file only | Anchor to head SHA and line, or they land on the wrong code after a push |
| Posting without a go | Drafts first, one review after approval |
