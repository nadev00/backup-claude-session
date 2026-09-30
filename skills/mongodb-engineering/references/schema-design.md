# Schema Design

Design starts from the queries the application actually runs — list them
first. "Data accessed together is stored together" is the organizing rule;
embedding and referencing are costs traded against those access patterns, not
styles. Normalized entity modeling imported from SQL produces the
"Reduce `$lookup` Operations" anti-pattern; naive embedding produces
"Unbounded Arrays". Both are on MongoDB's official anti-pattern list (which
has exactly five entries: unbounded arrays, too many collections, unnecessary
indexes, bloated documents, `$lookup` overuse).

## Embed vs reference — the decision

**Embed** when all three hold:
1. The data is read/written together with the parent (one round-trip wins).
2. The set is **bounded** — tens, not thousands, and not growing with time.
3. It isn't queried independently of the parent.

**Reference** (own collection) when any of these hold: unbounded growth
(orders per customer, events per device, timeline entries per transaction);
independently queried/updated; shared by multiple parents.

The failure mode to catch in review: an embedded array that grows with
business activity. Symptoms downstream: documents creeping toward the **16MB
BSON cap**, every read of the parent paying for the array, multikey index
bloat, and `$push`-heavy write patterns. Fix: child collection with an indexed
back-reference — and remember MongoDB does **not** index reference fields
automatically; the "FK index" is on you (`indexing.md`). If the array must
stay embedded, cap it at write time (`$push: { $each: [...], $slice: -N }`).

## Patterns worth knowing by name

- **Extended reference:** store the 2–3 parent fields a list screen renders
  (name, status) inside the child — kills the hot-path `$lookup`/`populate`;
  costs a fan-out update when those fields change (they should change rarely).
- **Computed / pre-aggregated:** maintain counters and rollups at write time
  (`$inc` on the parent) instead of aggregating at read time.
- **Bucket:** group time-ordered measurements into one document per
  device-per-hour/day with a bounded array — the manual version of what
  **time-series collections (≥5.0)** do natively; prefer native time-series
  for new metrics workloads.
- **Outlier:** design for the normal case; flag the rare monster document
  (`hasOverflow: true`) and spill its tail to a side collection, instead of
  degrading every document's shape for the 0.1%.
- **Schema versioning:** a `schemaVersion` field, handlers tolerate N and N−1
  — collections migrate lazily, no big-bang rewrite.

## Types

- **Money:** never a floating-point `Number` (IEEE 754 doubles — `0.1 + 0.2`
  drift on the field most exposed to it). `Decimal128` or integer minor units
  (cents). Doing `decimal.js` math over `Number`-stored amounts is
  lipstick — the storage already lost the precision.
- **Dates:** the `Date` BSON type — never strings. String dates break range
  predicates, sorting, index order, and TTL (TTL requires `Date`).
- **Ids:** `ObjectId` is the default for `_id` (12 bytes, sortable-ish by
  time). Reference fields should be the same type as the `_id` they point to —
  a `String` field referencing an `ObjectId` `_id` guarantees type-mismatch
  bugs and blocks `$lookup`/`populate`. A natural key as `_id` is fine when
  it's genuinely immutable and unique.
- **Enum-like status fields:** strings with a constrained set (schema
  validation / ODM enum). If a status set participates in partial-index
  predicates, the literal in the index and the literal in code are coupled —
  moving one without the other silently disables the constraint.

## Soft delete

`deletedAt: Date | null` (one signal — don't also keep an `isDeleted`
boolean; two signals will disagree). Every unique constraint on the
collection must become a partial unique index scoped to live rows
(`partialFilterExpression: { deletedAt: null }` — `indexing.md`), and every
read path must filter on the same predicate the index uses.

## Bloated documents

The working set is documents-in-cache; big rarely-read blobs inside hot
documents evict useful data. Split cold, large payloads (raw provider
responses, rendered HTML, audit blobs) into a side collection keyed by the
parent id, keeping the hot core small.

## Too many collections

The opposite failure: a collection per tenant / per day / per category. Every
collection carries indexes and storage-engine overhead. Prefer one collection
with a discriminating indexed field, or (for metrics) time-series collections.

## Shard keys — only what changes app design

Choose a shard key with **high cardinality** and **even write
distribution** that appears in your hottest queries (so they route to one
shard instead of scatter-gather). A monotonically increasing key (`ObjectId`,
timestamp) hotspots the last shard — use hashed sharding or a compound key
that leads with something well-distributed. Since 5.0 you can reshard, but
it's an expensive operation, not an undo button — this is the one schema
decision to over-think up front.
