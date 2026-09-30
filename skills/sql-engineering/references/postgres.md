# PostgreSQL — Engine-Specific Traps & Tools

The deepest dialect here. Read alongside the topic files; this collects what
is *specifically Postgres*.

## Traps that change answers

- **FK columns are not auto-indexed.** The most consequential Postgres trap —
  full treatment in `indexing.md`. Index every FK column manually.
- **Index-only scans need the visibility map.** A covering index is not enough;
  pages must be marked all-visible by vacuum. `Heap Fetches: <big number>` in
  the plan = you're not getting the index-only benefit yet.
- **A long-open transaction stalls vacuum system-wide** (xmin horizon) — bloat
  grows even though autovacuum runs. Full treatment in `transactions.md`.
- **Casts land on the column side.** `text_col = 123` casts the *column* →
  index dead. Postgres is strict about cross-type comparisons; cast literals.
- **CTEs materialize only when multi-referenced** (PG ≥ 12); force with
  `MATERIALIZED` / `NOT MATERIALIZED`. Pre-12 "CTE = fence" advice is stale.
- **`count(*)` is not cheap.** MVCC means a full count visits rows. For "roughly
  how many": `SELECT reltuples::bigint FROM pg_class WHERE relname = 't'`.
- **DDL takes strong locks.** Prefer `CREATE INDEX CONCURRENTLY` on live tables
  (outside a transaction). Adding a column with a volatile default rewrites
  the table on old versions; plain `ADD COLUMN` is cheap.

## Postgres-only tools worth reaching for

- `EXPLAIN (ANALYZE, BUFFERS)` — the baseline diagnostic. Add `SETTINGS` to
  capture non-default planner config in the output.
- `pg_stat_statements` — aggregate query stats; the starting point of every
  slow-query hunt (`debugging.md` step 1).
- `pg_stat_user_indexes.idx_scan` — find never-used indexes to drop.
- `pg_stat_user_tables.n_dead_tup` — bloat pressure per table.
- `pg_blocking_pids(pid)`, `pg_locks` × `pg_stat_activity` — live lock chains.
- `ALTER TABLE t ALTER COLUMN c SET STATISTICS 1000` + `ANALYZE t` — per-column
  fix for chronic row-estimate errors on skewed columns.
- Extended statistics for correlated columns:
  `CREATE STATISTICS s (dependencies) ON city, zip FROM addrs;` — fixes the
  planner multiplying independent selectivities that aren't independent.

## Index types beyond B-tree (use when the shape fits)

| Type | Use for |
|---|---|
| GIN | `jsonb` containment (`@>`), arrays, full-text (`tsvector`) |
| GIN + `pg_trgm` | `LIKE '%term%'` / fuzzy match — the fix for leading wildcards |
| GiST | Ranges, geometry, exclusion constraints (`EXCLUDE USING gist`) |
| BRIN | Huge append-only tables queried by ranges of a naturally-ordered column (e.g. `created_at`) — tiny index |
| Hash | Equality-only, PG ≥ 10; rarely beats B-tree — measure first |

- **Partial indexes** (`WHERE deleted_at IS NULL`) and **covering indexes**
  (`INCLUDE (col)`) — see `indexing.md`.
- `jsonb`: index the *access patterns*, not the blob — a GIN index for
  containment, or an expression index on `(data->>'field')` for equality.

## Config quick sanity (defaults are tiny)

`shared_buffers` ~25% RAM · `effective_cache_size` ~75% RAM · `work_mem`
per-sort/hash per-node (raise carefully: multiplied by concurrency) ·
`random_page_cost` 1.1 on SSD (default 4.0 makes the planner over-fear index
scans). Config is the *last* lever — after statistics, indexes, and rewrites
(`debugging.md` step 4).

Sources: postgresql.org docs (indexes, using-explain, planner-stats,
transaction-iso) · wiki.postgresql.org · pgmustard.com (heap fetches) ·
cybertec-postgresql.com · pganalyze.com.
