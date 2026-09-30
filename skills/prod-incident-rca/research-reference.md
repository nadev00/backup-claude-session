# Tracing the Root Cause of a Failed Recurring Payment Batch: A Research Report

## Context and Scope

This report answers a specific question: how do staff and senior software engineers
systematically trace the root cause of a production incident where a batch of
scheduled/recurring payment executions failed, given read-only access to production
MongoDB, Grafana logs (Loki), distributed tracing (Tempo/OpenTelemetry), and the
service source code. The target shape of service (NestJS, Mongoose, BullMQ/Redis
queue, third-party HTTP payment provider) is used as the running example throughout,
but the techniques below are drawn from vendor and standards documentation, not from
this specific codebase.

---

## 1. General Investigation Method

### 1.1 Stop the bleeding before you finish the root cause

The Google SRE book is explicit that mitigating user impact takes priority over full
diagnosis: "Stopping the bleeding should be your first priority; you aren't helping
your users if the system dies while you're root-causing" (Google SRE Book, Effective
Troubleshooting). The same chapter frames troubleshooting as an iterative loop of
Problem Report, Triage, Examine, Diagnose, and Test/Treat, and calls out that triage
means making "the system work as well as it can under the circumstances" (pausing a
queue, disabling a feature flag, failing over) even before the underlying defect is
understood.

PagerDuty's incident response documentation reflects the same ordering: incidents are
first stabilized (mitigation), and postmortem/root-cause work happens afterward, once
the customer-facing symptom is under control (PagerDuty Incident Response
Documentation, After an Incident and Postmortem Process pages). For a recurring
payment batch, "stop the bleeding" concretely means: pause the BullMQ queue or the
cron trigger so it does not keep re-attempting and compounding double-charges or
retries against the provider, communicate status, and only then start the detailed
trace-by-trace investigation.

### 1.2 Establish the timeline and blast radius before hypothesizing

Before forming a root-cause hypothesis, an investigator needs three numbers: when
the failures started, when (if ever) they stopped, and how many records/customers
are affected. Google's SRE Workbook frames incident response around exactly this
kind of factual reconstruction, and its companion postmortem chapter stresses
building an accurate, timestamped timeline as the backbone of any incident
document (Google SRE Workbook, Postmortem Culture: Learning from Failure, and
Incident Response chapters, sre.google/workbook/). PagerDuty's postmortem template
similarly requires a "Timeline" section with UTC timestamps and an "Impact" section
that quantifies "severity duration, SLA breaches, dropped events, affected
accounts/users, and support tickets" (PagerDuty Incident Response Documentation,
Postmortem Template). Applied to a recurring payment batch, this means answering,
with data, not guesses:

- First failed execution timestamp and last failed execution timestamp (from
  MongoDB, see Section 3, or from Loki).
- Total count of failed executions vs. total scheduled in the batch, and whether
  failures are clustered on one operator/provider/payment method or spread evenly.
- Whether the failure rate is 100% (total outage of a path) or partial (some
  executions of the same batch succeeded), because a partial failure rate points
  at a specific segment (an operator, a card BIN, a currency, a queue worker) while
  a 100% failure rate over a fixed window points at a single upstream event.

### 1.3 Correlate "what changed" with the failure window

Once the failure window is fixed, the next step is to line it up against every
change that could plausibly have caused it: deploys, config/feature-flag flips,
schema or index migrations, and third-party provider changes or status-page
incidents. The SRE Book's troubleshooting chapter explicitly lists "examining
recent changes" as one of its core diagnostic techniques, on the reasoning that
most production regressions are correlated with something that changed near the
failure boundary (Google SRE Book, Effective Troubleshooting). The Atlassian
Incident Management Handbook's postmortem guidance likewise asks teams to record
contributing factors and the specific trigger event as distinct fields, precisely
because "what triggered it" and "what made the system vulnerable to it" are often
different questions (Atlassian, The Incident Management Handbook,
atlassian.com/incident-management/handbook).

### 1.4 Hypothesis-driven narrowing, not exploratory wandering

Both the SRE Book and Honeycomb's observability material converge on the same
discipline: state a falsifiable hypothesis, then look for the one piece of data
that would confirm or rule it out, rather than opening dashboards at random. The
SRE Book calls this out directly in its "Test and Treat" step, which asks for
"mutually exclusive alternatives" tested one at a time with findings documented as
each hypothesis is ruled in or out (Google SRE Book, Effective Troubleshooting).
Honeycomb's Core Analysis Loop formalizes the same idea as four repeatable steps,
Define, Visualize, Investigate, Evaluate: verify a notable change is actually
happening, slice the data across dimensions (status code, operator, provider,
queue worker) looking for what the failing rows have in common that the succeeding
rows don't, and repeat the loop, narrowing the dimension set, until a small set of
rows or a single causal attribute remains (Honeycomb Docs, Core Analysis Loop,
docs.honeycomb.io/get-started/basics/observability/concepts/core-analysis-loop).
This is a vendor doc, but it is the closest thing the observability industry has to
a canonical statement of hypothesis-driven debugging with high-cardinality
telemetry, and is cited here for that specific technique rather than for product
claims.

### 1.5 Correlate a single failed record across DB, logs, and traces via shared IDs

The mechanism that makes cross-system correlation possible is a shared identifier
(order id / execution id / schedule id) propagated as a trace id or correlation id
through every layer that touches the record. OpenTelemetry's context propagation
model is the standards basis for this: a `traceparent` header (W3C Trace Context
format `version-trace_id-parent_id-trace_flags`) carries the trace id and parent
span id across a service boundary, so that a span created in the BullMQ worker
when it calls the payment provider is a child of the same trace that started when
the cron job or the queue message was first published; SDKs can also inject the
same trace id and span id into structured log records, so a log line and a span
can be joined on that id (OpenTelemetry Docs, Context Propagation,
opentelemetry.io/docs/concepts/context-propagation/). Practically, for a single
failed payment execution, the investigation is: take the execution's `_id` (or its
business order id) from MongoDB, find the log lines that mention it in Loki (it
should be a structured field on every log line for that request, given
`nestjs-cls` / request-context style logging), read off the trace id attached to
that log line, then open the matching trace in Tempo to see the full span tree,
including the exact HTTP call to the payment provider, its duration, and its
response status. Section 2.3 below covers the concrete Grafana mechanics
(derived fields) that make the log-to-trace jump one click instead of a manual
copy-paste.

### 1.6 Distinguishing "our bug" vs. "third-party outage" vs. "data/config issue"

Three questions, using the evidence gathered above, generally separate the three
classes of root cause:

- **Third-party outage or degradation**: the payment-provider HTTP call itself is
  timing out, returning 5xx, or returning a provider-specific decline/error code,
  and this is happening across many different operators/customers/payment methods
  at once, with no corresponding code deploy or config change on our side. Tempo
  traces make this visible directly: filter for the outbound span to the provider
  and look at its status and status code (`{ span.http.status_code >= 500 }`, see
  Section 2.2). If our own service's ingress spans are fine (no 5xx to our
  clients) but the egress span to the provider is failing, this points outward.
- **Our bug**: the failure is reproducible against the request shape itself (a
  malformed payload, a null field, a serialization bug) and correlates with a
  deploy, and the provider is returning a client-error class response (4xx) that
  indicates our request was invalid, or the failure never even reaches the
  provider (an exception thrown before the HTTP call, visible as an error span
  inside our own service with no corresponding downstream span).
- **Data/config issue**: the failure correlates with a specific operator, feature
  flag, or a specific configuration value (e.g., a stale `saleCode` or a wrong
  provider config) rather than with a deploy or an external outage; comparing the
  failed population against the succeeded population from the same time window
  (Section 3.2) is the direct way to surface this, because it isolates the field
  that differs between the two populations.

This three-way split is not itself a named technique in the SRE literature, but it
follows directly from the "what changed and where" investigative discipline in
the SRE Book chapter cited above, applied specifically to a system with an
external dependency.

---

## 2. Practical Grafana Techniques (Loki and Tempo)

### 2.1 LogQL: finding and counting errors in a time window

Loki's query language, LogQL, separates a log-stream selector from a pipeline of
filters and parsers (Grafana Loki Docs, Log Queries,
grafana.com/docs/loki/latest/query/log_queries/). The general pattern for a
recurring-payment incident is: select the service's log stream, filter for the
failure signal, then aggregate.

Filter to error lines for the service in the incident window:

```logql
{service_name="api-bills-reloads"} |= "error" | json
```

Count error log lines per five-minute bucket, grouped by a label such as log
level, to see the failure's start/stop boundary and shape (spike vs. sustained):

```logql
sum(count_over_time({service_name="api-bills-reloads"} |= "error" [5m])) by (level)
```

(pattern adapted from Grafana Loki Docs, Query Examples,
grafana.com/docs/loki/latest/query/query_examples/, which documents
`sum(count_over_time({job="mysql"}[5m])) by (level)` as the canonical
count-by-label idiom).

Group and count by the extracted failure reason (after parsing structured JSON
or logfmt fields out of the line) to see which error dominates the batch:

```logql
sum by (failure_reason) (
  count_over_time(
    {service_name="api-bills-reloads"} |= "recurring execution failed" | json
    [15m]
  )
)
```

This mirrors the label/field-extraction-then-aggregate pattern shown in Loki's
own docs, e.g. filtering on a parsed `status_code` or `duration` field after a
`| json` or `| logfmt` parser stage (Grafana Loki Docs, Query Examples and Metric
Queries, grafana.com/docs/loki/latest/query/metric_queries/). The
`|=` operator is a line-contains filter, `| json` (or `| logfmt`) parses
structured fields out of the line so they become queryable/groupable labels, and
`sum by (...)` is the standard LogQL aggregation-by-label idiom.

Extract a trace id embedded in a log line (useful if a log line was not indexed
with a dedicated `trace_id` label, only interpolated into the message):

```logql
{service_name="api-bills-reloads"} |= "recurring execution failed"
  | regexp "trace_id=(?P<trace_id>[a-f0-9]+)"
  | line_format "{{.trace_id}}"
```

The `regexp` parser with a named capture group, followed by `line_format`, is the
documented pattern for pulling a structured value like a trace id out of a raw
log line (Grafana Loki Docs, Query Examples).

### 2.2 TraceQL: finding error spans and slow/failing provider calls in Tempo

TraceQL lets you query directly on span attributes, span status, resource
attributes, structural relationships between spans, and duration (Grafana Tempo
Docs, Construct a TraceQL Query, and TraceQL Query Examples,
grafana.com/docs/grafana/latest/datasources/tempo/query-editor/traceql-query-examples/).
For a batch of failed recurring payments, the relevant query shapes are:

All spans that Tempo/OpenTelemetry marked as errored:

```traceql
{ status = error }
```

Spans specifically on the outbound HTTP call to the payment provider that
returned a server error:

```traceql
{ span.http.status_code >= 500 }
```

Restricting to the provider's client error range (a strong "our request was bad"
signal, not "provider outage"):

```traceql
{ span.http.status_code >= 400 && span.http.status_code < 500 }
```

Traces from the recurring-execution service whose descendant span (the call into
the payment provider) is itself an error, i.e., a structural/descendant query
that walks from the parent operation down to the failing downstream call:

```traceql
{ resource.service.name = "api-bills-reloads" } >> { status = error }
```

This descendant operator (`>>`) pattern, matching any span at any depth beneath a
parent span, is the documented mechanism for tying a top-level failure (the
recurring execution job) to the specific downstream call that actually failed
(Grafana Tempo Docs, Diagnose Errors with Traces,
grafana.com/docs/tempo/latest/introduction/solutions-with-traces/traces-diagnose-errors/,
and TraceQL Query Examples).

Slow-but-not-erroring provider calls (useful when the "failure" is really a
client-side timeout the service triggers before the provider actually responds):

```traceql
{ span.http.status_code >= 400 } || { duration > 5s }
```

or, scoped to a specific downstream operation name:

```traceql
{ name = "epay.etopup" && duration > 5s }
```

(duration-threshold pattern per Grafana Tempo Docs, TraceQL Query Examples, which
documents `{ duration > 1s }`/`{ duration > 5s }` and scoped attribute queries such
as `{ span.http.url = "/api/checkout" && duration > 2s }`).

Once a suspicious trace id is identified (from Loki, from Mongo, or from a support
ticket's order id mapped to a trace id in a log line), pull up that exact trace by
id in the Tempo panel to see the full span waterfall: cron trigger / queue
consumer span, our HTTP handler span, the outbound provider call span with its
status code and latency, and any child spans (DB writes, retries) underneath it.
Grafana's own guidance on diagnosing errors with traces recommends this
narrow-then-verify order, first a broad `status = error` or status-code query to
find the population of bad traces, then drilling into individual traces to
confirm the failing span and its context (Grafana Tempo Docs, Diagnose Errors with
Traces).

### 2.3 Log-to-trace correlation: derived fields and context propagation

The mechanical link between a Loki log line and a Tempo trace is configured on
the Loki data source in Grafana as a "derived field": a regex is applied to each
log line to extract a value (typically a trace id emitted by the OpenTelemetry
SDK into the structured log record), and that extracted value is turned into an
internal link that opens the matching trace in the configured Tempo data source.
Concretely, the derived field is configured with a regex such as
`traceID=(\w+)` (or matching whatever field name the service's logger uses, e.g.
`trace_id`), the field's type set to "Regex in log line," an internal link toggled
on and pointed at the Tempo data source, and a URL/query template of
`${__value.raw}` so the captured value becomes the trace id used to open Tempo
(Grafana Docs, Configure the Loki Data Source, "Derived fields,"
grafana.com/docs/grafana/latest/datasources/loki/configure/). This only works
because the trace id present in the log line is the same trace id OpenTelemetry
propagated through the call, which is what makes "click the log line, land on the
exact trace" possible rather than a manual, ID-based cross-reference; the
propagation mechanism itself (the W3C `traceparent` header carrying trace id and
parent span id across the HTTP hop from our service to the queue worker and on to
the provider call) is defined in OpenTelemetry's context-propagation model, and
the same SDKs that propagate the header are what inject the trace id into the
log records that Loki later indexes (OpenTelemetry Docs, Context Propagation,
opentelemetry.io/docs/concepts/context-propagation/).

---

## 3. Practical Read-Only MongoDB Forensic Queries

All of the below are read-only aggregation pipelines (`aggregate`, no `update`/
`delete` stages), appropriate for a production replica with read-only access, run
via `mongosh` or Compass's aggregation builder.

### 3.1 Aggregate failed executions by failure reason, operator, and time bucket

Group failed executions by their recorded failure reason and operator, counted,
using `$match` to scope to the incident window and `$group`/`$sort` to summarize,
the standard filter-then-group-then-sort pipeline shape documented across
MongoDB's aggregation pipeline stage reference (MongoDB Docs, Aggregation
Pipeline, mongodb.com/docs/manual/core/aggregation-pipeline/, and $group,
mongodb.com/docs/manual/reference/operator/aggregation/group/):

```javascript
db.recurringExecutions.aggregate([
  {
    $match: {
      status: "failed",
      createdAt: { $gte: ISODate("2026-09-20T00:00:00Z"), $lt: ISODate("2026-09-21T00:00:00Z") }
    }
  },
  {
    $group: {
      _id: { reason: "$failureReason", operatorId: "$operatorId" },
      count: { $sum: 1 },
      firstFailedAt: { $min: "$createdAt" },
      lastFailedAt: { $max: "$createdAt" }
    }
  },
  { $sort: { count: -1 } }
])
```

A time-bucketed version, grouping failures into hourly buckets to see the shape
of the incident (a step function pointing at a deploy/config change, vs. a spike
and recovery pointing at a transient provider blip), uses `$dateTrunc`
(equivalently `$bucketAuto`/`$bucket` for numeric or date ranges, per MongoDB
Docs, $bucket and $bucketAuto,
mongodb.com/docs/manual/reference/operator/aggregation/bucket/ and
.../bucketAuto/):

```javascript
db.recurringExecutions.aggregate([
  { $match: { status: "failed" } },
  {
    $group: {
      _id: { $dateTrunc: { date: "$createdAt", unit: "hour" } },
      count: { $sum: 1 }
    }
  },
  { $sort: { _id: 1 } }
])
```

`$sortByCount` is a documented shorthand for the common "group by one field and
sort descending by count" pipeline shape, useful for a quick top-N failure-reason
scan (MongoDB Docs, $sortByCount,
mongodb.com/docs/manual/reference/operator/aggregation/sortByCount/):

```javascript
db.recurringExecutions.aggregate([
  { $match: { status: "failed", createdAt: { $gte: ISODate("2026-09-20T00:00:00Z") } } },
  { $sortByCount: "$failureReason" }
])
```

### 3.2 Compare the failed population against the succeeded population

The `$facet` stage runs multiple independent sub-pipelines over the same input
documents in a single aggregation call, which is the direct way to put a failed
cohort and a succeeded cohort side by side for the same operator and time window
(MongoDB Docs, $facet,
mongodb.com/docs/manual/reference/operator/aggregation/facet/):

```javascript
db.recurringExecutions.aggregate([
  {
    $match: {
      operatorId: ObjectId("..."),
      createdAt: { $gte: ISODate("2026-09-20T00:00:00Z"), $lt: ISODate("2026-09-21T00:00:00Z") }
    }
  },
  {
    $facet: {
      failed: [
        { $match: { status: "failed" } },
        { $group: { _id: "$provider", count: { $sum: 1 } } }
      ],
      succeeded: [
        { $match: { status: "success" } },
        { $group: { _id: "$provider", count: { $sum: 1 } } }
      ]
    }
  }
])
```

If failures cluster on one `provider` value or one `paymentMethod` value while the
succeeded population that same hour does not, that field is a strong candidate
for the differentiating cause (a specific provider integration, a specific card
type, a specific operator config) rather than a blanket outage.

### 3.3 Inspect a document's timeline via createdAt/updatedAt deltas

For a single suspect execution, compare `createdAt` and `updatedAt` (and any
retry-count or attempt-timestamp fields the schema tracks) to see how long the
document sat in each state, and whether it was retried:

```javascript
db.recurringExecutions.aggregate([
  { $match: { _id: ObjectId("...") } },
  {
    $project: {
      status: 1,
      createdAt: 1,
      updatedAt: 1,
      ageMs: { $subtract: ["$updatedAt", "$createdAt"] }
    }
  }
])
```

Run across the whole failed cohort to see whether failures resolved quickly
(a queue retry succeeding) or hung (stuck waiting on a provider call that never
returned), which is exactly the kind of "before vs after" comparison the
aggregation pipeline's `$project`/arithmetic operators are built for (MongoDB
Docs, Aggregation Pipeline, mongodb.com/docs/manual/core/aggregation-pipeline/).

### 3.4 Extract creation time from an ObjectId when a document lacks an explicit timestamp field

Every MongoDB `ObjectId` embeds a 4-byte Unix timestamp for its creation time in
its first four bytes, and the `getTimestamp()` method extracts it as a `Date`,
which is useful for older collections or documents that predate an explicit
`createdAt` field (MongoDB Docs, ObjectId.getTimestamp(),
mongodb.com/docs/manual/reference/method/ObjectId.getTimestamp/):

```javascript
ObjectId("507c7f79bcf86cd7994f6c0e").getTimestamp()
// ISODate("2012-10-15T21:26:17Z")
```

Applied across a collection to reconstruct a creation timeline without a stored
field:

```javascript
db.legacyScheduleQueue.aggregate([
  { $match: { status: "failed" } },
  {
    $project: {
      status: 1,
      createdFromId: { $toDate: "$_id" }
    }
  },
  { $sort: { createdFromId: 1 } }
])
```

(`$toDate` applied to an `ObjectId` field performs the same timestamp extraction
inside an aggregation pipeline, which is the aggregation-stage equivalent of
calling `.getTimestamp()` on a single document in the shell.)

---

## 4. Root-Cause Documentation

### 4.1 The 5 Whys

The 5 Whys is a root-cause technique that originated at Toyota (attributed to
Sakichi Toyoda and formalized in the Toyota Production System) as a way to keep
asking "why did that happen" until the causal chain reaches a systemic,
fixable cause rather than stopping at a superficial symptom (Toyota Production
System origin, widely documented; see also Atlassian's incident-management
material on the technique, atlassian.com/incident-management/postmortem/5-whys).
Two disciplines make it useful rather than a rote exercise: it is not literally
always five iterations, five is shorthand for "keep going until you hit a process
or system gap," and it must never terminate on a person or a team as the
answer, "human error" or "engineer X missed it" is treated as an incomplete
answer that has to be pushed one level further into the process or safeguard
that allowed the error to matter. Applied to a recurring-payment batch failure,
a 5-Whys chain typically looks like: the batch failed, because the provider
call returned a timeout, because the provider's certificate was near expiry and
the connection was intermittently reset, because there is no automated
certificate-expiry check on this integration, because that integration was
added without a maintenance runbook, which is the systemic gap that becomes the
action item.

### 4.2 Blameless postmortem structure

Both PagerDuty and Google converge on the same "blameless" framing: postmortems
should assume everyone acted with the best information they had at the time and
should hunt for the systemic gap that let a mistake become an incident, rather
than assigning individual blame. PagerDuty states this directly: "If someone
deployed a change that broke things, it's not their fault, it's the
organization's fault for having a system that allowed them to deploy a breaking
change," on the reasoning that public blame just teaches people to hide mistakes
next time instead of reporting them (PagerDuty Incident Response Documentation,
Effective Postmortems, response.pagerduty.com/after/effective_post_mortems/).
Google's SRE Book states the same principle as a tenet of SRE culture, and its
companion Workbook chapter lists concrete, objective triggers for when a
postmortem is mandatory: user-visible downtime or degradation past a threshold,
any data loss, on-call intervention such as a manual rollback or traffic
reroute, resolution time above a threshold, or a monitoring gap that let the
issue go undetected until manual discovery, plus a standing rule that "any
stakeholder may request a postmortem for an event" (Google SRE Book/Workbook,
Postmortem Culture, sre.google/sre-book/postmortem-culture/ and
sre.google/workbook/postmortem-culture/).

The concrete section list, synthesized from PagerDuty's postmortem template and
the Atlassian Incident Management Handbook's postmortem guidance (PagerDuty
Incident Response Documentation, Postmortem Template,
response.pagerduty.com/after/post_mortem_template/; Atlassian, The Incident
Management Handbook, atlassian.com/incident-management/handbook and
atlassian.com/incident-management/handbook/postmortems), is:

- **Summary/Overview**: one or two sentences stating what happened, its impact,
  and the contributing factors, written so a reader who was not in the incident
  channel understands the shape of it immediately.
- **Impact**: quantified, not qualitative, the count of failed executions,
  affected customers/operators, duration of the degradation, any SLA breach, and
  any support-ticket volume.
- **Timeline**: a chronological, timestamped (UTC) sequence of events from first
  anomaly through detection, escalation, mitigation, and resolution, each entry
  ideally linked to the evidence (a dashboard panel, a log query, a deploy) that
  supports it.
- **Root cause**: the systemic cause identified via the investigation (Section 1)
  and the 5 Whys (Section 4.1), stated as a description of what was true about
  the system, not who did what.
- **Trigger**: the specific event that set the incident off (a deploy, a config
  change, a provider-side change) as distinct from the root cause, which is the
  latent condition the trigger exposed.
- **Detection**: how the incident was found, an alert, a customer report, manual
  discovery, and how long that took, since a slow detection is itself an action
  item.
- **Resolution/Mitigation**: what stopped the bleeding (Section 1.1) and what, if
  different, is the permanent fix.
- **Action items**: concrete, owned, ticketed follow-ups split roughly into
  "prevent recurrence" and "detect/mitigate faster next time," which PagerDuty's
  template ties to tracked tickets tagged with the incident's date and severity.
- **What went well / what didn't** (PagerDuty's template calls this "How'd We
  Do?"): a short, blameless retrospective on the response itself, separate from
  the technical root cause.

### 4.3 Writing an incident note for a non-technical stakeholder

PagerDuty's guidance on effective postmortems, while aimed at the full technical
document, gives two directly relevant instructions for adapting it to a
non-technical reader: define jargon and acronyms rather than assuming familiarity,
and be careful with severity language, do not call something an "outage" unless
it truly was comprehensive unavailability, because overstating or understating
impact both erode trust (PagerDuty Incident Response Documentation, Effective
Postmortems, response.pagerduty.com/after/effective_post_mortems/). Combined
with the postmortem structure above, a short incident note for a stakeholder
(referred to here generically, following the task's naming, as Louis) should
keep:

- **What happened and who was affected**, in plain business terms: "recurring
  bill payments for N customers on operator X failed to process between HH:MM
  and HH:MM," not "the BullMQ consumer threw an unhandled exception on the EPay
  etopup call."
- **Customer/business impact**, quantified: how many payments failed, whether
  customers were charged incorrectly, whether they need to be notified, and
  whether there is a refund or retry obligation.
- **What was done**, at the level of "we paused the affected job and reprocessed
  it" rather than the specific queue/BullMQ mechanics.
- **Current status**: resolved, mitigated, or still monitoring, and whether
  affected customers are being contacted.
- **What is being done to prevent recurrence**, one or two action items in
  outcome terms ("we are adding an automated check for X"), not implementation
  detail.

What to omit: stack traces, specific query language, internal service/queue
names, code-level root cause detail (the exact exception or provider error
code), and anything that reads as assigning blame to a specific engineer or team,
consistent with the blameless framing above. The technical timeline and the
exact LogQL/TraceQL/Mongo queries used to find the cause belong in the full
engineering postmortem, linked for anyone who wants to go deeper, not inline in
the stakeholder note.

---

## 5. Step-by-Step Checklist for a Mid-Level Engineer

For a batch of failed recurring/scheduled payment executions in api-bills-reloads
(NestJS + Mongoose + BullMQ/Redis + third-party HTTP provider, Grafana Loki +
Tempo, read-only Mongo access):

1. **Confirm and stabilize.** Check whether the queue/cron is still actively
   producing new failures. If it is retrying into a known-bad state (e.g.
   hammering a down provider), coordinate pausing the queue/cron before digging
   further; stabilizing comes before full diagnosis (SRE Book, Effective
   Troubleshooting).

2. **Establish blast radius in Mongo.** Run the `$match`/`$group` aggregation
   (Section 3.1) over the incident window to get: total failed count, distinct
   operators/providers affected, first and last failure timestamp, and the
   distribution of `failureReason` values. This tells you if it's one operator or
   all of them, one provider or all, a spike or a plateau.

3. **Check what changed.** Cross-reference the failure start time against recent
   deploys, config/feature-flag changes, and the payment provider's status page
   or known incidents, per the SRE Book's "examine recent changes" guidance.

4. **Pull the failing time window in Loki.** Use a LogQL query (Section 2.1)
   scoped to the service and the failure window, grouped by error message /
   failure reason, to see if the errors are homogeneous (one message dominating)
   or a mix (multiple independent causes).

5. **Pick one representative failed execution and follow its ID everywhere.**
   Take its `_id`/order id from Mongo, find its log lines in Loki, click the
   derived-field trace link (or copy the trace id) to open the trace in Tempo.

6. **Read the trace.** Identify the exact span that failed: is it the outbound
   call to the payment provider (Section 2.2, `status = error` or
   `span.http.status_code >= 500`), or a failure inside our own service before
   the call was even made. This is the single strongest signal for "our bug" vs.
   "third-party outage" (Section 1.6).

7. **Widen from one trace to the population.** Run the equivalent TraceQL query
   without the single trace id filter, over the incident window, to see how many
   traces show the same failing span shape, confirming the single example
   generalizes.

8. **Compare failed vs succeeded in Mongo.** Use `$facet` (Section 3.2) for the
   same operator/time window to see what field differs between the two
   populations, provider, payment method, config value, confirming or refuting
   the hypothesis from steps 6-7.

9. **Decide our bug / third-party / data-config**, using the trace evidence
   (step 6), the change correlation (step 3), and the population comparison
   (step 8) together (Section 1.6).

10. **Write the 5 Whys** from the confirmed proximate cause down to the systemic
    gap (Section 4.1), and draft the postmortem using the structure in Section
    4.2: summary, impact, timeline, root cause, trigger, detection, mitigation,
    action items.

11. **Draft the stakeholder note separately**, following Section 4.3: plain-language
    impact and status, no internal implementation detail, action items in outcome
    terms.

12. **File action items as tickets**, split between "prevent recurrence" and
    "detect/mitigate faster next time," each with an owner, consistent with
    PagerDuty's and Atlassian's postmortem guidance (Sections 4.2).

---

## Sources

### Investigation methodology, incident response, postmortems
- Google SRE Book, Effective Troubleshooting: https://sre.google/sre-book/effective-troubleshooting/
- Google SRE Book, Postmortem Culture: Learning from Failure: https://sre.google/sre-book/postmortem-culture/
- Google SRE Workbook, Postmortem Culture: https://sre.google/workbook/postmortem-culture/
- Google SRE Workbook, Incident Response: https://sre.google/workbook/incident-response/
- Google SRE, Book Table of Contents: https://sre.google/sre-book/table-of-contents/
- PagerDuty Incident Response Documentation, home: https://response.pagerduty.com/
- PagerDuty Incident Response Documentation, After an Incident: https://response.pagerduty.com/after/after_an_incident/
- PagerDuty Incident Response Documentation, Postmortem Process: https://response.pagerduty.com/after/post_mortem_process/
- PagerDuty Incident Response Documentation, Postmortem Template: https://response.pagerduty.com/after/post_mortem_template/
- PagerDuty Incident Response Documentation, Effective Postmortems: https://response.pagerduty.com/after/effective_post_mortems/
- PagerDuty Incident Response Documentation, Anti-Patterns: https://response.pagerduty.com/resources/anti_patterns/
- Atlassian, The Incident Management Handbook: https://www.atlassian.com/incident-management/handbook
- Atlassian, Postmortems: Enhance Incident Management Processes: https://www.atlassian.com/incident-management/handbook/postmortems
- Atlassian, A Guide to the Incident Postmortem Process (templates): https://www.atlassian.com/incident-management/postmortem/templates
- Atlassian, How to run a blameless postmortem: https://www.atlassian.com/incident-management/postmortem/blameless
- Atlassian, The power of 5 Whys: analysis and defense: https://www.atlassian.com/incident-management/postmortem/5-whys
- Atlassian, The importance of an incident postmortem process: https://www.atlassian.com/incident-management/postmortem

### 5 Whys origin (non-authoritative context corroboration; used only for the Toyota/Toyoda origin claim, already corroborated by Atlassian above)
- FlowFuse Blog, 5 Whys Root Cause Analysis (vendor blog, flagged as non-authoritative, used only as a secondary cross-check on the Toyota-origin fact): https://flowfuse.com/blog/2025/12/five-whys-root-cause-analysis-definition-examples/

### Observability methodology (vendor material, explicitly flagged where used)
- Honeycomb Docs, Core Analysis Loop (vendor documentation, cited specifically for its Define/Visualize/Investigate/Evaluate debugging loop, not for product claims): https://docs.honeycomb.io/get-started/basics/observability/concepts/core-analysis-loop
- Honeycomb Blog, Debugging with the Core Analysis Loop (vendor blog, supplementary): https://www.honeycomb.io/blog/debugging-with-the-core-analysis-loop-and-what-to-build-vs-buy

### Grafana Loki (LogQL)
- Grafana Loki Docs, Query Loki: https://grafana.com/docs/loki/latest/query/
- Grafana Loki Docs, Log Queries: https://grafana.com/docs/loki/latest/query/log_queries/
- Grafana Loki Docs, Metric Queries: https://grafana.com/docs/loki/latest/query/metric_queries/
- Grafana Loki Docs, Query Examples: https://grafana.com/docs/loki/latest/query/query_examples/
- Grafana Loki Docs, Troubleshoot Query Queries: https://grafana.com/docs/loki/latest/query/troubleshoot-query/
- Grafana Docs, Configure the Loki Data Source (Derived Fields): https://grafana.com/docs/grafana/latest/datasources/loki/configure/
- Grafana Docs, Loki Data Source Query Editor: https://grafana.com/docs/grafana/latest/datasources/loki/query-editor/

### Grafana Tempo (TraceQL) and OpenTelemetry
- Grafana Tempo Docs, Construct a TraceQL Query: https://grafana.com/docs/tempo/latest/traceql/construct-traceql-queries/
- Grafana Tempo Docs, Diagnose Errors with Traces: https://grafana.com/docs/tempo/latest/introduction/solutions-with-traces/traces-diagnose-errors/
- Grafana Tempo Docs, Tune TraceQL Query Performance: https://grafana.com/docs/tempo/latest/traceql/tune-traceql-queries/
- Grafana Docs, TraceQL Query Examples: https://grafana.com/docs/grafana/latest/datasources/tempo/query-editor/traceql-query-examples/
- Grafana Docs, Query Tracing Data (Tempo data source): https://grafana.com/docs/grafana/latest/datasources/tempo/query-editor/
- OpenTelemetry Docs, Context Propagation: https://opentelemetry.io/docs/concepts/context-propagation/

### MongoDB
- MongoDB Docs, Aggregation Pipeline: https://www.mongodb.com/docs/manual/core/aggregation-pipeline/
- MongoDB Docs, $facet (aggregation): https://www.mongodb.com/docs/manual/reference/operator/aggregation/facet/
- MongoDB Docs, $group (aggregation): https://www.mongodb.com/docs/manual/reference/operator/aggregation/group/
- MongoDB Docs, $sortByCount (aggregation): https://www.mongodb.com/docs/manual/reference/operator/aggregation/sortByCount/
- MongoDB Docs, $bucket (aggregation): https://www.mongodb.com/docs/manual/reference/operator/aggregation/bucket/
- MongoDB Docs, $bucketAuto (aggregation): https://www.mongodb.com/docs/manual/reference/operator/aggregation/bucketAuto/
- MongoDB Docs, ObjectId.getTimestamp(): https://www.mongodb.com/docs/manual/reference/method/ObjectId.getTimestamp/
