---
name: sql-engineering
description: >
  Use when writing, reviewing, optimizing, or debugging SQL in any codebase —
  raw SQL, an ORM (Prisma, TypeORM, ActiveRecord, Django, Hibernate, Eloquent),
  or a query builder (Kysely, Knex, jOOQ, SQLAlchemy). Covers PostgreSQL, MySQL,
  SQLite, and SQL Server. Trigger on: slow queries or slow endpoints backed by a
  database, EXPLAIN / execution plans, adding or reviewing indexes, migrations
  that add columns/constraints/indexes, pagination, N+1 problems, deadlocks or
  lock contention, transaction isolation, schema design, choosing column types
  or primary keys, and any "why is the database slow" investigation — even when
  the user never says the word "SQL".
---

# SQL Engineering

Make the database do the work, give the planner what it needs, and prove every
claim with a plan. That is the whole discipline; the rest is detail.

## Step 0 — Adapt to the codebase (always first)

SQL advice aimed at the wrong engine or the wrong layer is worthless. Before
diagnosing or writing anything, establish three facts — but scale the effort:
when the engine and access layer are already stated in the conversation or
visible in one config file, Step 0 is thirty seconds, not a codebase survey.

1. **Identify the engine and version.** Check config (`DATABASE_URL`,
   docker-compose, ORM datasource), migration syntax, or ask. The engines differ
   in load-bearing ways: FK auto-indexing, default isolation level, partial
   index support, clustered vs heap storage.
2. **Identify the access layer.** Raw SQL, query builder, or ORM. An ORM user's
   "query" is the *generated* SQL — obtain it (query logging, ORM debug mode)
   before diagnosing. Never tune the ORM call syntax when the generated SQL is
   the problem, and never assume the ORM generates what you would have written.
3. **Find the existing conventions.** Migration tool, naming style, soft-delete
   pattern, existing indexes (`\d table`, `SHOW INDEX FROM t`,
   `information_schema`). Propose fixes in the codebase's own idiom — its
   migration format, its query-builder syntax — not loose SQL, unless raw SQL
   is the convention there.

## Mental model

- Tuning means giving the **planner** better information — indexes, fresh
  statistics, sargable predicates — so it can choose a cheap plan. It is never
  vague "making the DB faster".
- An **index is paid-for redundancy**: it buys reads with write amplification
  and storage, and can only be walked efficiently from its **leftmost columns
  inward**. That single fact explains composite column order, why a function or
  cast on a column kills index use, and why `LIKE '%term'` cannot seek.
- The highest-value signal in any plan: **estimated rows vs actual rows**. An
  orders-of-magnitude gap means the planner is flying blind (stale statistics),
  and every downstream join/scan choice is suspect. Fix the estimate first.
- Never trust a fix you have not verified with a before/after plan
  (`EXPLAIN ANALYZE` or the engine's equivalent) on realistic data volume. A
  green test suite is not evidence of a performance fix.

## Where to go (read only what the task needs)

| Situation | Read |
|---|---|
| Query/endpoint is slow; "why is this slow" | `references/debugging.md` — the 5-step workflow |
| Writing or reviewing a query / ORM call | `references/query-patterns.md` — anti-pattern catalog |
| Designing, adding, or reviewing an index | `references/indexing.md` |
| Deadlocks, lock waits, isolation, long transactions | `references/transactions.md` |
| New tables, column types, keys, NULLs, soft delete | `references/schema-design.md` |
| Engine-specific traps for the detected dialect | `references/postgres.md` / `mysql.md` / `sqlite.md` / `sqlserver.md` |

Read **one** topic file — the row that matches the task. Add the dialect file
only when the answer depends on engine behavior: index/locking/DDL work,
migration review, or a perf diagnosis. Its traps (Postgres not auto-indexing FK
columns, InnoDB gap locks, SQL Server parameter sniffing) change *those*
answers; for routine query writing the short list below already covers the
portable rules. If the mental model and short list fully answer the question,
answer directly — opening references to confirm what you already know is cost,
not rigor.

## The short list

Rules that pay for themselves in every codebase. Full reasoning lives in the
reference files.

- Name columns; don't `SELECT *` in production code — it blocks index-only
  scans, over-fetches, and silently breaks callers when columns change.
- `NOT EXISTS`, not `NOT IN (subquery)` — one NULL in the subquery and `NOT IN`
  silently returns zero rows.
- Keyset pagination, not `OFFSET`, on anything that grows — OFFSET slows
  linearly with depth *and* skips/duplicates rows under concurrent writes.
- Keep the bare column on one side of every predicate
  (`created_at >= '2026-01-01' AND created_at < '2026-01-02'`, not
  `created_at::date = '2026-01-01'`) — or index the expression itself.
- Index every foreign-key column yourself on Postgres and SQL Server — they do
  not do it for you, and an unindexed FK turns parent deletes into full
  child-table scans.
- Composite indexes: equality columns first, then the (single) range column.
- Fix the join instead of adding `DISTINCT` — deduplicating output is a smell
  that the join cardinality is wrong.
- Keep transactions short; never hold one open across a network call or user
  think-time — it blocks cleanup (vacuum/purge) and holds locks.

## Output expectations

When proposing a performance fix, show: (1) the **diagnosis** — what the plan
said and why that node is the bottleneck; (2) the **fix** in the codebase's own
idiom (its migration tool, its ORM/builder syntax); (3) the **verification
step** the user can run to confirm. When reviewing SQL, name the specific
anti-pattern and give the rewrite — not generic advice.

The skill should add precision, not laps: one pass through the relevant
reference, one before/after verification per fix. Don't re-read files, re-derive
what Step 0 already established, or run extra confirmation rounds on a claim a
single plan already proves.
