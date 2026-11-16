# Setel fleet logging inventory (snapshot 2026-11-10)

Re-run `scripts/scan-logs.sh` before relying on any row: repos move.

Local checkouts under /home/anhpn/Code/setel, read from working trees (api-checkout read from origin/develop).

## Libraries

| repo | pino | nestjs-pino | pino-http | notes |
|---|---|---|---|---|
| api-accounts | - | 3.5.0 | 8.5.0 | winston 3.10 also present |
| api-billings | - | ^1.2.0 | - | |
| api-bills-reloads | ^8.14.1 | ^4.4.0 | ^10.4.0 | strategy layer in src/shared/logger/ |
| api-blacklist | - | 3.4.0 | 8.5.0 | |
| api-budgets | ^8.4.2 | ^3.5.0 | ^8.6.1 | |
| api-checkout | ^8.14.1 | ^3.3.0 | - | raw pino wrapper src/shared/logger.ts |
| api-discounts | - | ^4.0.0 | - | |
| api-emails | ^8.3.1 | - | - | |
| api-grabpay | ^8.4.2 | ^4.6.1 | - | |
| api-ledger | - | ^1.4.0 | - | |
| api-merchants | ^8.1.0 | ^3.2.0 | ^8.1.1 | |
| api-payments | ^9.6.0 | ^3.1.2 | - | |
| api-payments-setel-cron | ^6.14.0 | - | - | |
| api-payment-switch | ^9.6.0 | ^3.1.2 | - | |
| api-receipts | ^8.14.1 | ^3.3.0 | - | |
| api-recurring | ^8.21.0 | ^4.5.0 | ^11.0.0 | |
| api-sub-wallets | - | ^3.1.2 | ^8.3.3 | |
| api-virtual-gift-cards | - | ^4.1.0 | ^8.2.0 | |
| api-wallets | ^8.4.2 | ^1.4.0 | - | |

Conclusion: one shared logger package is not realistic short term; the skill must audit and fix each repo in place.

## Copy-pasted patterns

| pattern | repos |
|---|---|
| `LOG_REQUEST` + `LOG_RESPONSE_BODY` interceptor (full request + full response per call) | billings, bills-reloads, checkout, recurring |
| `getHttpRequestLog` returning `headers: req.headers` and `body: req.body` | billings, bills-reloads, checkout, recurring (merchants has `headers: req.headers` too) |
| pino `redact` config | nearly every repo |
| pino `mixin` (correlation id on every line) | none |
| express-http-context for correlation id | 17 repos |
| AsyncLocalStorage | billings, merchants |
| pino-http `customLogLevel` | none |
| @opentelemetry/instrumentation-pino | none |

## Effective prod log level (BR-760 targets)

| service | source of truth | effective prod level |
|---|---|---|
| api-checkout | gitops prod kustomization `LOGGER_LEVEL="debug"` (x2 deployments) | debug |
| api-bills-reloads | config/default.yaml `level: trace`, no env mapping, no prod override | trace |
| api-recurring | config/default.yaml `level: debug`, env `LOGGER_LEVEL` mapped, not set in gitops prod | debug |
| api-petrol-credit-card | not checked out locally | unknown |

Gotcha: resolve the level through all layers (default.yaml, <env>.yaml, custom-environment-variables mapping, gitops env). A var like `NEWRELIC_LOGGING_LEVEL` is unrelated to the app logger.

## api-checkout specific findings (BR-764)

- Interceptor logs every request twice with full headers, body, and response: src/interceptors/logger.interceptor.ts:27,32
- Exception filter logs full request incl. headers: src/filters/http-exception.filter.ts:34
- Signature, checksum and raw body logged at info: src/interceptors/verifyRequestSignature.interceptor.ts:46-48
- About 20 outbound platform calls log full downstream responses at info: src/modules/platform/**
- Redact list is 1-2 levels deep only, no authorization/cookie/signature/checksum/otacCode/card fields
- correlationId generated (setCorrelationId) but not attached to log lines (no mixin)
- Call sites excluding scripts and migrations: about 55 error, 81 info, 4 debug (143 total, first line only), 1 stray `console.error` (apiMerchant.service.ts:45)
- OTAC code logged (apiOtac.service.ts), connect `getAuthToken` response logged at info, webhook `{body, headers}` logged (webhooks.service.ts:126)
- Two loggers: raw `pino()` in src/shared/logger.ts (most call sites) and nestjs-pino `LoggerModule` with `req.body = req.raw.body` in its serializer

## Review outcomes (BR-764 api-checkout, PR #342, Nov 2026)

Read this before starting the next service. The reviewer accepted the masking, correlation
id and outbound-call work, and sent back everything that changed an existing log contract.

| What the first PR did | Review verdict | Final state |
|---|---|---|
| Merged `LOG_REQUEST` and `LOG_RESPONSE_BODY` into one `http.request.completed` line | Rejected. A pod killed mid-request would leave no request line, and dashboards may key on the two names | `src/interceptors/logger.interceptor.ts` restored to develop, untouched |
| Dropped headers and bodies from the request line | Rejected. Bodies are needed to trace | Kept; the scrubber masks sensitive headers and fields |
| Moved 9 sites to `warn` (4xx in the filter, validation, signature, downstream rejections) | Rejected. Reviewer: warn stays on the pod and does not reach Grafana | Every site back at its old level; no warn lines in the service |
| A second sensitive-key list in code, then a new `logger.sensitiveKeys` config key | Both rejected: "this is already set up in default.yaml, why define it again" | Scrubber keys derived from the existing `logger.redact.paths` in `config/default.yaml`; 34 missing keys added there |
| `httpContext.middleware` moved above `setCorrelationId` in `main.ts` | Questioned ("do middleware logs lose the id?"), accepted after a Loki count (0 of 731 lines had the id) and the list of middlewares that run before it | As built |
| Outbound "Call X with params" plus "Call X response" merged into one `platform.call.completed` / `rejected` / `failed` line with masked payload | Accepted | As built |
| Scrubber at any depth and key spelling, correlation id on every line, no token or OTAC values logged | Accepted | As built |

What the reviewer said the target is: find lines that repeat inside one flow and remove the
repeats. The fear is the opposite outcome, less volume but not enough left to trace.

How the review went, so the next one is shorter:

- Every claim was asked to be proven in Grafana. Have the count query and link ready.
- The lead wanted a ticket comment with benefits only, before versus after, not what was
  edited.
- Branch names: this org does not allow the `chore/` prefix. Use `feat/BR-XXX-...`.

Still open after BR-764:

- "warn does not reach Grafana" is the reviewer's statement, not yet measured. The level
  split query in `loki-queries.md` settles it per service.
- `name` is in `redact.paths`, so it is now masked at every depth in api-checkout. Nobody
  has decided whether to keep that.
- The exception filter's `LOG RESPONSE ERROR` became `http.request.rejected` /
  `http.request.failed`. Same dashboard risk as the interceptor names; ask the reviewer on
  the next service before doing the same.

For api-bills-reloads, api-recurring and api-billings (same copy-pasted interceptor): leave
the interceptor file alone, and spend the effort on masking, the correlation id, outbound
call pairs and repeats found in the flow map.

## redact-probe results (2026-11-10, NODE_ENV=prod)

| repo | result |
|---|---|
| api-checkout | authorization, cookie, token, signature, otacCode, card fields leak at every depth; everything leaks from depth 2; axios `config.headers` leaks |
| api-bills-reloads | only accessToken, accountNo, accountNumber redacted (to depth 3); all other keys leak |

## Gitops paths

Prod env literals live in `gitops/<service>/prod/aws/apse1/kustomization.yaml`. Pass that
directory as the second argument to `scan-logs.sh`.
