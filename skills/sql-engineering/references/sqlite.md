# SQLite — Engine-Specific Traps & Tools

SQLite is an embedded library, not a server — different failure modes. It is
also far more capable than its reputation; most "SQLite is slow" reports are
configuration (journal mode, transactions-per-insert) rather than the engine.

## Traps that change answers

- **One writer at a time.** Writes lock the whole database file. Under
  concurrency: enable `PRAGMA journal_mode=WAL;` (readers no longer block the
  writer, and vice versa) and set `PRAGMA busy_timeout = 5000;` so contending
  writers wait instead of instantly failing with `SQLITE_BUSY`.
- **Autocommit murders bulk inserts.** Each bare INSERT is its own
  transaction (an fsync each). Wrap batches in `BEGIN ... COMMIT` — the
  difference is ~100x, and it's the #1 SQLite performance question.
- **Flexible typing.** Unless the table is `STRICT` (3.37+), SQLite stores
  whatever you insert — `'123'` into an INTEGER column, dates as any string.
  Type-mismatch bugs surface as wrong comparisons, not errors. Prefer
  `STRICT` tables for new schemas; store dates as ISO-8601 TEXT, unix epoch
  INTEGER, or julian REAL — consistently.
- **Foreign keys are OFF by default.** `PRAGMA foreign_keys = ON;` per
  connection, or constraints silently don't enforce. FK columns are also not
  auto-indexed — same manual-index rule as Postgres.
- **`WITHOUT ROWID` tables** cluster by PK (like InnoDB) — good for lookup
  tables keyed by a natural non-integer key; the default rowid table is
  usually right otherwise.
- Expression and partial indexes ARE supported (3.9+ / 3.8+) — same patterns
  as Postgres (`indexing.md`), including the soft-delete partial unique index.

## Reading SQLite plans

- `EXPLAIN QUERY PLAN <query>` — high-level only, no timings:
  - `SCAN t` = full table scan; `SEARCH t USING INDEX ...` = index-assisted.
  - `USING COVERING INDEX` = the good covering case, no table lookups.
  - `USE TEMP B-TREE FOR ORDER BY` = the filesort analogue — an index matching
    the ORDER BY removes it.
- No aggregate query-stats store — instrument at the application layer;
  in the shell, `.timer on` for wall-clock per statement.
- `ANALYZE;` populates planner statistics (`sqlite_stat1`) — run it after bulk
  loads; the planner is noticeably better informed with it.

## Maintenance

- `PRAGMA optimize;` on connection close (runs ANALYZE when worthwhile).
- `VACUUM;` rebuilds the file to reclaim space after large deletes (blocking;
  needs free disk ≈ database size).
- Backups: use the online backup API or `VACUUM INTO 'file'` — never copy the
  file of a live database mid-write.

Sources: sqlite.org (eqp, queryplanner, optoverview, wal, stricttables, lang_analyze).
