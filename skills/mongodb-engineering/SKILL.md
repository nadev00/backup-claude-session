---
name: mongodb-engineering
description: >
  Use when writing, reviewing, optimizing, or debugging MongoDB in any codebase —
  raw driver calls, an ODM (Mongoose, Typegoose, PyMongo/Motor, Spring Data), or
  aggregation pipelines. Trigger on: slow queries or slow endpoints backed by
  MongoDB, explain() plans, adding or reviewing indexes, schema or collection
  design (embed vs reference), reviewing Mongoose/Typegoose schemas, aggregation
  pipelines, pagination, populate or $lookup fan-out, documents that should
  expire (TTL), migrations touching collections or indexes, transactions and
  sessions, and any "why is Mongo slow" investigation — even when the user
  never says the word "MongoDB".
---

# MongoDB Engineering

Store what you access together, index what you filter and sort on, and prove
every claim with `explain("executionStats")`. That is the whole discipline; the
rest is detail.

## Step 0 — Adapt to the codebase (always first)

MongoDB advice aimed at the wrong server version, topology, or access layer is
worthless. Establish three facts — but scale the effort: when the version and
access layer are already stated in the conversation or visible in one config
file, Step 0 is thirty seconds, not a codebase survey.

1. **Identify the server version and topology.** Standalone, replica set, or
   sharded — this gates transactions (replica set ≥4.0, sharded ≥4.2, never
   standalone), `$lookup` against sharded collections (≥5.1), read/write
   concern defaults, and shard-key advice. Check the connection string,
   docker-compose, IaC, or Atlas config.
2. **Identify the access layer.** Raw driver, Mongoose, Typegoose, PyMongo,
   Spring Data. An ODM user's "query" is the *generated* one — obtain it
   (`mongoose.set('debug', true)`, driver command monitoring) before
   diagnosing. Never tune ODM call syntax when the generated query is the
   problem. Typegoose signal: `@typegoose/typegoose` in package.json, and the
   schema layer lives in `*.model.ts` classes, not `*.schema.ts`.
3. **Find the existing conventions.** Index declaration style — in-schema,
   class decorators, or separate migration scripts; `autoIndex: false` in the
   connection options means the migration scripts are the authority on what
   indexes actually exist, not the schema files. Also: soft-delete pattern,
   money type (Decimal128 vs integer minor units), pagination style. Propose
   fixes in the codebase's own idiom.

## Mental model

- **Data accessed together is stored together.** Schema design starts from the
  access patterns — the queries the app actually runs — never from normalized
  entity modeling. Embedding and referencing are costs traded against those
  patterns, not styles.
- An **index is paid-for redundancy**: it buys reads with write amplification
  and RAM, and a compound index can only be walked efficiently from its
  leftmost fields inward. Order compound indexes **ESR — Equality, Sort,
  Range** — and that single rule explains most "why isn't my index used".
- The highest-value signal in any plan: **`totalDocsExamined` vs `nReturned`**.
  A ratio far above 1 means the index isn't doing the selecting; a SORT stage
  means the index isn't providing the order. Fix those before anything else.
- The **working set must fit in RAM**. A query pattern that drags cold
  documents through the cache (bloated documents, unbounded arrays,
  unprojected reads) is a design bug, not a tuning knob.
- Never trust a fix you have not verified with a before/after
  `explain("executionStats")` on realistic data volume. A green test suite is
  not evidence of a performance fix.

## Where to go (read only what the task needs)

| Situation | Read |
|---|---|
| Query/endpoint is slow; "why is Mongo slow" | `references/debugging.md` — the 5-step workflow |
| Writing or reviewing a query / find call | `references/query-patterns.md` — anti-pattern catalog |
| Designing, adding, or reviewing an index | `references/indexing.md` |
| New collections, embed-vs-reference, document shape | `references/schema-design.md` |
| Writing or reviewing an aggregation pipeline | `references/aggregation.md` |
| Multi-document writes, sessions, read/write concerns | `references/transactions.md` |
| ODM traps (Mongoose / Typegoose / @nestjs/mongoose) | `references/mongoose.md` |

Read **one** topic file — the row that matches the task. Add `mongoose.md` only
when the answer depends on ODM behavior: hydration cost, middleware, index
declarations, populate, version-migration gotchas. If the mental model and
short list fully answer the question, answer directly — opening references to
confirm what you already know is cost, not rigor.

## The short list

Rules that pay for themselves in every MongoDB codebase. Full reasoning lives
in the reference files.

- An unanchored or case-insensitive `$regex` cannot use a standard index —
  anchor a prefix (`/^term/`), store a normalized lowercase field, or use a
  collation/text index. And escape user input before building a `RegExp`.
- Keyset pagination (range on the indexed sort key, `_id` tie-break), not
  `skip()` — skip walks and discards everything before the page, and slows
  linearly with page depth.
- `.lean()` plus an explicit projection on read paths — full-document
  hydration and over-fetching are real, measurable costs.
- `$match` (and index-backed `$sort`) first in every pipeline — later stages
  cannot use indexes.
- No unbounded arrays in documents: the 16MB cap, multikey index bloat, and
  every read of the document paying for the array. Cap with `$slice` or move
  to a child collection.
- Money is never a floating-point `Number` — `Decimal128` or integer minor
  units.
- `unique: true` in an ODM is an **index**, not a validator — and it conflicts
  with soft delete unless made partial
  (`partialFilterExpression: { deletedAt: null }`).
- MongoDB never indexes a reference field automatically — there are no FK
  indexes. Declare the index in the same change that introduces the reference,
  and in a review say so explicitly: the index will not exist unless someone
  creates it.
- Each `$or` branch needs its own indexable predicate — one unindexable branch
  drags the whole query to a collection scan.
- Documents with an expiry field get a TTL index (`expireAfterSeconds`) —
  application-side cleanup that "will be added later" never is.
- Multi-document transactions are a design smell first, a tool second —
  restructure so the invariant lives in one document before reaching for a
  session.

## Output expectations

When proposing a performance fix, show: (1) the **diagnosis** — quote the
plan's numbers (`totalDocsExamined` vs `nReturned`, the offending stage) and
say why that stage is the bottleneck; (2) the **fix** in the codebase's
own idiom (its ODM syntax, its index-migration convention); (3) the
**verification step** the user can run to confirm. When reviewing schemas or
queries, name the specific anti-pattern and give the rewrite — not generic
advice.

The skill should add precision, not laps: one pass through the relevant
reference, one before/after verification per fix. Don't re-read files,
re-derive what Step 0 already established, or run extra confirmation rounds on
a claim a single plan already proves.

Guidance verified against the versions in `VERSIONS.md`; when the server or an
ODM ships a new major/minor, follow the maintenance rule there.
