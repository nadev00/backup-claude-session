# BR-760 log optimization: tooling, structure and cost research

Scope: pino 8 (some services via nestjs-pino 3/4 + pino-http, some a thin wrapper on raw pino), Node 22, NestJS 10/11, logs shipped to Grafana Loki, some New Relic and OpenTelemetry. Security/PII is covered by another report.

Source policy: official docs, specs and vendor repos only (pinojs org, iamolegga/nestjs-pino README, docs.nestjs.com, opentelemetry.io spec and semantic-conventions repos, Grafana Loki and Alloy docs, Node.js docs). Anything inferred rather than stated by a source is tagged "(inference)". Queries in Q6 are tagged "constructed from documented syntax".

Reference versions observed: pino main branch is 10.4.0; pino 8.x and 9.x use `fast-redact ^3.1.1`; pino 10.0.0 uses `slow-redact`; pino 10.1.0+ uses `@pinojs/redact`. This repo's package.json pins `pino ^8.14.1`, `pino-http ^10.4.0`, `nestjs-pino ^4.4.0`, `express-http-context ^1.2.4`. Features below carry "since vX" where the pino release notes or docs state it.

---

## Q1. Redaction (pino `redact`)

### Path syntax
Source: pino `docs/redaction.md`, `docs/api.md#opt-redact`, fast-redact README.

- Paths follow ECMAScript property lookup, with two extras: a path may start with a bracket, and `*` is a wildcard. Paths are case sensitive.
- Valid examples from the docs: `a.b.c`, `a["b-c"].d`, `["a-b"].c`, `a.b.*`, `a[*].b`. Keys with hyphens or other non-identifier characters need bracket notation. Array indices such as `a[0].b` are supported by fast-redact.
- Wildcard semantics (fast-redact):
  - terminal `a.b.*` redacts every key of `b`; `a.b[*]` redacts every array element of `b`.
  - leading or intermediate `*.c.d` or `a.*.d` matches exactly one level per `*`.
  - There is no recursive wildcard (no `**`). To cover arbitrary depth you must enumerate each depth explicitly.
- Paths are compiled into a function at logger creation (fast-redact uses the `Function` constructor). Paths must never be built from user input, and the path list is init-time only.

```ts
import pino from 'pino';

const logger = pino({
  redact: {
    paths: [
      'req.headers.authorization',
      'req.headers["x-api-key"]',
      'req.headers.cookie',
      'res.headers["set-cookie"]',
      'body.password',
      '*.token',
      'users[*].email',
    ],
    censor: '[Redacted]',
  },
});
```

### remove vs censor
Source: pino `docs/api.md` redact option.

- `redact` is either an array of paths or `{ paths, censor, remove }`.
- `censor`: String, Function or `undefined`. pino default is `'[Redacted]'`. Setting `censor: undefined` removes the key. (fast-redact standalone default is `[REDACTED]`; pino overrides it.)
- `remove: true` removes the key and value from the output entirely. In fast-redact it only works with the `JSON.stringify` serializer.
- Censor function signature: `(value, path) => redactedValue`, synchronous. `path` is an array of path segments, for example `['req', 'headers', 'authorization']`. Async censors are not supported.
- Cost angle: `remove: true` saves bytes on every line, `[Redacted]` keeps the key visible so humans can see the field existed. (inference)

```ts
const logger = pino({
  redact: {
    paths: ['req.headers.authorization', '*.pan'],
    censor: (value: unknown, path: string[]) =>
      path[path.length - 1] === 'pan' && typeof value === 'string'
        ? `****${value.slice(-4)}`
        : '[Redacted]',
  },
});

const stripped = pino({
  redact: { paths: ['req.headers.cookie'], remove: true },
});
```

### Child loggers
`logger.child(bindings, { redact })` overrides the parent's redact config for that child. Passing `[]` removes the inherited redaction (api.md, options under `child`). Added in pino v6.12.0 (release notes, PR #1059).

### Performance
Source: pino `docs/redaction.md` "Overhead" section, fast-redact README benchmarks.

- No wildcards: about 2 percent overhead on top of `JSON.stringify`. A single path is within noise.
- Wildcard redaction is not trivial: pino docs cite about 50 percent overhead for a case with four keys across two objects. fast-redact benchmarks: static paths about 1 percent, intermediate wildcard with 2 keys over 2 objects about 25 percent, 4 keys over 2 objects about 55 percent (about 50 percent more than explicit keys).
- Practical rule: prefer explicit paths over wildcards on hot paths (request logs). Use wildcards only where the key set is unknown. Fewer redact paths and smaller logged objects are the cheapest fix.
- fast-redact mutates the object, serializes, then restores. `@pinojs/redact` (pino 10.1+) is immutable via selective cloning and is reported about 1.3x slower with wildcards on 18KB objects (48us vs 37us) and about 3.5x slower on small objects (its README). Pino 8 (this project) uses fast-redact.

### What redact cannot catch
Redaction is path-based on object keys. By design (inference from the documented mechanism; docs describe only path matching) it cannot:
- see values interpolated into the message string (`logger.info('token ' + token)`, printf `%s %o %j` placeholders), because the message is a plain string;
- match keys at unknown or variable depth, because there is no recursive wildcard;
- match differently named or differently cased keys (paths are case sensitive);
- touch data already stringified into a value (for example a JSON string held in a field).
Redact also runs after serializers have produced their output for matching keys, so redacting `req.headers.*` works, but a serializer that returns a fresh object still has to expose the expected path.

### Version notes
- pino v6.7.0 integrated fast-redact v3 (#917); v6.12.0 added per-child `redact`; pino 8.x and 9.x depend on `fast-redact ^3.1.1`.
- pino 10.0.0 moved to `slow-redact ^0.3.0`; 10.1.0 switched to `@pinojs/redact` and made the censor function types safer (`fix!`, #2307); 10.4.0 depends on `@pinojs/redact ^0.4.0`.
- Upgrading from pino 8 to 10 changes the redaction engine and its performance profile; re-run the redaction tests (Q7) after any bump.

---

## Q2. Serializers, mixin, child loggers, formatters, base, timestamp, levels

Source: pino `docs/api.md`, `docs/child-loggers.md`, `pino-std-serializers` README.

### Serializers
- `serializers` option: map of key to function. Applied to top-level keys of the merging object with an exactly matching name. Default `{ err: pino.stdSerializers.err }`.
- The `err` serializer also applies when an Error is passed as the first argument.
- Child bindings are serialized once at child creation, not per call.
- `pino-std-serializers`:
  - `err` returns `{ type, message, stack, raw (non-enumerable), ...enumerable props }`; cause message and stack are appended to the top-level message and stack. `errWithCause` nests `cause` instead.
  - `req` returns `{ id, method, url, query, params, headers, remoteAddress, remotePort, raw }`. `headers` is ALL headers. `res` returns `{ statusCode, headers, raw }`.
  - Also `nodeReq`, `nodeRes`, `whatwgReq`, `whatwgRes`, `wrapErrorSerializer`, `wrapRequestSerializer`, `wrapResponseSerializer`.
- Cost angle: the default `req`/`res` serializers emit every header on every request. Replacing them with minimal serializers is the single biggest per-line byte saver for HTTP logs. (inference from the documented serializer output)

```ts
import pino from 'pino';

const logger = pino({
  serializers: {
    req: (req) => ({ method: req.method, url: req.url }),
    res: (res) => ({ statusCode: res.statusCode }),
    err: pino.stdSerializers.err,
  },
});
```

### Error logging
- Use `logger.error({ err }, 'message')` or `logger.error(err)`. If you pass only an Error, `msg` defaults to `err.message`.
- `errorKey` option (since v8.4.0) renames the `err` namespace. Keep `err` unless OTel exception mapping demands otherwise (see Q5).

### mixin
- `mixin(mergeObject, levelNumber, logger)` returns a NEW object synchronously, called on every log call, and its output is merged into the line. Default merge: the merging object wins over mixin keys; `mixinMergeStrategy` customizes it.
- Since: mixin v5.14.0; merging object passed v6.8.0; `mixinMergeStrategy` v6.14.0/v7.8.0; level number v7.9.0; logger as third argument v8.14.0.
- Per-call cost: keep the mixin cheap (read from AsyncLocalStorage, no I/O).

```ts
import pino from 'pino';
import { AsyncLocalStorage } from 'node:async_hooks';

const als = new AsyncLocalStorage<{ requestId: string }>();

const logger = pino({
  mixin: () => {
    const store = als.getStore();

    return store ? { requestId: store.requestId } : {};
  },
});
```

### child loggers and bindings
- `logger.child({ component: 'x' })` binds fields once; bindings are serialized at creation. Use for stable context (module, tenant), not per-request data if you cannot afford creating a child per request.
- `formatters.bindings` runs once at creation (since v6.0.0 formatters).

### formatters, base, timestamp, messageKey
- `formatters.level(label, number)`: changes the level shape (default `{ level: 30 }`). Cannot rename or stringify the level in multi-target transport mode (warning added in v10.4.0).
- `formatters.log(obj)`: runs per call (since v8.19.0).
- `base`: default `{ pid, hostname }`; set `base: undefined` to drop them, or provide a small static object such as `{ service: 'api-x', env: 'prod' }`. In Kubernetes pid/hostname usually duplicate infra labels.
- `timestamp`: default epoch milliseconds (`"time":1700000000000`). `false` omits it. A custom function returns a partial JSON string. `pino.stdTimeFunctions` has `epochTime`, `unixTime`, `nullTime`, `isoTime`, `isoTimeNano` (RFC3339 nanoseconds since v9.11.0). Pino docs warn that in-process time formatting hurts performance. Loki assigns its own timestamp from the shipper, so `timestamp: false` is an option when the collector adds one. (inference; weigh against loss of event time on delay.)
- `messageKey` default `msg`. `nestedKey` (since v5.16.0) nests the merging object. `msgPrefix` (since v9.8.0).
- `depthLimit` (default 5) and `edgeLimit` (default 100) only apply to the fallback serializer used after `JSON.stringify` throws.

```ts
const logger = pino({
  base: { service: 'api-bills-reloads', env: process.env.NODE_ENV },
  timestamp: pino.stdTimeFunctions.isoTime,
  formatters: {
    level: (label) => ({ level: label }),
  },
});
```

### Levels
- Values: trace 10, debug 20, info 30, warn 40, error 50, fatal 60, silent Infinity. Default level `info`; the docs say a higher level "reduces load" and that debug/trace are typically for development.
- Runtime change: `logger.level = 'debug'` (minimum threshold); `logger.levelVal`, `logger.isLevelEnabled('debug')` for guarding expensive argument construction. A `level-change` event exists (known bug: it also fires on `child()`).
- Since v6.0.0 extra positional arguments are no longer implicitly concatenated: `log.info('a', 'b')` logs only `a`; use printf placeholders `%s %d %o %O %j`.
- `pino.destination({ dest, sync, minLength })` is sonic-boom; async by default since v8.0.0; call `logger.flush()` before exit where relevant. Do not pass untrusted objects as the merging object (top-level key collisions with `level`, `time`, `msg`).

```ts
if (logger.isLevelEnabled('debug')) {
  logger.debug({ payloadSize: JSON.stringify(payload).length }, 'provider.payload.sized');
}
```

---

## Q3. pino-http and nestjs-pino

Sources: pino-http README, iamolegga/nestjs-pino README (master documents v5; tags 3.5.0 and 4.6.1 compared), package.json peers by tag, docs.nestjs.com middleware and migration guide.

### pino-http options that matter for volume
- `autoLogging: false` or `{ ignore: (req, res) => boolean }`: skip request-completed logs (health checks, metrics probes).
- `customLogLevel(req, res, err)`: returns a level or `'silent'`. Mutually exclusive with `useLevel` (default `info`). README example: 4xx to warn, 5xx or error to error, 3xx silent, otherwise info.
- `customSuccessMessage(req, res)`, `customErrorMessage(req, res, err)`, `customReceivedMessage`: set low-cardinality static messages. `customSuccessObject`, `customErrorObject`, `customReceivedObject`, `customProps(req, res)`: add or shape fields.
- `customAttributeKeys` renames `req`, `res`, `err`, `responseTime`, `reqId`.
- `genReqId(req, res)`: default is an incrementing integer; the README pattern reuses `x-request-id` or `randomUUID()` and echoes it in the response header.
- `quietReqLogger`: `req.log` only carries `reqId` instead of the full `req` object. `quietResLogger`: the completion log contains only `req` data (no duplicate `res` fields).
- `wrapSerializers`: wrap the default serializers with extra shaping. `responseTime` is in milliseconds.
- Defaults: request body logging is off (README notes the security risk and that logging more bytes slows throughput); body appears only if a custom `serializers.req` copies `req.raw.body`.
- Runtime silence: `pinoHttp.logger.level = 'silent'`.

```ts
import { LoggerModule } from 'nestjs-pino';

LoggerModule.forRoot({
  pinoHttp: {
    level: process.env.LOG_LEVEL ?? 'info',
    quietReqLogger: true,
    autoLogging: { ignore: (req) => req.url === '/health' },
    customLogLevel: (req, res, err) => {
      if (err || res.statusCode >= 500) {
        return 'error';
      }
      if (res.statusCode >= 400) {
        return 'warn';
      }
      return 'info';
    },
    customSuccessMessage: () => 'http.request.completed',
    customErrorMessage: () => 'http.request.failed',
    serializers: {
      req: (req) => ({ id: req.id, method: req.method, url: req.url }),
      res: (res) => ({ statusCode: res.statusCode }),
    },
  },
});
```

### nestjs-pino usage
- Register `LoggerModule.forRoot(...)` once in the root module only. Registering it twice duplicates request logs (issue #3074).
- Bootstrap: `NestFactory.create(AppModule, { bufferLogs: true }); app.useLogger(app.get(Logger));`.
- Options: `pinoHttp` (object or `[opts, stream]`), `forRoutes`, `exclude`, `useExisting`, `renameContext`, `assignResponse` (v4+).
- `Logger` from nestjs-pino is the app logger; `new Logger(Ctx)` from `@nestjs/common` is idiomatic in classes; `PinoLogger` with `@InjectPinoLogger(ctx)`, `setContext`, `assign({...})` for per-request bindings.
- Level mapping: pino trace and info map to Nest `verbose` and `log`.
- To disable request logs but keep per-request context, use `pinoHttp.autoLogging`.
- Request context uses AsyncLocalStorage (README FAQ) rather than REQUEST-scoped providers (performance).
- Runtime level change: `PinoLogger.root.level = 'info'`.
- `LoggerErrorInterceptor` exposes the real error in `err` on pino-http logs.
- Async destination: `pinoHttp: [{ ... }, pino.destination({ dest: 1, sync: false, minLength: 4096 })]`. Fastify: `genReqId` must be set on the `FastifyAdapter`.
- Shutdown flush: `app.enableShutdownHooks(undefined, { useProcessExit: true })` (Nest core >= 11.1.10, per nestjs-pino README).

### forRoutes / exclude path syntax
- Nest 11 on Express 5 (path-to-regexp v8) requires named wildcards: `forRoutes('{*splat}')`, `'abcd/*splat'`, `'abcd/{*splat}'`. Exclusions: `exclude('health', 'health/*splat')`. Paths in `exclude` are declared without the global prefix. Fastify v5 syntax is unchanged. (docs.nestjs.com middleware page and v11 migration guide.)
- Nest 10 on Express 4 accepts the older `'*'` and `'(.*)'` forms. Mixing the styles across services is a migration trap.

```ts
LoggerModule.forRoot({
  pinoHttp: { autoLogging: true },
  exclude: [{ path: 'health', method: RequestMethod.GET }, 'metrics/{*splat}'],
});
```

### nestjs-pino v3 vs v4 (from README diff and package.json peers at tags)
| Aspect | 3.x (3.5.0) | 4.x (4.6.1) |
|---|---|---|
| NestJS peers | 8, 9, 10 | 8, 9, 10, 11 |
| pino-http peers | 6.4 to 8 | 6.4 to 11 |
| pino peers | via pino-http | 7.5 to 10 |
| `assignResponse` | not available: README says `PinoLogger.assign` cannot extend the "Request completed" log (pino-http limitation) | documented option |
| `NativeLogger` / `nativeLoggerOptions` | not available | available since 4.5.0 (PR #2808) |
| `useExisting`, `renameContext`, `getLoggerToken`, `PinoLogger.root`, `LoggerErrorInterceptor` | present | present |
README master (v5) additionally documents microservice logging, `runInContext`, global-prefix route fix, NestJS 11.0.8+/12.0.2+, pino 10, pino-http 11, Node 22.12+. Compat table in the README: v4 supports NestJS 8 to 11, pino 7.5 to 10, Node 14+.

---

## Q4. Correlation context and trace ids

### AsyncLocalStorage
Source: Node.js `async_context.md`.
- `AsyncLocalStorage` is Stability 2 (Stable) in current docs (added v13.10.0 / v12.17.0). `run(store, callback)` is the preferred API. `enterWith` and `disable` are Experimental, and the docs say `run()` should be preferred over `enterWith()`. `AsyncLocalStorage.snapshot()` exists.

### express-http-context
Source: skonves/express-http-context repo, npm registry metadata.
- v1.x (including the pinned `^1.2.4`, published 2020-07-12) depends on `cls-hooked ^4.2.2`. `cls-hooked` last published 4.2.2 on 2017-07-26; it is a CLS fork based on `async_hooks`.
- v2.0.0 (2025-04-03) and v2.0.1 (2025-04-19) have no dependencies, require Node >= 14.8.0 and README describes them as a zero-dependency implementation on Node's AsyncLocalStorage. The README "Legacy versions" section maps Node < 7 to @0 and Node 8 to < 12 to @1.
- Conclusion (inference from the above): `^1.2.4` stays on the cls-hooked line; moving to `^2` is the drop-in path, or drop it in favor of the AsyncLocalStorage context that nestjs-pino already maintains (`PinoLogger.assign`, pino `mixin`).

### @opentelemetry/instrumentation-pino
Source: opentelemetry-js-contrib package README.
- Supports pino `>=5.14.0 <11`; log sending only for pino v7+.
- Log correlation injects `trace_id`, `span_id`, `trace_flags` into each record when a valid span context is active (keys configurable via `logKeys: { traceId, spanId, traceFlags }`); optional `logHook(span, record)` to add fields. Nothing is injected when there is no active valid span.
- Options: `disableLogSending`, `disableLogCorrelation`, `logKeys`, `logHook`.
- Log sending adds a destination that forwards records to the OTel Logs SDK (no-op if no LoggerProvider is set). If stdout is also shipped to Loki and OTel logs are exported as well, the same event could be stored twice. Set `disableLogSending: true` when stdout is the pipeline. (inference: the duplicate-storage cost is not stated by the README.)
- Alternative for sending: `pino-opentelemetry-transport`. The package does not generate semantic-convention attributes.

### Spec for non-OTLP JSON logs
Source: OTel specification `compatibility/logging_trace_context.md` (Stable): JSON logs should carry top-level `trace_id` (lowercase hex), `span_id`, `trace_flags`.

```ts
import { PinoInstrumentation } from '@opentelemetry/instrumentation-pino';

new PinoInstrumentation({
  disableLogSending: true,
  logKeys: { traceId: 'trace_id', spanId: 'span_id', traceFlags: 'trace_flags' },
});
```

---

## Q5. OpenTelemetry structure: Logs Data Model, semconv, naming

### Logs Data Model
Source: opentelemetry-specification `logs/data-model.md`.
- Fields: Timestamp, ObservedTimestamp, TraceId, SpanId, TraceFlags, SeverityText, SeverityNumber, Body (AnyValue), Resource, InstrumentationScope, Attributes, EventName.
- SeverityNumber ranges: TRACE 1-4, DEBUG 5-8, INFO 9-12, WARN 13-16, ERROR 17-20, FATAL 21-24; values 17 and above indicate an erroneous situation.
- If SpanId is present, TraceId SHOULD be present. Error/exception attributes MUST follow the exception semantic conventions; Resource SHOULD follow resource semconv.
- Pino mapping (inference): trace 10 to 1, debug 20 to 5, info 30 to 9, warn 40 to 13, error 50 to 17, fatal 60 to 21.

### Exceptions in logs
Source: semantic-conventions `docs/exceptions/exceptions-logs.md`.
- Attributes: `exception.type` (fully qualified class name), `exception.message` (may hold sensitive data), `exception.stacktrace`.
- Severity guidance: unhandled by the app but not shutting it down (HTTP framework error handler, consumer failure) is ERROR; expected and handled (client call timeouts, retries exhausted) is WARN and log one WARN rather than one per retry; non-issues (client cancel) is DEBUG; FATAL when it ends the process.
- Recommended event name: `<operation>.exception` (for example `http.client.request.exception`) or `exception`. Do not fabricate exceptions just to represent error status codes.
- Mapping from pino `err`: `err.type` to `exception.type`, `err.message` to `exception.message`, `err.stack` to `exception.stacktrace`. Renaming at the pino layer is a choice, not a requirement for Loki; it matters when OTLP export is used. (inference)

### HTTP attributes
Source: semantic-conventions `docs/http/http-spans.md`, `http-metrics.md` (Stable).
- Server: `http.request.method` (Required), `url.path` (Required), `url.scheme`, `http.response.status_code`, `http.route` (MUST be a low-cardinality template such as `/users/:userID?`), `url.query`, `client.address`, `server.address`, `user_agent.original`, `error.type`.
- Client: `http.request.method`, `server.address`, `url.full` (Required), `http.response.status_code`, `error.type`.
- Opt-in: `http.request.header.<key>` and `http.response.header.<key>` (instrumentations SHOULD require explicit configuration of captured headers); `http.request.body.size`, `http.response.body.size` (Development).
- `url.path` and `url.query` may contain sensitive content and SHOULD be scrubbed.
- Duration: the semconv metric `http.server.request.duration` is a Histogram in seconds. There is no semconv log attribute for duration; pino-http `responseTime` is milliseconds. Pick one unit per fleet and name it in the field (gap).
- Level mapping: OTel leaves 4xx unset and marks 5xx as Error on SERVER spans. It does not prescribe log levels per status code; the 4xx warn / 5xx error split in Q3 is a convention, not a spec rule.
- Cardinality: prefer `http.route` (template) over raw `url.path`/`req.url` as the field you group on.

### Message naming
Source: semantic-conventions `docs/general/events.md` and `naming.md` (events: Development status).
- Event names MUST uniquely identify the event structure, MUST NOT contain dynamic values (IDs and variables go in attributes), and SHOULD follow naming guidelines: dot-delimited namespaces, snake_case words (`http.client.request.exception`). The body is a string display message only.
- The spec has no rule for plain application `msg` text. The static, dot-namespaced event-name style is the only authoritative-ish guidance and is itself Development status.
- Why it matters for cost: a constant message with data in attributes makes `topk by (msg)` meaningful and Loki pattern detection effective (Q6). (inference)

Target line shape (recommendation built on the above):

```json
{"level":"info","time":"2026-11-10T09:00:00.000Z","service":"api-x","msg":"payment.charge.completed","trace_id":"...","span_id":"...","http.route":"/charges/:id","http.response.status_code":200,"duration_ms":42}
```

---

## Q6. Loki: labels, cardinality, structured metadata, noisy-log queries

Sources: Grafana Loki docs (`get-started/labels/bp-labels`, `cardinality`, `structured-metadata`, `query/bp-query`, `query/metric_queries`, `query/log_queries`, `reference/loki-http-api`), Grafana Alloy `loki.process` reference.

### Labels and cardinality
- Prefer static labels (cluster, namespace, app, env). Dynamic labels sparingly: low cardinality, ideally tens of values, long-lived. Never label trace id, order id, request id.
- Grafana guidance: avoid dynamic labels and favor filter expressions. Example: do not add a `level` label; filter with `|= "level=debug"` instead.
- Keep active streams per tenant below about 100,000. Default limit is 15 index labels. Label combinations multiply streams. `logcli series '{}' --analyze-labels` lists label cardinality.
- Splitting logs into many idle streams causes chunk flushes before chunks fill. Metric: `sum by (reason) (rate(loki_ingester_chunks_flushed_total{cluster="dev"}[1m]))`.

### Structured metadata
- Requires schema v13 / TSDB and `limits_config.allow_structured_metadata: true`. Meant for high-cardinality, searchable values that are not part of the line (trace id, pod, process id), typical for OTel ingestion. Query with a label filter: `| trace_id="abc"`.
- Limits: `max_structured_metadata_size` 64KB and `max_structured_metadata_entries_count` 128 per line; exceeding lines are rejected with a 400. Large OTel attributes such as `exception.stacktrace` can trigger this.
- Metric queries over structured metadata can reach the 50000 series limit because metadata becomes labels; use `keep` or `drop`.
- Logs Drilldown relies on `pattern_ingester.enabled`, `allow_structured_metadata`, `volume_enabled`, `discover_log_levels`.
- Loki also exposes `GET /loki/api/v1/index/volume` and `volume_range` to find high-volume streams by label or label-value combinations.

### Query best practices
Order: narrow time range, precise stream selector, line filters (`|=`, `!=` are faster than `|~`), then parsers (`json`, `logfmt`, `pattern`, `regexp`, `unpack`) only after line filters. Use recording rules for heavy repeated queries.

### Ready-to-run LogQL (constructed from documented syntax, not copied from an official example)
Replace `app="X"` with your stream selector. Official examples only show the shape `sum by (host) (rate({job="mysql"} |= "error" != "timeout" | json | duration > 10s [1m]))`. Verify the result shape in Grafana Explore before building dashboards or alerts.

1. Top streams by ingested bytes in the last hour:

```logql
topk(10, sum by (app, namespace) (bytes_over_time({env="prod"}[1h])))
```

2. Noisiest message strings by count (requires pino JSON with a stable `msg`):

```logql
topk(20, sum by (msg) (count_over_time({app="X"} | json msg="msg" | keep msg [1h])))
```

3. Noisiest message strings by bytes (cost, not count; large payload messages float up):

```logql
topk(20, sum by (msg) (bytes_over_time({app="X"} | json msg="msg" | keep msg [1h])))
```

4. Volume by pino numeric level (30 info, 40 warn, 50 error, 20 debug):

```logql
sum by (level) (count_over_time({app="X"} | json level="level" | keep level [5m]))
```

5. Request-completed noise per route (uses `req.url`, so strip IDs or switch to `http.route` once logged; raw URLs are high cardinality):

```logql
topk(20, sum by (route) (count_over_time({app="X"} |= "request completed" | json route="req.url" | keep route [1h])))
```

Notes: `| json label="expr"` extracts a specific field and supports `my.field`, `my["field"]`, `list[0]`; plain `| json` flattens nested keys with `_` and skips arrays. `approx_topk` exists but is experimental, instant-query only and needs `shard_aggregations`. The `bytes_over_time` result counts line bytes; confirm with the `index/volume` API if the numbers look off after a pipeline stage. (inference)

### Sampling, level, body guidance (collector side)
- Alloy `loki.process` `stage.sampling { rate = 0.25 }` keeps a fraction of lines and increments `loki_process_dropped_lines_total` with a reason label (default `sampling_stage`).
- `stage.drop` drops by RE2 `expression`, `source`/`value`, `longer_than` (for example drop `debug` lines longer than 1KB), or `older_than`; options in one block are ANDed, multiple blocks are ORed. Same dropped-lines metric.
- `stage.limit { rate, burst, drop }` is a token-bucket limiter; `by_label_name` limits per label value and requires `drop = true`.
- Caution (inference): drop and sampling happen after the line left the app, so the app still pays serialization and stdout cost. Level filtering in pino (`level`, `isLevelEnabled`) avoids both. Do not sample ERROR/WARN or trace-correlated lines unless you accept holes in incident evidence.
- Pino docs: higher `level` "reduces load"; debug/trace typically development. pino-http README: body logging is a security risk and slows throughput. OTel HTTP semconv: header and body capture are opt-in. These three together support "no request/response bodies by default, minimal serializers, info in prod".
- No authoritative Loki or Google SRE source was found that prescribes a per-environment log level policy or a sampling ratio. Treat any such numbers as local policy.

---

## Q7. Testing log output and redaction

Sources: pino `docs/help.md` ("Testing" section points to `pino-test`), `pinojs/pino-test` README, pino `docs/api.md` destination.

- `pino-test` lives under the `pinojs` org (repo not archived; last push 2026-03-12 per the GitHub API). pino's own help doc points to it as the testing tool.
- API: `sink({ destroyOnError, emitErrorEvent })` returns a Transform stream you pass as pino's destination and that emits parsed JSON objects; `once(stream, expectedOrCallback, is)` asserts one log; `consecutive(stream, expectedOrCallbacks, is)` asserts a sequence. `once` and `consecutive` internally also assert `time <= now`, `pid` matches `process.pid`, and `hostname` matches `os.hostname()`, using `node:assert` `deepStrictEqual` by default. That means expected objects must include `level`, `msg` and every extra field unless you pass a custom `is` or a callback. If you set `base: undefined`, the pid/hostname checks may fail; verify against the installed version (gap).

```ts
import pino from 'pino';
import pinoTest from 'pino-test';

it('redacts authorization', async () => {
  const stream = pinoTest.sink();
  const logger = pino({ redact: ['req.headers.authorization'] }, stream);

  logger.info({ req: { headers: { authorization: 'Bearer secret' } } }, 'hello');

  await pinoTest.once(stream, (received: any) => {
    expect(received.req.headers.authorization).toBe('[Redacted]');
    expect(JSON.stringify(received)).not.toContain('secret');
  });
});
```

- Without a dependency: pass any Writable as the destination (`pino(opts, writable)`) that collects chunks, then `JSON.parse` each line. `pino.destination({ dest, sync: true })` (sonic-boom) is useful for file-based assertions; use `sync: true` in tests so lines are present when you read them. (inference on `sync: true`: the docs describe sync vs async writing but do not name tests as a use case.)
- nestjs-pino unit tests: provide the injection token with `getLoggerToken(MyService.name)` and `useValue: mockLogger` (README). For a real redaction check, build the logger with the production `pinoHttp` options and a sink, not a mock.
- Repo-specific jest note (from CLAUDE.md, not a source): `restoreMocks` is not set, so `jest.spyOn` implementations leak across tests unless `restoreAllMocks()` runs in `afterEach`.
- Test ideas: snapshot the set of top-level keys of a request-completed line (guards against default `req`/`res` header dumps returning); assert every redact path with a fixture; assert message strings are constants; assert that redact still works after a pino major bump (engine change, see Q1).

---

## Sources

| Title | Publisher | URL | Used for |
|---|---|---|---|
| Redaction docs | pinojs/pino | https://github.com/pinojs/pino/blob/main/docs/redaction.md | Q1 syntax, overhead |
| API docs | pinojs/pino | https://github.com/pinojs/pino/blob/main/docs/api.md | Q1, Q2 options, levels, destination |
| Child loggers | pinojs/pino | https://github.com/pinojs/pino/blob/main/docs/child-loggers.md | Q2 bindings |
| Help (Testing section) | pinojs/pino | https://github.com/pinojs/pino/blob/main/docs/help.md | Q7 |
| Release notes | pinojs/pino | https://github.com/pinojs/pino/releases | Q1, Q2 version history |
| fast-redact README | davidmarkclements/fast-redact | https://github.com/davidmarkclements/fast-redact | Q1 wildcard semantics, benchmarks |
| @pinojs/redact README | pinojs/redact | https://github.com/pinojs/redact | Q1 pino 10 engine |
| pino-std-serializers | pinojs | https://github.com/pinojs/pino-std-serializers | Q2 serializers |
| pino-http README | pinojs/pino-http | https://github.com/pinojs/pino-http | Q3 options |
| nestjs-pino README and package.json (master, 3.5.0, 4.6.1) | iamolegga | https://github.com/iamolegga/nestjs-pino | Q3, v3 vs v4 |
| Middleware, Migration guide (v11) | NestJS | https://docs.nestjs.com/middleware ; https://docs.nestjs.com/migration-guide | Q3 route syntax |
| Async context tracking | Node.js | https://nodejs.org/api/async_context.html | Q4 |
| express-http-context repo and npm metadata | skonves | https://github.com/skonves/express-http-context | Q4 |
| @opentelemetry/instrumentation-pino README | opentelemetry-js-contrib | https://github.com/open-telemetry/opentelemetry-js-contrib/tree/main/plugins/node/opentelemetry-instrumentation-pino | Q4 |
| Trace Context in non-OTLP Log Formats | OpenTelemetry | https://opentelemetry.io/docs/specs/otel/compatibility/logging_trace_context/ | Q4 |
| Logs Data Model | OpenTelemetry | https://opentelemetry.io/docs/specs/otel/logs/data-model/ | Q5 |
| Exceptions in logs | OTel semantic conventions | https://opentelemetry.io/docs/specs/semconv/exceptions/exceptions-logs/ | Q5 |
| HTTP spans and metrics | OTel semantic conventions | https://opentelemetry.io/docs/specs/semconv/http/http-spans/ | Q5 |
| Events and naming | OTel semantic conventions | https://opentelemetry.io/docs/specs/semconv/general/events/ ; https://opentelemetry.io/docs/specs/semconv/general/naming/ | Q5 |
| Labels best practices, Cardinality, Structured metadata | Grafana Loki | https://grafana.com/docs/loki/latest/get-started/labels/ | Q6 |
| Query best practices, Metric queries, Log queries | Grafana Loki | https://grafana.com/docs/loki/latest/query/ | Q6 |
| HTTP API (index/volume) | Grafana Loki | https://grafana.com/docs/loki/latest/reference/loki-http-api/ | Q6 |
| loki.process (stage.drop, sampling, limit) | Grafana Alloy | https://grafana.com/docs/alloy/latest/reference/components/loki/loki.process/ | Q6 sampling |
| pino-test README | pinojs/pino-test | https://github.com/pinojs/pino-test | Q7 |

---

## Confidence / gaps

High confidence: pino redact syntax, options, censor signature; pino-http options; nestjs-pino peer ranges; OTel data model, semconv attributes, severity ranges; Loki label and structured metadata guidance; Alloy drop, sampling, limit stages.

Medium confidence:
- `@pinojs/redact` README describes `'*.password'` as redacting "at any level", which conflicts with fast-redact's one-level-per-`*` semantics. This report follows fast-redact (the engine in pino 8/9). Test on the target pino version before relying on either.
- nestjs-pino v3 vs v4 differences come from README diffs and peer dependencies, because release notes are mostly dependency-bot entries. The exact release that introduced `assignResponse` was not identified; `NativeLogger` is 4.5.0 (PR #2808).
- OTel event naming guidance is Development status. No authoritative rule exists for plain `msg` text.
- The LogQL queries are constructed from documented syntax, not executed against a live Loki. `bytes_over_time` after a parser pipeline should be sanity-checked.
- `pino-test` internal pid/hostname assertions may interact with `base: undefined`; not verified by running it.

Gaps:
- No official Loki or Google SRE source was found that prescribes per-environment log levels, sampling ratios, or "do not log bodies". The supporting statements come from pino, pino-http and OTel docs. Per-GB vendor cost (Grafana Cloud, New Relic) was not researched; New Relic specifics are outside the official-source set gathered here.
- Loki OTLP "large attributes such as stack traces" guidance and `limits_config` ingestion rate fields were not read in detail.
- Behavior differences between pino 8.14 (installed) and 10.x were taken from release notes and docs; nothing was executed.
- Inferences are tagged in the text; they are reasonable from the documented mechanisms but are not quotes.
