# MySQL / InnoDB — Engine-Specific Traps & Tools

## Traps that change answers

- **The table IS the primary key.** InnoDB clusters rows in the PK B+-tree.
  Consequences:
  - Random PKs (UUIDv4) scatter inserts → page splits, fragmentation,
    order-of-magnitude insert slowdowns at scale. Use auto-increment or
    UUIDv7/ULID; expose a random public ID as a separate unique column.
  - Every secondary index implicitly stores the PK columns — a fat PK fattens
    *every* index; and a secondary-index lookup pays a second traversal
    through the PK tree unless the index covers the query
    (`Extra: Using index`).
- **Default isolation is REPEATABLE READ** (stronger than Postgres's default),
  implemented with **gap/next-key locks**: a range scan on a poorly-indexed
  column locks the whole key range and deadlocks with concurrent inserts into
  the gap. Missing indexes cause locking problems here, not just slow reads —
  InnoDB locks the rows it *scans*, not just the rows it matches. Switching a
  session/app to READ COMMITTED removes most gap locking if the semantics
  allow.
- **No partial indexes.** Emulate with an indexed generated column when the
  filtered subset is small, or accept a full index. Soft-delete uniqueness
  needs a different trick than Postgres: e.g. a generated column
  `email_live = IF(deleted_at IS NULL, email, NULL)` with a unique index
  (NULLs don't collide).
- **Functional indexes need MySQL ≥ 8.0.13** and double-paren syntax
  (`CREATE INDEX i ON t ((LOWER(email)))`); older versions: indexed generated
  column.
- **Silent type coercion.** MySQL happily compares string to number
  per-row — index dead, no error. Watch `utf8mb4` vs `utf8mb3`/collation
  mismatches across join columns: they also kill index use.
- **`ONLY_FULL_GROUP_BY`** is default-on in modern versions; legacy code
  selecting non-grouped columns breaks on upgrade.

## Reading MySQL plans

- `EXPLAIN ANALYZE` (8.0.18+) for actual timings; `EXPLAIN FORMAT=TREE` for
  readability.
- `type` column, best → worst: `const` > `eq_ref` > `ref` > `range` > `index`
  (full *index* scan — not good!) > `ALL` (full table scan).
- `Extra` red flags: `Using filesort` (no index satisfies ORDER BY),
  `Using temporary` (GROUP BY/DISTINCT needs a temp table) — both usually
  fixable with a composite index matching the group/sort columns.
  `Using index` is the *good* one (covering).
- `rows` × `filtered%` ≈ rows surviving the filter — a low `filtered%` on a
  big `rows` means the index isn't narrowing (see access-vs-filter predicates
  in `indexing.md`).

## Tools

- Slow query log: `slow_query_log=ON`, `long_query_time=0.5` (default 10s is
  useless), digest with `pt-query-digest`, or query
  `performance_schema.events_statements_summary_by_digest`.
- `SHOW ENGINE INNODB STATUS` → `LATEST DETECTED DEADLOCK`;
  `innodb_print_all_deadlocks=ON` to log every deadlock.
- `sys.schema_unused_indexes` — drop candidates.
- Online DDL: most index adds are `ALGORITHM=INPLACE, LOCK=NONE`; verify per
  operation before running against production.

Sources: dev.mysql.com (EXPLAIN output, InnoDB locking, deadlocks, online
DDL) · percona.com (pt-query-digest, UUID PK benchmarks).
