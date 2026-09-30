# Schema Design Pragmatics

Schema decisions are the expensive ones — cheap to make, costly to reverse on
a large live table. Optimize for the queries you'll actually run, and encode
invariants in the database, not just the application.

## NULL is a decision, not a default

Every column is explicitly `NOT NULL` (with a real default where one exists)
unless the value is *genuinely* optional in the domain. Nullable-by-default
pushes `IS NULL` checks into every consumer and silently breaks:

- `NOT IN` (one NULL → zero rows, see `query-patterns.md`),
- `COUNT(col)` vs `COUNT(*)`,
- unique constraints (NULLs don't collide with each other in standard SQL),
- planner selectivity estimates.

A cluster of columns that are only set together in one lifecycle state
(`completed_at`, `error_message`, …) is a hint they belong in a child table
keyed to the parent, not as a NULL-riddled wide row.

## Types

- **Narrowest correct type.** Index density is real: smaller keys = more
  entries per B-tree page = fewer I/Os. Don't default everything to
  `bigint`/`text`.
- **Money: `numeric`/`decimal`, never `float`/`double`** — binary floating
  point cannot represent decimal fractions exactly.
- **Dates/times: native types** (`date`, `timestamptz`), never strings —
  string dates silently break range predicates, sorting, and index use.
  [PG] prefer `timestamptz` over `timestamp` for anything user-facing.
- **Enum-like status columns**: whether you use a DB enum, a check constraint,
  or plain text + app enum, the *literals are load-bearing* the moment they
  appear in a partial-index predicate or CHECK constraint — renaming a member
  without recreating that index/constraint silently disables it. Code and
  migration move in the same commit.

## Keys and references

- **Surrogate PK**: sequence/auto-increment, or time-ordered UUIDv7/ULID. A
  random UUIDv4 as PK is expensive on clustered-storage engines
  (MySQL/InnoDB, SQL Server) and still bloats PK indexes on Postgres. If you
  need an unguessable public ID, add it as a separate unique-indexed column.
- **Prefer an FK to your own primary key over storing an external system's
  identifier in many tables** (`accepted_by → users.id`, not `vendor_user_id`
  scattered around) — typed joins, enforced integrity, and independence from
  the vendor's ID semantics.
- **Index every FK column in the same migration that adds the FK**
  [Postgres, SQL Server — not auto-created; see `indexing.md`].
- Actually declare the FK constraints. "The app enforces it" fails on the
  first out-of-band write, backfill script, or race.

## Normalization is a tradeoff, not a virtue

Normalize to eliminate real update anomalies — the same writable fact stored
twice. Stop before every read needs a 10-table join. Denormalize
*deliberately*, with a documented reason, for hot read paths — and prefer a
maintained read model (materialized view, projection table) over duplicating
writable facts.

## Soft delete

- Pair the `deleted_at` column with the **partial unique index** in the same
  migration (`CREATE UNIQUE INDEX ... WHERE deleted_at IS NULL` — see
  `indexing.md`), or soft-deleted rows will block re-registration / uniqueness
  forever.
- Every read path must filter the predicate; centralize it (a repository
  helper, an ORM default scope) rather than repeating it per query.
- Under joins, qualify the column (`orders.deleted_at IS NULL`) — the bare
  name is ambiguous once a second soft-deletable table joins in.

## Migrations on live tables

- Additive first: add nullable column → backfill in batches → add constraint.
  A `NOT NULL` + default on a huge table may rewrite/lock it depending on
  engine and version — check before running in production.
- [PG] `CREATE INDEX CONCURRENTLY` (no long write-lock; can't run inside a
  transaction). [MySQL] most index adds are online DDL (`ALGORITHM=INPLACE`).
- Destructive DDL (DROP COLUMN/INDEX) deserves a two-step deploy: stop using
  it, ship, then drop it — so a rollback of the code doesn't meet a missing
  column.

Sources: use-the-index-luke.com · cybertec-postgresql.com (FK indexing) ·
sqlservercentral.com (NULL vs NOT NULL) · postgresql.org docs (DDL, indexes).
