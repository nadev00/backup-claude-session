# Log conventions

What a good line looks like, and which events earn one. Sources: OWASP Logging Cheat Sheet
and Vocabulary, OTel Logs Data Model, OTel semconv (HTTP, exceptions, events), PCI DSS 10.2.
Detail in `sources/`.

## Message (`msg`)

- A static, dot-namespaced, snake_case event name: `<domain>.<object>.<action>`, for example
  `http.request.completed`, `epay.inquiry.failed`, `recurring.charge.retries_exhausted`.
  OTel event names "MUST NOT contain dynamic values" (semconv events, Development status).
- Ids, amounts, statuses go in fields. A constant `msg` makes `topk by (msg)` meaningful,
  lets Loki pattern detection group lines, and keeps alerts stable.
- Never interpolate (`` `charge ${id} failed` ``): it defeats grouping and bypasses redaction.
- The naming rule is for new lines. Existing fixed names (`LOG_REQUEST`,
  `LOG_RESPONSE_BODY`) stay: dashboards and metrics may key on them, and UI-built dashboards
  cannot be searched from gitops. Rename one only when the reviewer agrees.
- Free-text or interpolated names (`Call ${service} with params`) cannot be keyed on
  reliably, so replacing them with fixed names is fine. List the old and new names for the
  reviewer.

## Standard fields

| Field | When | Note |
|---|---|---|
| `level`, `time`, `msg` | always | pino defaults |
| `correlationId` (or `trace_id`, `span_id`) | every line in a request or job | via `mixin`; OTel JSON key names are `trace_id`, `span_id`, `trace_flags` |
| `service` | always, if Loki labels do not already carry it | static `base` |
| `method`, `route`, `status`, `durationMs` | outbound call lines, new HTTP lines | `route` is the template (`/orders/:id`), not the raw URL. Pick one duration unit and name it in the key. |
| internal ids (`userId`, `orderId`, `operatorId`) | business events | raw internal ids are allowed; see `pii-and-secrets.md` |
| `err` | errors | through the sanitizing serializer |
| `providerCode`, `reason` | failed dependency calls | allowlisted scalars, not the response body |

Keep field names stable across the service. Loki labels stay low-cardinality (app, env,
namespace); ids never become labels.

## Levels

| Level | Use for | Not for |
|---|---|---|
| error | unhandled exceptions, 5xx, dependency failure the app could not absorb, data integrity problems | client validation errors, expected business rejections |
| warn | handled failures: dependency 4xx, retries exhausted (once), fallback taken, near-limit | every retry attempt |
| info | one summary per inbound request or job, business state transitions (created, paid, failed with reason), startup and shutdown | payloads, loop iterations, "entering function" |
| debug | payloads, intermediate values, per-retry detail | anything needed in prod to explain an incident |
| trace | almost never | |

OTel guidance: handled and expected failures are WARN, logged once rather than per retry;
client cancellations are DEBUG; FATAL only when the process ends. OTel does not prescribe
levels per HTTP status; the 4xx warn and 5xx error split is a convention.

The table is for new lines. Do not move an existing line to another level without the
reviewer's OK and proof that the target level reaches Grafana (level split query in
`loki-queries.md`). In the api-checkout review, warn was reported as staying on the pod, so
every line went back to the level it had before.

## Which events to log (OWASP, PCI 10.2)

Must have: input validation failures, authentication and authorization failures, session
or token failures, application errors, dependency and connectivity failures, configuration
changes, startup and shutdown, admin actions, sensitive data access (ids only), suspicious
business sequences (out-of-order, over-limit). For payments: every state transition with
ids and the provider result code, never card or account details.

Usually noise: the same payload logged on two lines of one flow, "start"/"end" pairs around
every method, health checks, per-item logs in batch loops (log one summary with counts).

Not noise: request and response bodies on the request and response lines, and the payload on
the one line per outbound call. Engineers trace incidents with them. Keep them and mask them.

## HTTP request lifecycle

- Two lines per request: one when it arrives, written before the handler runs, and one when
  it completes. Plus at most one error line from the exception filter. The arrival line is
  the only record of a request whose pod is killed or whose handler hangs, so never fold it
  into the completion line.
- In repos that already have `LOG_REQUEST` / `LOG_RESPONSE_BODY`, leave the interceptor file
  as it is: names, timing, bodies and headers. Masking and the correlation id come from the
  logger, so the interceptor needs no edit.
- If the response line repeats the whole request, dropping that copy is a fair proposal, but
  it is the reviewer's call. Do not do it unasked.
- Exclude health, readiness, metrics routes.
- Sensitive headers and body fields are masked by key, at any depth.

## Errors

Log once, at the boundary that decides the outcome. Include `err` (sanitized), the operation,
ids, and the dependency's status or code. Do not log and rethrow at every layer, which
produces several error lines per failure and inflates error-rate alerts.
