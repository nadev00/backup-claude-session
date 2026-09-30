# Aggregation Pipelines

A pipeline is a query plan you write by hand — stage order is the whole game.
The planner can only use indexes at the **front** of the pipeline; every stage
after the first transformation runs over materialized documents.

## Stage-ordering discipline

- **`$match` first.** A leading `$match` (and only a leading one) uses
  indexes. Push every filter as early as it can correctly go; split a
  `$match` in two if part of it depends on a computed stage.
- **`$sort` early, if index-backed.** A `$sort` adjacent to the leading
  `$match` can ride the same index (ESR order — `indexing.md`). A `$sort`
  after transformations is always in-memory.
- **`$limit` as early as correctness allows** — `$sort + $limit` early is a
  top-k in memory, not a full sort.
- **`$project`/`$unset` late** — trimming fields early rarely helps the
  planner and can *prevent* covered plans; shape the output at the end. The
  exception: drop a huge field before a memory-hungry stage (`$group`,
  `$facet`) to keep it under the limit.
- Verify with `db.coll.explain("executionStats").aggregate([...])` — the
  leading stages show as a normal find plan (IXSCAN/COLLSCAN + SORT), which
  tells you exactly whether the index took effect.

## `$lookup`

Two forms: equality join (`localField`/`foreignField`) and the pipeline form
(`let` + `pipeline`) for filtered/multi-condition joins. The `from`
collection's join field needs an index — that's the "FK index" rule again.
Version gates: `from` a sharded collection ≥5.1; `$lookup` on sharded
collections inside a transaction ≥8.0.

Heavy `$lookup` use is an official anti-pattern: an aggregation doing
app-shaped joins on every page view means the schema fights the access
pattern — consider embedding or an extended reference (`schema-design.md`)
before optimizing the join.

## Memory: the 100MB rule

Blocking stages (`$group`, `$sort`, `$setWindowFields`) get ~100MB each;
beyond that the query errors, or spills to disk under `allowDiskUse` (server
default allows spilling via `allowDiskUseByDefault`; per-op override
available). **`allowDiskUse: true` is a confession, not a fix** — spilling is
orders of magnitude slower. Prefer: an index that feeds `$group` pre-sorted
(look for the DISTINCT_SCAN/sorted-group optimization in the plan), a
tighter leading `$match`, or a pre-aggregated write-time rollup. ≥8.2
standardizes spill metrics in explain output; ≥8.0 block processing speeds up
`$match`/`$sort`/`$group`/`$setWindowFields` considerably (10–100x on
analytical/time-series shapes) — but it doesn't change any of the ordering
rules above.

## `$facet`

One pass, several sub-pipelines — the idiomatic "results + total count +
aggregates" page:

```js
[
  { $match: { accountId, status: 'open' } },          // indexed
  { $facet: {
      rows:  [{ $sort: { createdAt: -1 } }, { $limit: 20 },
              { $project: { total: 1, status: 1, createdAt: 1 } }],
      count: [{ $count: 'n' }],
  }},
]
```

Caveats: stages **inside** `$facet` cannot use indexes (do the `$match`
outside), and the whole `$facet` output is one document — keep sub-results
small.

## `$expr`

Lets you compare fields to each other or run aggregation operators inside a
`$match`. Sargability is limited — equality/range against constants at best;
a hot `$expr` comparison usually means a field that should be computed at
write time and indexed.

## Worked example — match-late to match-first

```js
// BEFORE: 14s. $match can't use an index behind $lookup/$unwind.
[
  { $lookup: { from: 'accounts', localField: 'accountId',
               foreignField: '_id', as: 'account' } },
  { $unwind: '$account' },
  { $match: { 'account.region': 'apac', status: 'settled',
              settledAt: { $gte: since } } },
  { $group: { _id: '$accountId', total: { $sum: '$amount' } } },
]
```

Move everything that touches the base collection to the front, keep only the
join-dependent filter after the `$lookup`, and index the leading match:

```js
// AFTER: { status: 1, settledAt: 1 } index; explain shows IXSCAN feeding the pipeline
[
  { $match: { status: 'settled', settledAt: { $gte: since } } },
  { $lookup: { from: 'accounts', localField: 'accountId',
               foreignField: '_id', as: 'account' } },
  { $unwind: '$account' },
  { $match: { 'account.region': 'apac' } },
  { $group: { _id: '$accountId', total: { $sum: '$amount' } } },
]
```

If `region` is the dominant filter, that's the schema talking: an extended
reference (`region` denormalized onto the transaction) moves it into the
leading `$match` and the index — and drops the `$lookup` entirely.
