# Debugging Slow Queries — the 5-Step Workflow

Diagnose from the plan, never from vibes. The workflow is: capture the real
query → read its plan → classify the cause → fix in the codebase's idiom →
verify with a second plan.

## Step 1 — Capture the real query

The query the server sees, not the ODM call that produced it.

- **ODM debug mode:** `mongoose.set('debug', true)` logs every command with
  collection and arguments (Typegoose is Mongoose underneath — same switch).
- **Driver command monitoring:** `client.on('commandStarted', ...)` with
  `monitorCommands: true` (node driver).
- **In flight right now:** `db.currentOp()` or the `$currentOp` aggregation
  stage (admin), filtered by `secs_running` — finds the query that is slow *at
  this moment*, plus lock/transaction state.
- **After the fact:** the profiler — `db.setProfilingLevel(1, { slowms: 100 })`
  writes slow ops to `system.profile`. Level 1 only, scoped to the
  investigation, then back to level 0 — profiling costs writes.
- Atlas Query Profiler / Performance Advisor surface the same data managed.

## Step 2 — `explain("executionStats")`

```js
db.orders.find({ accountId, status: 'open' }).sort({ createdAt: -1 })
  .explain("executionStats")
// aggregation form:
db.orders.explain("executionStats").aggregate([ ... ])
// Mongoose: Model.find(...).sort(...).explain("executionStats")
```

Read the winning plan tree from the innermost stage outward:

| Stage | Meaning |
|---|---|
| `COLLSCAN` | No index used at all. |
| `IXSCAN` | Index used — but check `indexName`, `keyPattern`, and `indexBounds`. A bound of `[MinKey, MaxKey]` on a field means the index *carries* that field but the query can't constrain it: the scan is wider than the stage name suggests. |
| `FETCH` | Documents loaded from the collection. `FETCH` with a `filter` means the index didn't cover part of the predicate — a residual filter runs per document. |
| `SORT` | **In-memory sort — the index did not provide the order.** Subject to `memLimit` (100MB); beyond it the query errors or (aggregation with `allowDiskUse`) spills to disk. |
| `SKIP` | Keys/docs walked and thrown away — the pagination tax. |
| `PROJECTION_COVERED` | Covered query — answered from the index alone. Best case. |

The numbers that matter:

- **`totalDocsExamined` vs `nReturned`** — *the* signal. A ratio far above 1
  means something other than the index is doing the selecting.
- **`totalKeysExamined` vs `nReturned`** — keys high, docs low: the index scan
  itself is too wide (bounds problem, ESR-order problem).
- `executionTimeMillis` on realistic volume, not a dev dataset.
- Version notes: spill metrics get standardized field names in ≥8.2; ≥8.3 adds
  `inUseTrackedMemBytes`/`peakTrackedMemBytes` for per-query memory.

Also worth a glance: `rejectedPlans` (what the planner almost chose), and the
plan cache (`db.coll.getPlanCache().list()`, `$planCacheStats`) when a query is
sometimes fast, sometimes slow — a cached plan chosen for unrepresentative
parameters. ≥8.3 selects plans with a cost-based ranker by default; the
diagnosis workflow is unchanged.

## Step 3 — Classify the cause

| Symptom in the plan | Likely cause |
|---|---|
| `COLLSCAN` | No usable index, or a non-sargable predicate: unanchored/case-insensitive `$regex`, `$where`, `$ne`/`$nin`, type mismatch (string stored, number queried), or one `$or` branch with no index. |
| `IXSCAN` but `totalDocsExamined` ≫ `nReturned` | Wrong compound order (ESR violation), low-selectivity leading field, or `[MinKey, MaxKey]` bounds on the fields that matter. |
| `SORT` stage present | Index doesn't provide the sort order (missing sort field, wrong position, or direction combination). |
| `FETCH` with `filter` | Predicate fields missing from the index — residual filtering per fetched doc. |
| Large `SKIP` | Offset pagination; cost grows with page number. |
| Plan looks fine, endpoint still slow | The cost is above the query: ODM hydration (no `.lean()`), `populate` fan-out, a `countDocuments` on every page, N sequential queries. See `mongoose.md`. |

## Step 4 — Fix in the codebase's idiom

Route by cause: index shape → `indexing.md`; query shape →
`query-patterns.md`; pipeline → `aggregation.md`; ODM-layer cost →
`mongoose.md`. Respect the codebase's index-declaration convention — if
indexes live in migration scripts (`autoIndex: false`), the fix is a new
migration, not a schema edit.

## Step 5 — Verify

Re-run `explain("executionStats")` on realistic volume. Success looks like:
`IXSCAN` (or `PROJECTION_COVERED`), `totalDocsExamined` ≈ `nReturned`, no
`SORT` stage, execution time collapsed. Longer term, `$indexStats` confirms
the new index is actually being chosen in production and exposes indexes
nothing uses.

## Worked example — index present, still slow

```js
// query
db.orders.find({ status: 'open', accountId: acct })
  .sort({ createdAt: -1 }).limit(20)
// existing index: { status: 1, createdAt: -1 }
```

```json
"executionStats": {
  "nReturned": 20, "executionTimeMillis": 3180,
  "totalKeysExamined": 412007, "totalDocsExamined": 412007
},
"winningPlan": { "stage": "LIMIT", "inputStage": { "stage": "FETCH",
  "filter": { "accountId": { "$eq": "acct_9" } },
  "inputStage": { "stage": "IXSCAN", "keyPattern": { "status": 1, "createdAt": -1 } } } }
```

Diagnosis: no `COLLSCAN` and no `SORT` — yet 412k keys examined to return 20.
The index leads with the low-selectivity equality (`status`) and the sort, so
`accountId` — the selective predicate — is a *residual filter* on the FETCH
stage: every 'open' order is fetched and tested. ESR says both equalities go
first: `{ accountId: 1, status: 1, createdAt: -1 }`. After creating it:
`totalKeysExamined: 20, totalDocsExamined: 20`, no residual filter, ~3ms. The
old index is now a candidate for removal — check `$indexStats` before dropping.
