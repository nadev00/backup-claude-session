# Indexing Strategy

An index is paid-for redundancy: its own disk space, a copy of column data,
and maintenance work on every INSERT/UPDATE/DELETE touching its columns. Index
for the read patterns you can *observe* (slow-query stats, plans), never
defensively "just in case".

## B-tree mechanics — the one fact to internalize

A B-tree index is sorted by its column order and can only be walked
efficiently from its **leftmost (leading) columns inward**. An index on
`(a, b, c)` supports lookups on `(a)`, `(a, b)`, `(a, b, c)` — never on `b` or
`c` alone. This explains every rule below.

## Composite index column order

**Rule 1 — equality first, then the range.** Put every column tested with `=`
before any column tested with `>`, `<`, `BETWEEN`. Once the tree walk hits a
range predicate, later index columns stop narrowing the scan — they degrade
from *access predicates* (narrow the seek) to *filter predicates* (checked
per row).

```sql
-- Query: WHERE tenant_id = ? AND created_at BETWEEN ? AND ?

-- Incorrect: range column first — tenant_id becomes a per-row filter
CREATE INDEX orders_bad ON orders (created_at, tenant_id);

-- Correct: equality narrows the walk, then the range is one contiguous slice
CREATE INDEX orders_good ON orders (tenant_id, created_at);
```

**Rule 2 — lead with what your real queries can always supply.** A composite
index also serves prefix queries; `(tenant_id, created_at)` serves plain
`WHERE tenant_id = ?` too. Order for reuse across your actual query set.

**Diagnostic vocabulary:** in a plan, `Rows Removed by Filter` (Postgres) or a
big gap between rows examined and rows returned (MySQL) means a predicate you
assumed was narrowing the index is actually just a filter. Reorder or add an
index.

## Expression (function-based) indexes

When a query legitimately needs `LOWER(email)` or similar, index the
expression and use the *identical* expression in queries:

```sql
CREATE INDEX users_email_lower ON users (LOWER(email));   -- Postgres, SQLite native
```

- [MySQL 8.0.13+] `CREATE INDEX idx ON t ((LOWER(email)))` — note double parens;
  older versions: indexed generated column.
- [SQL Server] computed column + index on it.

## Covering indexes / index-only scans

If an index contains every column a query needs (predicates + output), the
engine answers from the index alone — no table visit per row. This is the
single biggest win available for hot, narrow queries.

```sql
-- Query: SELECT status, total FROM orders WHERE customer_id = ?
CREATE INDEX orders_cust_covering ON orders (customer_id) INCLUDE (status, total);  -- PG 11+ / SQL Server
-- MySQL/SQLite equivalent: put payload columns at the end of the key
CREATE INDEX orders_cust_covering ON orders (customer_id, status, total);
```

- [Postgres] verify with `Index Only Scan` in the plan, and watch
  `Heap Fetches: N` — high numbers mean the visibility map isn't set (recent
  writes, needs vacuum) and you're paying heap trips anyway.
- [MySQL/InnoDB] look for `Using index` in `Extra`. Secondary indexes
  implicitly include the PK columns.

## Partial indexes  [Postgres, SQLite; SQL Server: "filtered indexes"; MySQL: none]

Index only the rows that matter. Smaller index, cheaper writes, and the only
correct way to combine soft delete with uniqueness:

```sql
-- Unique among live rows only; soft-deleted emails can re-register
CREATE UNIQUE INDEX users_email_live_uq ON users (email) WHERE deleted_at IS NULL;
```

The query's WHERE clause must *logically imply* the index predicate or the
planner won't use it — queries must say `deleted_at IS NULL`, not something
merely compatible. Add the partial index in the same migration that introduces
the soft-delete column.

## Foreign keys are NOT auto-indexed  [Postgres, SQL Server]

Postgres and SQL Server do **not** create an index on the referencing (child)
column of a FK. Consequences of the missing index:

- Every `DELETE`/key-`UPDATE` on the parent scans the whole child table to
  check for orphans — a 100ms delete becomes minutes at scale.
- Parent→child joins can't seek.

**Rule: index every FK column explicitly, in the same migration that adds the
FK**, unless it's already the leading column of another index.
[MySQL/InnoDB auto-creates this index — the rule is satisfied for free there.]

## Primary key choice and clustered storage

- [MySQL/InnoDB, SQL Server clustered] the table *is* the PK B-tree. A random
  PK (UUIDv4) scatters every insert across the tree: page splits,
  fragmentation, order-of-magnitude insert slowdowns at scale. Use
  auto-increment/sequence — or time-sortable UUIDv7/ULID — as the clustered
  key; expose a random public UUID as a separate unique-indexed column if
  needed.
- [Postgres] tables are heaps, so the pressure is lower — but a random PK
  still bloats the PK index and hurts cache locality under heavy insert load.
  Same recommendation, weaker force.

## Over-indexing

Every index multiplies write cost: one logical INSERT = up to N+1 physical
writes with N indexes, and index pages compete with data pages for cache.
Periodically drop what's unused:

```sql
-- Postgres: indexes never scanned since stats reset
SELECT schemaname, relname, indexrelname, idx_scan
FROM pg_stat_user_indexes WHERE idx_scan = 0 ORDER BY relname;
```

Also drop *redundant* indexes: `(a)` is redundant when `(a, b)` exists.

Sources: use-the-index-luke.com (anatomy, concatenated keys, access vs filter
predicates, clustering, insert cost) · postgresql.org docs (index-only scans) ·
cybertec-postgresql.com & percona.com (FK indexing).
