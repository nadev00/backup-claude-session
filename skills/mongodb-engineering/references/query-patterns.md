# Query Anti-Pattern Catalog

Each entry: the pattern, why it hurts, the rewrite. Name the anti-pattern when
reviewing — don't hand back generic advice.

## Unanchored or case-insensitive regex

```js
Model.find({ name: new RegExp(search, 'i') })   // COLLSCAN
```

A regex can only use an index when it is a **case-sensitive anchored prefix**
(`/^term/`). The `'i'` flag defeats index bounds even when anchored; an
unanchored pattern (`/term/`) can never seek. And `new RegExp(userInput)`
without escaping is regex injection — an accidental `.`/`*` silently becomes a
wildcard, and crafted input is a ReDoS vector. Escape special characters
before constructing a RegExp from any external string.

Rewrites, by what the feature actually is:
- **Case-insensitive equality** (email lookup): store a normalized lowercase
  field and query it — or a case-insensitive index via collation
  (`{ collation: { locale: 'en', strength: 2 } }`, and the query must pass the
  same collation).
- **Prefix search** (autocomplete): normalized field + anchored `/^term/`.
- **Substring/full-text search**: text index or Atlas Search — a B-tree cannot
  do this, stop asking it to.

## `skip()/limit()` pagination

`skip(n)` walks and discards n index entries — cost grows linearly with page
depth, and concurrent inserts shift rows between pages (skips and duplicates).
Rewrite as keyset pagination on the indexed sort key with an `_id` tie-break:

```js
// page 1: .find(filter).sort({ createdAt: -1, _id: -1 }).limit(20)
// next page, from the last row of the previous one:
.find({ ...filter, $or: [
  { createdAt: { $lt: last.createdAt } },
  { createdAt: last.createdAt, _id: { $lt: last._id } },
]}).sort({ createdAt: -1, _id: -1 }).limit(20)
```

backed by a compound index ending `..., createdAt: -1, _id: -1`. Companion
smell: `countDocuments(filter)` on **every** page for the total — count once
(or async, or `estimatedDocumentCount()` when unfiltered totals are
acceptable), not per page.

## Over-fetching — no projection

Full documents drag the working set through cache, block covered queries, and
(under an ODM) hydrate fields nobody reads. Read paths get an explicit
projection allowlist — the fields the screen renders, nothing else. Pairs with
`.lean()` on the ODM side (see `mongoose.md`).

## `populate` / app-side join fan-out

Each `populate` path is at least one extra round-trip per query — and
conditional populates on paginated list endpoints multiply per page. A
misspelled populate path fails **silently** (empty results, no error). For hot
paths: a single `$lookup` aggregation, or denormalize the 2–3 fields the list
actually shows (extended reference pattern, `schema-design.md`). Depth on the
ODM mechanics: `mongoose.md`.

## `$where` and server-side JavaScript

Never. It runs JS per document, uses no index, and is an injection surface.
For computed comparisons use `$expr` with aggregation operators — and know
`$expr` has limited index use (equality/range against constants at best);
if a comparison is hot, precompute it into a stored field at write time.

## Negation-heavy filters

`$ne`, `$nin`, `$not` can't bound an index scan usefully — the matching set is
"everything except". Restructure to positive membership (`$in` of the statuses
you *do* want; a boolean flag maintained at write time).

## Nonexistence checks

`{ field: { $exists: false } }` over a big collection is a scan of everything
lacking the field. If a subset is routinely queried by presence/absence, that
is schema drift — backfill the field, or use a partial index
(`partialFilterExpression: { field: { $exists: true } }`) for the present-set.

## Operator injection via raw request filters

`Model.find(req.query)` lets a caller send `{ "password": { "$ne": "" } }`.
Mongoose ≥7 defaults `strictQuery: false` — unknown filter fields are **not**
stripped (they flow to the server). Build filters from an allowlist of known
fields; wrap untrusted values (`{ field: { $eq: value } }` or Mongoose's
`sanitizeFilter`).

## Counting

`count()` is gone (removed in Mongoose 8; deprecated server-side).
`countDocuments(filter)` really counts — it scans whatever the filter's index
can bound, so it costs like a query. `estimatedDocumentCount()` is O(1)
metadata but takes no filter. Choose by what the number is for; don't put a
filtered count in a hot path without checking its plan too.

## Type-mismatch predicates

Storing `"42"` and querying `42` matches nothing (or worse, matches via a
multikey/mixed-type edge case) and can't use the index bounds you expect.
Symptom: correct-looking query, zero/odd results, or COLLSCAN despite an
index. Fix the stored type (`schema-design.md`); the query-side cast is a
band-aid.
