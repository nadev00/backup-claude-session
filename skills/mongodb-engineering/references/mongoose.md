# ODM Layer — Mongoose, Typegoose, @nestjs/mongoose

Read this file only when the answer depends on ODM behavior. The server-side
rules (indexes, plans, pipelines) live in the other files; this one is about
what the ODM adds, hides, or breaks on the way there.

## Hydration and `.lean()`

A Mongoose query returns full documents: change tracking, getters, virtuals,
methods — real CPU and memory per row. Read paths that only render data take
`.lean()` + an explicit `.select()` projection; the difference is largest
exactly where it matters (paginated lists). What `.lean()` costs you:
virtuals, getters/setters, defaults, instance methods don't run — opt back in
selectively (`lean({ virtuals: true })` or the `mongoose-lean-*` plugins) or
don't lean that path. A codebase where internal helpers use `.lean()` but the
main list endpoint doesn't has it exactly backwards.

## `unique: true` is an index, not a validator

`unique` in a schema *declares a unique index*. Consequences:
- No index built ⇒ no uniqueness. In production `autoIndex: false` is the
  correct setting, so the index exists only if a migration created it — a
  schema saying `unique: true` proves nothing about the database.
- Violations surface as `MongoServerError` E11000 (duplicate key), not a
  Mongoose `ValidationError` — handle it at the write site.
- With soft delete it must be a **partial** unique index
  (`indexing.md`) — plain `unique: true` blocks email re-registration.
- Drift check: `Model.diffIndexes()` / `syncIndexes()` (dry-run first)
  against what `getIndexes()` says production actually has.

## Middleware and update-path traps

- `findOneAndUpdate`/`updateOne`/`updateMany` do **not** run `save`
  middleware, and validators only run with `runValidators: true` (and then
  only against the update's paths; `this` is the query, not the doc).
  Anything enforced in `pre('save')` is silently skipped by update
  operators — enforce invariants in one place accordingly.
- Update operators skip defaults; `setDefaultsOnInsert` governs upserts.
- Timestamps are maintained on updates by Mongoose itself — raw driver
  scripts and migrations bypass that (and all middleware). A migration
  script writing through the driver must set `updatedAt` itself.

## Query filters and `strictQuery`

Since Mongoose 7 `strictQuery` defaults to **false**: filter fields not in
the schema are passed through to the server, not stripped. A typo'd filter
field matches nothing (no error), and untrusted filter objects flow through
— build filters from an allowlist and wrap values (`$eq`, `sanitizeFilter`;
`query-patterns.md`). Casting: values are cast to schema types; a cast
failure throws `CastError` — and a `String`-typed reference field queried
with an `ObjectId` (or vice versa) simply matches nothing.

## `populate`

One extra query **per populated path** (batched with `$in` over the page's
ids — not per document, but per path per query). Traps:
- A misspelled path is a **silent no-op** — no error, just empty/missing
  results. Verify populate paths against the schema in review.
- Conditional populates on paginated list endpoints stack an extra query
  (or several) onto every page — for hot lists, denormalize (extended
  reference) or use one `$lookup`.
- `populate` needs a declared `ref` and matching id types. Codebases using
  bare `String` ids without `ref` can't populate at all — there, cross-
  collection reads are manual second queries; don't bolt `populate` on, fix
  the reference typing first if population is actually needed.

## Concurrency: `versionKey` vs `optimisticConcurrency`

Default `__v` only increments on array-path modifications — it is **not**
general optimistic locking. For real OCC enable the schema option
`optimisticConcurrency: true` (save() then guards on the version) or guard
updates explicitly (`findOneAndUpdate({ _id, status: expected }, ...)` —
state-machine transitions encoded in the filter). `findOneAndUpdate`-style
writes bypass version checks entirely — they are atomic single operations;
prefer encoding the precondition in the filter.

## Version migration gotchas (6 → 7 → 8 → 9)

Check the installed major before advising — these change what "correct" is:
- **7:** `strictQuery` flips to false (above); callbacks removed;
  `remove()` gone → `deleteOne()/deleteMany()`.
- **8:** `count()` removed → `countDocuments()`; `findOneAndRemove` gone;
  `rawResult` → `includeResultMetadata`; document `deleteOne()` returns a
  Query; driver v6 (`ObjectId` rejects 12-char strings).
- **9 (current major):** legacy `next()`-callback middleware removed (async
  functions only); **update pipelines (array-form updates) throw unless
  opted in** (`updatePipeline: true` per query or globally) — Mongoose
  doesn't cast pipeline updates, so review them extra carefully where
  enabled; `background` index option removed; driver v7; Node ≥20.19.
  TypeScript: `FilterQuery` → `QueryFilter`.

## Typegoose

Same engine, class syntax: `@prop()` fields, `@index()` class decorators,
`getModelForClass()`. Everything above applies verbatim. Detection: schema
layer lives in `*.model.ts` classes — searching only `*.schema.ts` misses it.
Watch for conditionally-applied `@index()` decorators (env-gated indexes):
the decorator only declares; production truth is still the migration layer.

## @nestjs/mongoose

- Wiring: `MongooseModule.forRoot[Async]()` + `forFeature([{ name, schema }])`,
  inject with `@InjectModel(X.name)`. Schemas from classes via
  `SchemaFactory.createForClass()` under `@Schema()`/`@Prop()` decorators —
  `@Prop({ index: true, unique: true })` carries the same
  index-not-validator caveats as raw Mongoose.
- Transactions: inject the connection (`@InjectConnection()`), then
  `connection.startSession()` / `session.withTransaction(...)` — and pass
  `{ session }` to every operation inside (`transactions.md`).
- Multiple connections (named `forRoot` registrations) are easy to
  mis-wire: `@InjectModel(X.name, CONNECTION_NAME)` must name the right one.
- Not every Nest app uses `MongooseModule` — some hand-roll
  `mongoose.connect()` in a provider factory; find the connection setup
  before assuming where options like `autoIndex` live.
