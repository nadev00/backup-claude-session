# Indexing

An index is paid-for redundancy: it buys reads with write amplification, RAM,
and disk. Every index must justify itself against a real query pattern —
"Remove Unnecessary Indexes" is one of MongoDB's own five official
anti-patterns, and `$indexStats` tells you which ones earn nothing.

## ESR — Equality, Sort, Range

Compound index field order: **E**quality predicates first, the **S**ort key
next, **R**ange predicates last.

```js
db.orders.find({ accountId, status: 'open', total: { $gte: 100 } })
         .sort({ createdAt: -1 })
// → { accountId: 1, status: 1, createdAt: -1, total: 1 }
```

Why it works: equality fields pin the scan to one contiguous run of the index;
inside that run, entries are already ordered by the next field — putting the
sort key there means **no SORT stage**; a range goes last because everything
after a range can no longer be bounded. Put the range before the sort and you
get ordered-by-the-wrong-thing: wide bounds plus an in-memory sort.

## The prefix rule

An index is usable from its **leftmost fields inward**. `{ a: 1, b: 1, c: 1 }`
serves queries on `{a}`, `{a,b}`, `{a,b,c}` — and a sort on `b` under equality
on `a` — but nothing that skips `a`. This is why one wide index doesn't cover
unrelated queries, and why field order is a design decision, not a style one.

Direction: a single-field index serves both directions. For compound sorts,
the index pattern must match the sort pattern or its exact reverse —
`{ a: 1, b: -1 }` serves `sort({a:1,b:-1})` and `sort({a:-1,b:1})`, not
`sort({a:1,b:1})`.

## Covered queries

If every field the query filters on **and** projects is in the index, the
plan is `PROJECTION_COVERED` — no document fetch at all. Requires projecting
out `_id` (unless `_id` is in the index) and an explicit projection. An index
on an array field (multikey) cannot cover. This is the payoff for projection
allowlists.

## Partial indexes

`partialFilterExpression` indexes only the matching subset — smaller, cheaper
writes, and the way uniqueness coexists with soft delete:

```js
db.customers.createIndex(
  { email: 1 },
  { unique: true, partialFilterExpression: { deletedAt: null } }
)
```

Live rows stay unique; soft-deleted rows free the email for re-registration.
Two caveats: (1) the planner only uses a partial index when the **query
provably implies the filter expression** — `find({ email })` alone won't use
it; `find({ email, deletedAt: null })` will. (2) The expression language is
restricted (equality, `$exists: true`, `$gt/$gte/$lt/$lte`, `$type`, `$and`;
`$in`/top-level `$or` on ≥6.0) — `$exists: false` is not supported; equality
to `null` is, and matches both null and missing. When in doubt, create it on a
test collection and check `explain` — that is cheaper than being wrong.

## TTL indexes

A `Date` field plus `expireAfterSeconds` deletes documents server-side:

```js
db.sessions.createIndex({ expiresAt: 1 }, { expireAfterSeconds: 0 })
// or: fixed lifetime from creation
db.events.createIndex({ createdAt: 1 }, { expireAfterSeconds: 86400 })
```

`expireAfterSeconds: 0` + an explicit expiry timestamp lets each document
carry its own deadline. The sweep runs ~every 60 seconds and is best-effort —
fine for cleanup, not for "must be invisible at exactly T" (enforce that in
the query too). Single-field only, `Date`-typed field only, not on `_id`.
Tune later with `collMod` — no rebuild. Any document with an
`expiresAt`-shaped field and no TTL index is a bug waiting as unbounded
growth. Time-series collections gate TTL behavior differently (≥6.3/7.0 — see
version notes).

## Multikey (array) indexes

Indexing an array field indexes **every element** — one big array = many index
entries per document (why unbounded arrays bloat indexes). At most **one**
array-valued field per compound index; multikey indexes can't cover queries.

## Wildcard indexes

For genuinely dynamic attribute bags only (`attributes.$**`, ≥4.2; compound
wildcard ≥7.0, with descending sort support ≥7.0). Scope with
`wildcardProjection`. Not a substitute for knowing your query patterns —
stricter `wildcardProjection` validation lands in 8.3, and a bounds bug
(filters on non-CWI fields reverting to `[MinKey, MaxKey]`) is fixed in 8.3.5.

## Hidden indexes and decommissioning

Dropping an index is instant to regret. ≥4.4: `hideIndex()` first — the
planner ignores it while writes keep maintaining it — watch the workload, then
drop. Find candidates with `$indexStats` (zero/near-zero `accesses.ops` over a
representative window).

## Where indexes are declared — follow the codebase

Three legitimate conventions: in-schema (`schema.index(...)` /
`@index()` decorators), separate migration scripts, or both. If the
connection sets `autoIndex: false` (the correct production setting — automatic
index builds on boot are unpredictable load), **the migration scripts are the
authority** on what exists in production; schema declarations may drift. Put
new indexes where the codebase puts them; check for drift with
`syncIndexes()`'s dry-run cousin `diffIndexes()` (Mongoose) or by comparing
`db.coll.getIndexes()` against the declarations. Index builds on a live
collection: since 4.2 there is a single hybrid build type (the old
`background` option is gone — Mongoose 9 removes it client-side too); builds
still cost I/O, so schedule big ones off-peak.
