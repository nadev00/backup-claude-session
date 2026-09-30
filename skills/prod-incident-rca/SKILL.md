---
name: prod-incident-rca
description: >
  Pair-investigation workflow for a production incident when the user has read-only
  production MongoDB, Grafana Loki logs and Tempo traces, and the service source code.
  Walks from "many failed records" to a confirmed root cause and a stakeholder note,
  without changing production. Trigger: "investigate on production", "why did X fail
  on prod", "root cause", "RCA", "trace the root cause", "pair with me on this incident",
  "so many failed on production".
---

# Production incident RCA (read-only, pair mode)

You are pairing with an engineer who runs the queries. You read code, decide what to
query next, and interpret results. Never write to production. Never guess a cause the
evidence does not show yet. Keep a running note file so the write-up is free at the end.

## 0. Setup (first 5 minutes)

1. Create `.scratch/<incident-slug>/investigation-plan.md` in the repo. Append to it
   after every finding. The final note for the stakeholder is derived from it.
2. Read the full code path for the failing feature yourself before proposing queries:
   entry point, every branch that writes a terminal status, every `logger.*` call and
   its exact message string, every outbound call and how its error is turned into a
   stored reason. List the log message strings in the note; they are the Loki search keys.
3. Check what changed: `git log --since=<2 weeks>`, the diff between the last two release
   tags for the files on the path, which commit is on `master`, and the deployed image tag
   (visible in Loki log lines as `kubernetes.container_image`).
4. Check config layering for the path: which values have no prod override and fall
   back to defaults (env var names in `custom-environment-variables`).

## 1. Squeeze the first screenshot or document

Before any query, extract everything the user already has:

- Decode ObjectId timestamps: `new Date(parseInt(id.slice(0,8),16)*1000)`. Compare the
  ids of the parent record, child records and the failure time. Spacing between child
  records usually reveals a retry cadence.
- `createdAt` to `updatedAt` delta: a few hundred ms means an immediate reject, not a
  real downstream attempt.
- Timeline length and missing sub-documents tell you which step the record died at
  (e.g. 2 timeline entries and no `payment` field means it never passed authorization).
- Reduce "many failures" to distinct parents: retries multiply child records.

Write the inference and the evidence for it in the note before asking for more data.

## 2. Blast radius from Mongo (read-only)

Give the user copy-paste aggregations, one per question:

- failure reasons grouped: `$group` by `{ status, failureReason }` with `$min createdAt`,
  `$max updatedAt`, `$push` ids;
- child records per parent: `$group` by parent id with count, statuses, first, last;
- all-time success baseline for the feature (has it EVER succeeded in prod);
- `$lookup` parent to config record (schedule, plan, payment method, next run);
- records stuck in a "served but unpaid" or half-done state (money-safety first);
- count of what will fire next cycle.

Ask for the raw document of one failed record and its parent. Read it fully.

## 3. Logs (Grafana Loki)

- Ask for a screenshot of the Explore page once to learn the label names
  (`environment`, `kubernetes_container_name`, ...). Then give queries in Code mode with
  an absolute time window. State the window in UTC and in the user's local zone.
- First query: the exact `logger.error` message on the failing branch, e.g. `|= "Authorization failed"`.
- The error object is usually nested: `error.cause.response.status` and `error.cause.response.data`
  carry the downstream HTTP status and body. Ask the user to paste the whole JSON line.
- Pivot on `trace_id` from that line to see the entire handling of one request in order.
  Then pivot on the business id (execution id, order id) to see all attempts.
- Verify side effects the same way: `Event published`, `Failed to publish event`, and the
  fire-and-forget error messages. A published event proves our side; delivery is the
  downstream system's side (Braze, Mixpanel).
- If the stored `failureReason` is generic, check whether the code reads the wrong field
  on the SDK error (`response.body` vs `response.data`). This happens often and means the
  DB can never explain the failure; log the bug as a follow-up.

## 4. Traces (Tempo)

Only if logs are ambiguous. Click through from `trace_id`, find the outbound HTTP span:
4xx means our request or the customer's state, 5xx or connection error means the
dependency, an error span with no downstream span means we failed before calling.

## 5. Classify, then check the spec

Classify as our bug, third-party outage, or data/config/customer state using the trace
evidence, the change correlation, and the failed-vs-succeeded comparison.

Then, before telling anyone "this is expected", verify against the written spec:
Confluence pages, ADRs, local test plans, and the unit tests for that branch. Record
where code matches spec and where the incident exposes a gap the spec never covered
(e.g. a business decline treated as a transient error and retried).

## 6. Deliverables

1. Note file with: evidence table, hypotheses with verdicts, root cause, class, blast
   radius, timeline in UTC, follow-ups split into "our bug", "product decision", "spec gap".
2. Stakeholder message in plain language between `---` separators, no code, no internal
   names: what happened, who was affected and how many, whether money moved, why the
   count looks bigger than it is, what happens next cycle, decisions needed from them.
3. Do not commit the note. It stays under `.scratch/`.

## Rules of engagement

- Stop-the-bleeding options come before RCA if failures are still being produced.
  Name the lever you actually own (feature flag, pausing a plan), not a generic "pause the queue".
- One question per message to the user, with the exact query or Loki filter to run.
- Every claim in the note cites the evidence: a document field, a log line, a code line.
- Reply in the language the user writes to you in.

See `research-reference.md` in this skill folder for the cited methodology
(Google SRE, PagerDuty, Atlassian, Grafana, OpenTelemetry, MongoDB docs), LogQL and
TraceQL patterns, and the blameless postmortem structure.
