---
name: log-optimization
description: >
  Audit and fix application logging in Node.js / NestJS services built on pino (raw pino,
  pino-http or nestjs-pino) that ship JSON logs to Grafana Loki: stop secrets and PII
  leaking into logs, cut log volume and cost, and make lines structured, levelled and
  correlated. Bundles a static audit script and a live redaction leak probe. Use this
  whenever the user mentions log optimization, log cleanup, noisy or chatty logs, log
  volume or Loki/Grafana cost, PII, tokens or card data in logs, redact or redaction,
  masking, log levels in prod, correlation or request ids on log lines, LOG_REQUEST /
  LOG_RESPONSE interceptors, or shares a ticket like "Log Optimization for api-x"
  (the BR-760 epic family), even if they only paste the ticket link.
---

# Log optimization (pino / NestJS / Loki)

Goal of every run: logs that are (1) free of secrets and PII, (2) smaller and cheaper,
(3) structured, levelled and correlated, with before/after evidence a reviewer can check.

The work is per repo. Services in the fleet run pino 6 to 9 and nestjs-pino 1 to 4 with
copy-pasted interceptors, so there is no shared package to fix once. Audit each repo, fix
it in place, prove it.

## Ground rules

- **Read the target repo's CLAUDE.md first** and follow its conventions (no code comments,
  `isNil`, brace and blank-line rules, commit policy). Code in `references/` has no
  comments and braces every block so it is paste-safe, but adapt names to the repo.
- **Redaction is the backstop, not the policy.** The policy is "do not pass the data to the
  logger". pino `redact` only matches exact, case-sensitive paths, one level per `*`, and
  never sees text interpolated into the message. Fix call sites first.
- **Never delete the only evidence of a failure.** Shrink an error log to the fields that
  explain it (status, code, provider response code, ids); do not remove it.
- **Prod observability is read-only.** Loki/Grafana queries are fine; changing dashboards,
  alerts, retention or gitops needs the user's go-ahead.
- Leave scripts, crons and migrations for last: they are not steady-state traffic.

## Workflow

### 0. Scope and baseline

1. Read the ticket's acceptance criteria. The usual three: structured and consistent,
   lower volume, no PII. Each becomes a row in the final evidence table.
2. Capture a Loki baseline before touching code (queries in `references/loki-queries.md`):
   top messages by count and by bytes, level split, lines per minute. If you lack access,
   hand the user the queries to run. Without a baseline, "volume reduced" cannot be proven.

### 1. Audit

```bash
bash ~/.claude/skills/log-optimization/scripts/scan-logs.sh <repo> [<gitops>/<service>/prod] > audit.md
node ~/.claude/skills/log-optimization/scripts/redact-probe.js <repo> [config-key] [NODE_ENV]
```

- `scan-logs.sh` (read-only) prints the logger stack, level sources, call counts, header
  and body dumps, interpolated messages, secret and PII call sites, whole-payload and
  whole-error logs, `console.*`, redact key coverage, and correlation wiring.
  It reads the first line of each call, so counts are a floor.
- `redact-probe.js` loads the repo's own pino and node-config (needs `node_modules`) and
  logs sentinel values for 27 sensitive keys at depths 0 to 4 plus realistic shapes (axios
  error config, nested response data, capitalised keys, interpolated message). Every `LEAK`
  is a fact, not a guess. Default config key is `logger.redact`; pass another if needed.
- **Resolve the effective prod level by hand** through every layer: `config/default.yaml`,
  `config/<env>.yaml`, `custom-environment-variables.yaml` mapping, gitops env literals
  for that environment, and any code fallback (`?? 'debug'`). Unrelated vars such as
  `NEWRELIC_LOGGING_LEVEL` do not count. Write down the source that wins.
- Read every file the scan lists as logger-related, plus the top files by call count.

Turn the output into a findings table ordered by severity: secret, then PII, then volume,
then structure. One row per site with `file:line`, what leaks or costs, and the fix.

### 2. Fix, in ROI order

Do them in this order: each step makes the next one smaller.

| # | Fix | Why first | Reference |
|---|---|---|---|
| a | HTTP interceptor / exception filter: one summary line per request (method, route template, status, duration, ids). No headers, no bodies. If a body field is genuinely needed, an explicit allowlist per route. | Usually the largest share of bytes and the widest leak (every header on every request). | `log-conventions.md`, `pino-recipes.md` |
| b | Secret call sites: signatures, checksums, tokens, OTP/OTAC, auth responses, webhook headers. Log `signatureValid: true/false`, never the value. | A single site can leak a live credential. | `pii-and-secrets.md` |
| c | Outbound clients: success summary at info (target, operation, status, duration, ids), payload at debug only, errors through a sanitizer that keeps `message`, `code`, `status`, method and path. | pino's default `err` serializer copies axios `config.headers` and `config.data`. | `pino-recipes.md` |
| d | Redact backstop: explicit paths for known shapes, wildcards for the top keys, or a key scrubber in `formatters.log`. Add a test with a sink. | Catches what call-site review missed. | `pino-recipes.md` |
| e | Correlation: a pino `mixin` that adds the request or correlation id (and trace ids if OTel is on) to every line. | Lets you drop the "log the whole request to find it later" habit. | `pino-recipes.md` |
| f | Messages and levels: static dot-namespaced `msg`, data in fields, the level policy below. | Makes `topk by (msg)` and alerts meaningful. | `log-conventions.md` |
| g | Prod level to `info` in config or gitops. | Removes debug and trace volume outright, but only after a to e, because debug lines may hold the payloads you just moved there. | `setel-fleet.md` |

Level policy (from the OTel exceptions-in-logs semconv, adapted):

- `error`: unhandled or 5xx, a provider or dependency failure the app could not absorb.
- `warn`: expected and handled failure (4xx from a dependency, retries exhausted). Log
  once per operation, not once per retry.
- `info`: business state transitions and one summary per inbound request or job.
- `debug`: payloads, intermediate steps. Off in prod.
- Client errors (validation 400s) are `info` or `warn`, never `error`, or they drown alerts.

### 3. Verify

1. Re-run `redact-probe.js`: every key the repo can emit must be `ok` at the depths it uses
   (state which depths you accept and why).
2. Unit test: build the logger with the production options and a sink, log a fixture with
   one key per denylist class at depth 0 and 3, assert no sentinel appears. Snapshot the
   top-level keys of the HTTP summary line so header dumps cannot come back.
3. Run the repo's test suite and type check. Fix only what your change broke.
4. Re-run `scan-logs.sh` and diff it against `audit.md`: sections 4a to 4f should shrink.
5. After deploy (or in staging), re-run the baseline Loki queries for the same window size.

### 4. Evidence for the ticket and PR

Report one row per acceptance criterion: criterion, change made (`file:line`), proof
(probe output, test name, scan diff, Loki before/after numbers), residual risk. List what
you deliberately left alone (scripts, crons, a library you could not upgrade) so the
reviewer sees the gap.

## Gotchas

- **Alerts and dashboards key on message strings.** Before renaming a `msg`, search the
  gitops repo and Grafana alert rules for it, and tell the user which alerts must change.
- **A pino major bump changes the redaction engine** (fast-redact in 8/9, slow-redact in
  10.0, `@pinojs/redact` from 10.1). Re-run the probe after any bump.
- **`req.body` in a custom serializer** (`req.body = req.raw.body`) re-enables body logging
  that pino-http disables by default. Remove it, or allowlist.
- **express-http-context 1.x runs on cls-hooked** (last release 2017) and can lose context
  across some async boundaries. A mixin that reads from it can return nothing; test it.
- **Value interpolation** (`` `token ${t}` ``, `'%s'`) bypasses redaction entirely. Move
  values into fields.
- **Stringified JSON in a field** (axios `config.data`, Kafka `message.value` as a string)
  is opaque to redact and to key scrubbers. Parse and allowlist, or drop.
- **Don't trade one leak for another**: never log both a truncated and a hashed form of the
  same PAN; never hash low-entropy ids (phone, MyKad) without a key.
- Collector-side drop or sampling (Alloy `stage.drop`) cuts storage but not the app's CPU
  or the leak, which happened at write time. Fix it in the app.

## References

Read only what the current step needs.

- `references/pii-and-secrets.md`: never-log list, masking rules (PAN, ids, contact data),
  denylist by class, citations (OWASP, PCI DSS, PDPA, CWE).
- `references/pino-recipes.md`: redact semantics with tested results, serializers, axios
  error sanitizer, `formatters.log` scrubber, mixin, pino-http and nestjs-pino v1 to v4
  notes, sink-based tests.
- `references/log-conventions.md`: message naming, standard fields, which events to log,
  the HTTP summary line.
- `references/loki-queries.md`: baseline and after queries, cardinality cautions.
- `references/setel-fleet.md`: per-repo inventory, copy-pasted patterns, level resolution
  for the BR-760 services.
- `references/sources/`: the two full research reports with every URL, for citations.
