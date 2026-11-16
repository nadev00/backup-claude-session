# pino recipes

Source detail and URLs: `sources/tooling-cost-research.md`. Code here has no comments and
braces every block so it fits repos with those rules; rename to match the target repo.
"Tested" means run against pino 8.21.0 and axios 1.11.0 from api-checkout's node_modules
on 2026-11-10.

## Contents

1. Find every logger first
2. redact: what it does and does not catch (tested)
3. Key scrubber in `formatters.log` (tested)
4. Error serializer that strips axios internals (tested)
5. Correlation id via `mixin` (tested)
6. HTTP request and response lines (keep the interceptor)
7. Outbound client pattern
8. nestjs-pino and pino-http notes by version
9. Tests with a sink
10. Cost knobs

## 1. Find every logger first

A service often has more than one pino instance: a nestjs-pino `LoggerModule` for HTTP and a
hand-rolled `pino()` wrapper in `src/shared/logger*.ts` that most call sites use. Each one
needs the same redact, serializers, formatters and mixin. Grep `pino(`, `pinoHttp`,
`LoggerModule.for`, `new Logger(`, `console.`. The `nestjs-pino` `Logger` and Nest's
`Logger` from `@nestjs/common` route through the module's instance; a raw `pino()` does not.

## 2. redact semantics (fast-redact, pino 8 and 9)

| Case | Result | Evidence |
|---|---|---|
| Exact path `req.headers.authorization` | redacted | docs |
| `*.email` | one level only: `{x:{email}}` | tested |
| `*.*.email` against depth 3 | leaks | tested |
| `Email` when path says `email` | leaks (case-sensitive) | tested |
| arrays `items[*].email` | redacted | tested |
| value inside a JSON string (`config.data`) | leaks | tested |
| value interpolated into `msg` | leaks | tested |
| hyphenated key | needs bracket form `req.headers["x-api-key"]` | docs |

- No recursive wildcard. Wildcards cost: about 2% overhead with static paths, about 50% with
  intermediate wildcards over a few keys (pino redaction docs). Prefer explicit paths on hot
  lines.
- `censor` defaults to `'[Redacted]'`; `remove: true` drops the key.
- pino 10.0 uses slow-redact and 10.1+ uses `@pinojs/redact`, whose README claims `*.x` matches
  "at any level". That conflicts with fast-redact, so re-run `redact-probe.js` after a bump.
- Paths compile to code at startup. Never build them from input.

Explicit paths worth having in every service (adjust the top-level keys to the repo's real
shapes, which `redact-probe.js` and the scan show):

```yaml
redact:
  paths:
    - req.headers.authorization
    - req.headers.cookie
    - req.headers["x-api-key"]
    - res.headers["set-cookie"]
    - "*.authorization"
    - "*.accessToken"
    - "*.password"
    - "*.otacCode"
    - "*.signature"
    - "*.checksum"
    - "*.cardNumber"
    - "*.cvv"
```

## 3. Key scrubber in `formatters.log` (catches depth and case)

`formatters.log(obj)` runs on every call, before serializers (pino `lib/tools.js` `asJson`).
A key-based walk catches what redact paths miss: any depth, any case, `_`/`-` variants. It
cannot see JSON strings or the message text. Error instances are passed through so the error
serializer (section 4) handles them. Cost scales with object size, so it is cheap once call
sites stop logging whole payloads. Tested: no leaks at depth 4, in arrays, for `Email` and
`X-Api-Key`, and it terminates on circular objects.

The key list is not written in code. Most repos already list their sensitive keys in config
as pino `redact.paths`; derive the scrubber's keys from that same section, so there is one
place to add a key. Do not add a second list in code or a new config key next to it: the
api-checkout reviewer rejected both ("this is already set up in default.yaml, why define it
again"). Add the keys the repo is missing to `redact.paths` itself. Use the list below only
as a checklist of what should be there:

`authorization, proxy-authorization, cookie, set-cookie, token, access_token, refresh_token,
id_token, jwt, sessionId, apiKey, x-api-key, password, passwd, secret, client_secret,
privateKey, signature, x-signature, checksum, otp, otac, otacCode, pin, pinBlock, cvv, cvc,
pan, cardNumber, cardNo, email, phone, mobile, msisdn, nric, mykad, icNo, accountNo,
accountNumber, bankAccount, address, fullName, firstName, lastName`

```ts
const MAX_SCRUB_DEPTH = 6;
const BRACKET_KEY_PATTERN = /\["([^"]+)"\]$/;

const normalizeKey = (key: string): string => key.toLowerCase().replace(/[-_]/g, '');

const toKeyName = (redactPath: string): string =>
  BRACKET_KEY_PATTERN.exec(redactPath)?.[1] ?? redactPath.split('.').pop() ?? redactPath;

const SENSITIVE_KEYS = new Set(
  (pinoConfig?.redact?.paths ?? []).map((redactPath) => normalizeKey(toKeyName(redactPath))),
);

export const scrubSensitiveKeys = (value: unknown, depth = 0): unknown => {
  if (value === null || typeof value !== 'object' || value instanceof Error) {
    return value;
  }

  if (depth >= MAX_SCRUB_DEPTH) {
    return '[Truncated]';
  }

  if (Array.isArray(value)) {
    return value.map((item) => scrubSensitiveKeys(item, depth + 1));
  }

  return Object.fromEntries(
    Object.entries(value).map(([key, item]) => [
      key,
      SENSITIVE_KEYS.has(normalizeKey(key)) ? '[Redacted]' : scrubSensitiveKeys(item, depth + 1),
    ]),
  );
};
```

Wire it as `formatters: { log: (object) => scrubSensitiveKeys(object) as Record<string, unknown> }`.
Keep `redact` too: it covers serializer output (`req`, `res`) and child bindings, which
`formatters.log` does not see (bindings go through `formatters.bindings` once at child
creation). Short keys like `sig`, `sign`, `tac`, `sid` are left out on purpose; add them only
if the repo uses them for secrets. Map/Set/Date/Buffer are not plain objects; extend the
guard if the repo logs them. The `redact-probe.js` script tests only `redact` config; prove a
scrubber with the sink test in section 9.

Side effect of deriving from `redact.paths`: a path that was narrow (`*.name`, one level)
becomes a key masked at every depth. Read the derived set once and flag generic keys such as
`name`, `id`, `type` or `status` to the user: masking them everywhere hides merchant and
product names. Load the real config file in the test, so removing a key from the yaml fails it.

## 4. Error serializer that strips axios internals

pino's default `err` serializer copies enumerable properties. For an `AxiosError` that
includes `config.headers.authorization` and `config.data` (the request body as a JSON
string). Tested: both leaked with the default serializer. Same for `@nestjs/axios`
`HttpService`, which throws `AxiosError`.

```ts
import axios from 'axios';

const toPath = (url?: string): string | undefined => url?.split('?')[0];

export const toLoggableError = (error: unknown): Record<string, unknown> => {
  if (axios.isAxiosError(error)) {
    return {
      type: 'AxiosError',
      message: error.message,
      code: error.code,
      status: error.response?.status,
      method: error.config?.method,
      path: toPath(error.config?.url),
      stack: error.stack,
    };
  }

  if (error instanceof Error) {
    return {
      type: error.name,
      message: error.message,
      code: (error as { code?: unknown }).code,
      stack: error.stack,
    };
  }

  return { message: String(error) };
};
```

Register under every key the repo uses for errors: `serializers: { err: toLoggableError,
error: toLoggableError, e: toLoggableError }`. pino-http honours a provided `serializers.err`.
The path can still carry ids in segments (`/customers/0123456789`): if a client puts PII in
the path, log the route template instead. If support needs the provider's error code, add
one allowlisted field (`providerCode: error.response?.data?.code`), never `response.data`.

## 5. Correlation id via `mixin`

`mixin()` runs on every call and merges its object into the line (merging object wins on
key clashes). Keep it synchronous and cheap.

With the existing express-http-context (`^1.2.4` sits on cls-hooked, last release 2017; v2
is a drop-in on AsyncLocalStorage):

```ts
import * as httpContext from 'express-http-context';
import { isNil } from 'lodash';

const correlationMixin = (): Record<string, unknown> => {
  const correlationId = httpContext.get('correlationId');

  if (isNil(correlationId)) {
    return {};
  }

  return { correlationId };
};
```

With AsyncLocalStorage directly (tested: lines inside `run()` carry the id, lines outside do
not):

```ts
import { AsyncLocalStorage } from 'node:async_hooks';

export const requestContext = new AsyncLocalStorage<{ correlationId: string }>();

const correlationMixin = (): Record<string, unknown> => {
  const store = requestContext.getStore();

  if (isNil(store)) {
    return {};
  }

  return { correlationId: store.correlationId };
};
```

Middleware order decides whether the id exists at all. express-http-context only stores a
value inside the context that `httpContext.middleware` opens; a `set` before that is dropped
without an error. Register in this order:

```ts
app.use(bodyParser.json());
app.use(httpContext.middleware);
app.use(setCorrelationId);
```

api-checkout had `setCorrelationId` first on develop, so 0 of 731 request and service-call
lines carried the id. The library README says to register body parsers before
`httpContext.middleware`. A reviewer will ask whether middlewares above `setCorrelationId`
lose the id, so list them in the PR and state that none of them log (bodyParser, helmet,
noCache, responseTime do not); Nest registers its own middlewares, interceptors and filters
after every `app.use` in `main.ts`. Prove the bug with the correlation count query in
`loki-queries.md`.

Check the key name the repo already uses in the context (`correlationId`, `x-correlation-id`,
`requestId`) and whether an inbound header should seed it. Kafka or queue consumers need
their own `run()` per message, or their lines stay uncorrelated. With nestjs-pino and
`PinoLogger`, request-scoped lines already carry `req.id`; set `genReqId` to reuse the
inbound correlation header and `quietReqLogger: true` so that is all they carry. If
`@opentelemetry/instrumentation-pino` is installed it injects `trace_id`, `span_id`,
`trace_flags`; set `disableLogSending: true` when stdout already ships to Loki, or the same
event is stored twice.

## 6. HTTP request and response lines

Default for repos with a hand-rolled `LOG_REQUEST` / `LOG_RESPONSE_BODY` interceptor: do not
edit the interceptor. The shape below is the one to keep (api-checkout
`src/interceptors/logger.interceptor.ts`, restored after review):

```ts
const requestLog = getHttpRequestLog(request);

if (!isRouteExcluded) {
  infoLog(requestLog, 'LOG_REQUEST');
}

return next.handle().pipe(
  tap((response) => {
    if (!isRouteExcluded) {
      infoLog({ request: requestLog, response }, 'LOG_RESPONSE_BODY');
    }
  }),
);
```

Why it stays:

- `LOG_REQUEST` is written before the handler runs. If the pod is killed or the handler
  hangs, it is the only line that says the request arrived.
- Dashboards and metrics may key on the two names.
- The bodies are what engineers read when they debug.

What makes it safe is elsewhere: the scrubber in section 3 masks `authorization`, `cookie`,
API keys and body secrets on these lines, and the mixin in section 5 adds the correlation
id. Test it with a request fixture that carries those headers.

The request appears on both lines. Removing the copy from the response line is a real
saving, but propose it to the reviewer; do not ship it unasked.

Failed requests are logged once by the exception filter, at the level that line already
had. Do not log in both the interceptor's error path and the filter.

### Only for a service with no request logging yet

One completion line (method, route template, status, duration) through pino-http /
nestjs-pino. It has no arrival line, so agree it with the reviewer first:

```ts
pinoHttp: {
  quietReqLogger: true,
  autoLogging: { ignore: (req) => req.url === '/health' },
  customLogLevel: (_req, res, error) => {
    if (!isNil(error) || res.statusCode >= 500) {
      return 'error';
    }

    return 'info';
  },
  customSuccessMessage: () => 'http.request.completed',
  customErrorMessage: () => 'http.request.failed',
  serializers: {
    req: (req) => ({ id: req.id, method: req.method, url: req.url?.split('?')[0] }),
    res: (res) => ({ statusCode: res.statusCode }),
  },
},
```

The default `req` serializer emits every header unmasked unless the scrubber covers them. A
custom serializer that does `req.body = req.raw.body` re-enables body logging; with the
scrubber in place that is acceptable, without it remove it. `autoLogging: false` silences
the completion line entirely, which leaves nothing per request unless an interceptor adds it.

## 7. Outbound client pattern

One line per call, written when the call ends, replaces the "Call X with params" line plus
the "Call X response" line. Fixed `msg`, with the target and operation as fields (accepted in
the api-checkout review):

```ts
try {
  const result = await this.platformSdkV2.merchants.getMerchant({ merchantId });

  infoLog(
    { target: 'api-merchants', operation: 'getMerchant', status: result.status, request: { merchantId }, response: result.data },
    'platform.call.completed',
  );

  return result;
} catch (error) {
  errorLog({ err: error, target: 'api-merchants', operation: 'getMerchant' }, 'platform.call.failed');

  throw new BadGatewayException();
}
```

The payload stays on the line so the call can be traced; the scrubber masks it. Calls that
return credentials (auth tokens, OTAC) log status only, never the response. Keep the level
each site had before. Errors go through `toLoggableError` once, at the boundary that decides
the outcome. Do not log and rethrow at every layer.

## 8. nestjs-pino and pino-http notes

| Item | v1/v2 | v3 | v4 |
|---|---|---|---|
| NestJS | old | 8 to 10 | 8 to 11 |
| pino-http peer | old (pino 6 era) | 6.4 to 8 | 6.4 to 11 |
| `assignResponse` | no | no | yes |
| `NativeLogger` | no | no | 4.5.0+ |

Register `LoggerModule.forRoot` once (twice duplicates request logs). Nest 11 on Express 5
needs named wildcards in `forRoutes` / `exclude` (`'{*splat}'`); Nest 10 accepts `'(.*)'`.
v1/v2 rows are not verified against a changelog: check `node_modules/pino/package.json` and
run the probe before relying on an option. `formatters.log` and `mixin` are present in the
pino 8.21 installs checked (api-checkout, api-payments, api-wallets).

## 9. Tests with a sink

No extra dependency needed. Build the logger with the production options, not a mock.

```ts
import { Writable } from 'stream';
import pino from 'pino';

const captureLines = () => {
  const lines: string[] = [];
  const stream = new Writable({
    write(chunk, _encoding, callback) {
      lines.push(chunk.toString());
      callback();
    },
  });

  return { lines, stream };
};

describe('logger redaction', () => {
  it.each([
    ['authorization', { req: { headers: { authorization: 'SENTINEL' } } }],
    ['nested email', { response: { data: { customer: { Email: 'SENTINEL' } } } }],
    ['otac', { otacCode: 'SENTINEL' }],
    ['axios error', { err: axiosErrorWithAuthorizationHeader('SENTINEL') }],
  ])('does not leak %s', (_name, payload) => {
    const { lines, stream } = captureLines();
    const logger = pino(productionLoggerOptions, stream);

    logger.info(payload, 'probe');

    expect(lines.join('')).not.toContain('SENTINEL');
  });
});
```

`pino-test` (pinojs org) is the official option; its `once` asserts pid and hostname, which
fails with `base: undefined` unless you pass a callback.

## 10. Cost knobs

- `level: 'info'` in prod removes debug and trace at the source; collector sampling does not
  save the app's CPU.
- `logger.isLevelEnabled('debug')` guards expensive argument building.
- `base: undefined` or a small static `base` (`{ service }`) drops `pid` and `hostname`, which
  Kubernetes labels already carry.
- Minimal `req`/`res` serializers are the largest per-line byte saving for HTTP logs.
