# Loki queries for baseline and after

Read-only. Built from documented LogQL syntax (Grafana Loki docs), not copied from an official
example, so check the result shape in Grafana Explore before you trust a number. Replace the
stream selector with the service's real labels; find them with
`logcli series '{namespace="X"}' --analyze-labels` or the label browser in Explore.

Use the same time window (1h at a normal weekday peak, or 24h) for before and after, and
record the window in the report.

## Baseline set

1. Bytes per service (cost), last 24h:

```logql
sum by (app) (bytes_over_time({env="prod", app="X"}[24h]))
```

2. Lines per minute:

```logql
sum(count_over_time({env="prod", app="X"}[1m]))
```

3. Noisiest messages by count:

```logql
topk(20, sum by (msg) (count_over_time({env="prod", app="X"} | json msg="msg" | keep msg [1h])))
```

4. Noisiest messages by bytes (finds payload dumps that are rare but huge):

```logql
topk(20, sum by (msg) (bytes_over_time({env="prod", app="X"} | json msg="msg" | keep msg [1h])))
```

5. Level split (pino numeric levels: 20 debug, 30 info, 40 warn, 50 error):

```logql
sum by (level) (count_over_time({env="prod", app="X"} | json level="level" | keep level [1h]))
```

Level reach check: run query 5 over 7 days. If the code logs at warn and level 40 has no
lines, warn is not shipped to Grafana for that service; do not move any line to warn.

6. Leak spot checks (expect zero after the fix). Line filters are fast; run them on a short
window first. `[^*\[]` skips values already masked as `******` or `[Redacted]`:

```logql
sum(count_over_time({env="prod", app="X"} |~ `(?i)"(authorization|cookie|otaccode|signature|cardnumber|cvv)":"[^*\[]` [1h]))
```

```logql
sum(count_over_time({env="prod", app="X"} |~ `eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.` [1h]))
```

Do not paste the matched lines into the ticket or chat: they are the leak. Report counts and
`msg` names only.

7. Lines without a correlation id (top-level field, so parse; a text filter also matches
nested fields):

```logql
sum by (has_correlation_id) (count_over_time({env="prod", app="X"} | json | __error__="" | label_format has_correlation_id=`{{ if .correlationId }}yes{{ else }}no{{ end }}` [24h]))
```

8. Request lines and outbound-call line pairs (the repeats to cut):

```logql
sum by (msg) (count_over_time({env="prod", app="X"} | json msg | __error__="" | msg=~"LOG_REQUEST|LOG_RESPONSE_BODY" [24h]))
```

```logql
sort_desc(sum by (msg) (count_over_time({env="prod", app="X"} | json msg | __error__="" | msg=~"Call .*" [24h])))
```

## Evidence links for the ticket

Each "before" number in the Jira comment gets a Grafana Explore link that opens the exact
query, so the reviewer can check it in one click.

- Use count queries only (`sum(count_over_time(...))`), never a log-line query: the link
  must not put leaked values on someone's screen.
- Use one fixed window for every link (absolute epoch milliseconds), and state it in the
  comment. Relative ranges drift and the numbers stop matching.
- Run every query once and copy the number from the result, then open one link to confirm
  it renders.
- Before deploy the links prove "before" only. Say that, and re-run them with the window
  moved after deploy.

Link format (the `panes` value is URL-encoded JSON):

```js
const pane = {
  a: {
    datasource: DS_UID,
    queries: [{ refId: 'A', expr, queryType: 'instant', editorMode: 'code', datasource: { type: 'loki', uid: DS_UID } }],
    range: { from: String(fromMs), to: String(toMs) },
  },
};
const url = `${GRAFANA}/explore?schemaVersion=1&orgId=1&panes=${encodeURIComponent(JSON.stringify(pane))}`;
```

Setel: Grafana is `https://grafana.ops.setel.com`; the dev datasource "Loki SetelPay Dev"
has uid `v228AsnVk` and the selector is `{kubernetes_container_name="api-X"}`. Dev runs the
old code until the branch is deployed, so it is a valid "before". Prod queries need the
user's go-ahead.

## Notes

- Order: narrow time range, precise stream selector, line filters (`|=` before `|~`), parsers
  last. Heavy repeated queries belong in recording rules.
- `| json` flattens nested keys with `_` and skips arrays; `| json f="a.b"` extracts one.
- Cardinality: never put ids, `msg` text or user input into labels. Keep active streams per
  tenant under about 100k. `sum by (msg)` over unparsed lines with interpolated ids explodes
  series: if query 3 returns thousands of rows, that is itself a finding (dynamic messages).
- `/loki/api/v1/index/volume` gives volume by label without scanning lines, if you have API
  access.
- Collector-side `stage.drop` / `stage.sampling` (Alloy `loki.process`) cut storage but not app
  cost or the leak. Never sample error or warn.
