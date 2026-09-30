# Debugging Slow Queries — The Workflow

Always this shape, whatever the engine:

```
Symptom (slow endpoint, user complaint, high DB CPU)
  → 1. IDENTIFY the offending query (stats, not vibes)
  → 2. GET THE REAL PLAN (EXPLAIN ANALYZE or equivalent)
  → 3. READ THE PLAN (find the actual bottleneck node)
  → 4. FIX (statistics → index → rewrite → config → schema)
  → 5. VERIFY (re-run the plan; confirm shape changed AND time dropped)
```

Skipping step 1 (guessing which query) or step 5 (assuming the fix worked) is
where most tuning efforts fail.

## Step 1 — Identify the query

Don't optimize the query you *suspect*; find the one the data indicts.

- **Postgres** — `pg_stat_statements` (needs
  `shared_preload_libraries='pg_stat_statements'` + `CREATE EXTENSION`):

  ```sql
  SELECT query, calls, mean_exec_time, total_exec_time, rows
  FROM pg_stat_statements
  WHERE calls > 10
  ORDER BY total_exec_time DESC LIMIT 20;
  ```

  Sort by `total_exec_time` for best aggregate ROI; by `mean_exec_time` (with a
  `calls` floor) for individually-slow queries.
- **MySQL** — slow query log (`slow_query_log=ON`; `long_query_time` default
  10s is far too high — use 0.5–2s), analyzed with `pt-query-digest`, or query
  `performance_schema.events_statements_summary_by_digest` directly.
- **SQL Server** — Query Store (`ALTER DATABASE ... SET QUERY_STORE = ON`):
  "Top Resource Consuming Queries", persists across restarts.
- **SQLite** — no built-in stats store; instrument at the application layer.
- **ORM codebases** — enable query logging first. The slow "query" may be N
  queries (N+1), and the SQL the ORM generates is the thing to EXPLAIN.

## Step 2 — Get the real plan

- **Postgres** — `EXPLAIN (ANALYZE, BUFFERS) <query>`. Always include
  `BUFFERS`. Use the real parameter values — they change the plan. `ANALYZE`
  *executes* the query: for DML, wrap in `BEGIN; ... ROLLBACK;`. For complex
  plans, paste into explain.depesz.com or pgMustard.
- **MySQL** — `EXPLAIN ANALYZE` (8.0.18+, actual timings) or
  `EXPLAIN FORMAT=TREE` (readable) / `FORMAT=JSON` (full detail).
- **SQL Server** — Actual Execution Plan in SSMS, or `SET STATISTICS IO, TIME
  ON`. Read the plan right-to-left, bottom-to-top; thick arrows = many rows.
- **SQLite** — `EXPLAIN QUERY PLAN <query>`: `SCAN` = full scan,
  `SEARCH` = index-assisted. No timings — pair with `.timer on`.

## Step 3 — Read the plan: red flags in priority order

1. **Estimate vs actual rows off by orders of magnitude** — the most reliable
   signal. The planner's join and scan choices are built on that estimate; if
   it's wrong, everything downstream is suspect.
   *Fix first:* `ANALYZE <table>` (PG) / `ANALYZE TABLE` (MySQL) / update
   statistics (MSSQL). For persistently skewed columns [PG]:
   `ALTER TABLE t ALTER COLUMN c SET STATISTICS 1000` (default 100).
2. **Full scan where you expected an index** — `Seq Scan` (PG), `type: ALL`
   (MySQL), `Table Scan` (MSSQL), `SCAN` (SQLite). Check: does a usable index
   exist? Is the predicate sargable (no wrapped column, no type mismatch — see
   `query-patterns.md`)? Note: a seq scan over a small table or an unselective
   predicate (returning >~10% of rows) is often the *correct* plan — don't
   fight the planner without checking selectivity.
3. **Large `Rows Removed by Filter`** (PG) / low `filtered %` (MySQL) — the
   index found far more rows than the query kept. A predicate you assumed was
   narrowing the index walk is a per-row filter. Fix: composite index
   reordering or a new index (see `indexing.md`).
4. **Nested Loop over a huge outer set** — check `loops=N`; the *true* cost of
   an inner node is `actual time × loops`. A fast-looking per-loop time with
   `loops=100000` dominates the runtime. Usually a missing index on the inner
   side, or a bad row estimate made nested loop look cheap.
5. **Sort/hash spilling to disk** — [PG] `Sort Method: external merge Disk:
   NkB` (vs `quicksort Memory`), Hash with `Batches > 1`; [MySQL]
   `Using filesort` + `Using temporary` in `Extra`. Fix: an index matching the
   `ORDER BY`/`GROUP BY`, reduce the row set earlier, or raise `work_mem`
   [PG] — memory config last, it masks problems that return at scale.
6. **[PG] `Index Only Scan` with high `Heap Fetches`** — the visibility map is
   stale (recent writes); the "index-only" scan is paying heap trips anyway.
   Vacuum needs to catch up; not an indexing problem.
7. **[MSSQL] Missing-index hints and parameter sniffing** — green hints are
   leads, not commands: verify selectivity, merge overlapping suggestions.
   Same query alternating fast/slow with different parameters = parameter
   sniffing; see `sqlserver.md`.

## Step 4 — Fix, in likely order of ROI

1. Refresh statistics (cheap; sometimes the whole fix).
2. Add or reorder an index — equality-then-range composite (`indexing.md`).
3. Rewrite the predicate to be sargable — unwrap the column, `NOT IN` →
   `NOT EXISTS`, `OR` → `UNION`, kill the correlated subquery
   (`query-patterns.md`).
4. Covering/partial index to reach an index-only scan.
5. Memory/config tuning — only after query and index fixes are exhausted.
6. Schema change (denormalized read model, materialized view) — last resort,
   highest carrying cost.

## Step 5 — Verify

Re-run the same EXPLAIN ANALYZE. Confirm:
- the plan **shape** changed (e.g. Seq Scan → Index Scan; the spill is gone) —
  not just different numbers on the same shape;
- wall-clock time dropped **on realistic data volume** — a warm-cache win on a
  10-row dev table proves nothing;
- no regression on the write path if you added an index (that table's
  INSERT/UPDATE cost just went up).

State the before/after numbers when reporting the fix.

Sources: postgresql.org (using-explain, pg_stat_statements, planner-stats) ·
wiki.postgresql.org "Slow Query Questions" · dev.mysql.com (EXPLAIN output) ·
percona.com (pt-query-digest) · sqlite.org (eqp) · learn.microsoft.com
(missing indexes, parameter-sensitive plans).
