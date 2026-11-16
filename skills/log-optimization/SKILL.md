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

Goal of every run: logs that are (1) free of secrets and PII, (2) free of repeated lines
within one flow, and so smaller and cheaper, (3) structured, levelled and correlated, with
before/after evidence a reviewer can check. One thing outranks volume: an engineer on call
must still be able to trace a request from the logs after the change.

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
- **Tracing beats volume.** Cut a line or a field only when the same data is on another line
  of the same flow. Request and response bodies stay (masked): reviewers use them to debug.
  The first api-checkout PR dropped them and merged lines, and review sent it back (see
  "Review outcomes" in `references/setel-fleet.md`).
- **Existing log contracts stay unless the reviewer agrees to change them.** That means the
  `msg` names dashboards may key on (`LOG_REQUEST`, `LOG_RESPONSE_BODY`), when a line is
  written (the request line before handling), and its level. Propose such changes as
  questions in the plan; do not ship them as part of the fix.
- **Show the reviewer the plan before the code.** A one-page list of "lines removed, lines
  kept, names changed, levels changed" costs minutes; a rejected interceptor rewrite cost a
  revert.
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
3. From the level split, write down which levels actually reach Grafana. If level 40 (warn)
   has no lines for a service that logs at warn, treat warn as "pod only" and never move a
   line there.
4. Map the 2 or 3 busiest flows (for example one checkout request end to end): list every
   line the flow writes, in order, with its `msg`, level and what data it carries. Mark the
   repeats: the same body on two lines, "with params" plus "response" pairs, log-and-rethrow
   chains. These repeats are the volume target. A line whose data appears nowhere else stays.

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
| a | HTTP interceptor / exception filter: keep the existing request line (written before handling) and response line, with their `msg` names, bodies and headers. Make them safe through the masking in (d) and add the correlation id in (e). Only remove data that is repeated inside the same line pair, and only with the reviewer's OK. Where a repo has no request logging at all, add it in the same two-line shape. | The request line is the only trace of a request whose pod dies mid-flight, and dashboards key on the names. The leak (every header on every request) is closed by masking, not by deleting. | `log-conventions.md`, `pino-recipes.md` |
| b | Secret call sites: signatures, checksums, tokens, OTP/OTAC, auth responses, webhook headers. Log `signatureValid: true/false`, never the value. | A single site can leak a live credential. | `pii-and-secrets.md` |
| c | Outbound clients: one line per call at completion (target, operation, status, duration, ids, masked payload) instead of a "with params" line plus a "response" line; errors through a sanitizer that keeps `message`, `code`, `status`, method and path. Auth and token responses are never logged. | This pair is the most common repeat in a flow, and pino's default `err` serializer copies axios `config.headers` and `config.data`. Accepted in the api-checkout review. | `pino-recipes.md` |
| d | Masking: a key scrubber in `formatters.log` that works at any depth and for any key spelling, with its keys derived from the sensitive-key section the repo already has in config (pino `redact.paths`). Add missing keys there; never a second list in code or a new config key. Add a test with a sink. | Because bodies and headers stay, this is what keeps them safe, and it catches what call-site review missed. | `pino-recipes.md` |
| e | Correlation: a pino `mixin` that adds the request or correlation id (and trace ids if OTel is on) to every line. Check the middleware order first: the context middleware must be registered before the one that sets the id, or the id is silently dropped. | Lets you drop the "log the whole request to find it later" habit. | `pino-recipes.md` |
| f | Messages and levels: new lines get a static dot-namespaced `msg` with data in fields. Existing fixed names stay. Free-text or interpolated names (`Call X with params`) may become fixed names, listed for the reviewer. Levels follow the policy below. | Makes `topk by (msg)` and alerts meaningful without breaking what already works. | `log-conventions.md` |
| g | Prod level to `info` in config or gitops. | Removes debug and trace volume outright, but only after a to e, because debug lines may hold the payloads you just moved there. | `setel-fleet.md` |

Level policy (from the OTel exceptions-in-logs semconv, adapted):

- `error`: unhandled or 5xx, a provider or dependency failure the app could not absorb.
- `warn`: expected and handled failure (4xx from a dependency, retries exhausted). Log
  once per operation, not once per retry.
- `info`: business state transitions and one summary per inbound request or job.
- `debug`: payloads, intermediate steps. Off in prod.
- Client errors (validation 400s) are `info` or `warn`, never `error`, or they drown alerts.

This policy is for new lines. Changing the level of an existing line is a contract change:
it can hide the line (warn may not reach Grafana, see step 0.3) or stop a New Relic error
report. In the Setel fleet keep each existing site at its current level unless the reviewer
agrees and the level-reach check passed. api-checkout ended with no warn lines at all.

### 3. Verify

1. Re-run `redact-probe.js`: every key the repo can emit must be `ok` at the depths it uses
   (state which depths you accept and why).
2. Unit test: build the logger with the production options and a sink, log a fixture with
   one key per denylist class at depth 0 and 3, assert no sentinel appears. Include a
   request-line fixture with `authorization`, `cookie` and API-key headers and assert they
   come out masked, since the headers stay on that line.
3. Run the repo's test suite and type check. Fix only what your change broke.
4. Re-run `scan-logs.sh` and diff it against `audit.md`: sections 4a to 4f should shrink.
5. Re-walk the flows mapped in step 0.4 against the new code: every flow still has its
   request line, its response or error line, and each outbound call, and nothing needed to
   trace it is gone.
6. After deploy (or in staging), re-run the baseline Loki queries for the same window size.

### 4. Evidence for the ticket and PR

Report one row per acceptance criterion: criterion, change made (`file:line`), proof
(probe output, test name, scan diff, Loki before/after numbers), residual risk. List what
you deliberately left alone (scripts, crons, a library you could not upgrade) so the
reviewer sees the gap.

The ticket comment is for the lead: benefits only, before versus after, in plain words. No
file names, no list of what was edited (that belongs in the PR). Write it as a table and
put a Grafana Explore link next to each "before" number (count-only queries on a fixed time window; format in
`references/loki-queries.md`). Before deploy, "after" is what the code does, and say so;
replace it with measured numbers once the branch is deployed. Never claim a saving the
final code no longer makes: recheck every number after each review round.

## Gotchas

- **Alerts and dashboards key on message strings.** Default: do not rename an existing
  `msg`. Dashboards built in the Grafana UI are not in gitops, so a clean search there does
  not prove a name is unused. If a rename is still wanted, ask the reviewer first.
- **Merging "request" and "response" into one completion line loses the request** when the
  pod is killed or the handler hangs. Keep the line written before handling.
- **A level nobody ships is a deleted log.** Check that a level reaches Grafana before
  moving lines to it.
- **Wrapper levels can have side effects.** In api-checkout `errorLog` also reports to New
  Relic and `warnLog` does not, so a level change also changes what New Relic sees.
- **Deriving scrubber keys from `redact.paths` widens generic keys** (`name` becomes masked
  at every depth). Flag them; see `pino-recipes.md` section 3.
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
  the HTTP request lifecycle.
- `references/loki-queries.md`: baseline and after queries, the level-reach check, evidence
  links for the ticket, cardinality cautions.
- `references/setel-fleet.md`: per-repo inventory, copy-pasted patterns, level resolution
  for the BR-760 services, and the review outcomes from api-checkout (read before the next
  service).
- `references/sources/`: the two full research reports with every URL, for citations.
