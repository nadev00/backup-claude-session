# Query Anti-Pattern Catalog

Each entry: why it hurts, then the rewrite. All are universal unless flagged
with a dialect. When reviewing code, cite the pattern by name.

## Quick table

| Anti-pattern | Why it hurts | Fix |
|---|---|---|
| `SELECT *` | Blocks index-only scans; over-fetches; breaks callers on schema change | Name the columns |
| N+1 queries | 1 query becomes 1+N round trips | Eager load / `JOIN` / batch `IN` |
| `NOT IN (subquery)` on nullable column | One NULL → whole query silently returns 0 rows | `NOT EXISTS` |
| Correlated subquery at scale | Executes once per outer row | `JOIN`, window function, or lateral join |
| `DISTINCT` to hide duplicates | Masks broken join cardinality; adds a sort/hash | Fix the join predicate |
| `UNION` when `UNION ALL` works | Implicit DISTINCT (sort/hash) over combined set | `UNION ALL` unless dedup is required |
| Function/cast wrapping an indexed column | Predicate becomes non-sargable → scan | Rewrite bare-column, or expression index |
| Type mismatch (`text_col = 123`) | Forces a cast on the column side → index unusable | Cast the literal, never the column |
| `OR` across different columns | Planner often can't combine per-column indexes | `UNION ALL` of two selective queries; verify with EXPLAIN |
| Leading wildcard `LIKE '%term'` | No fixed prefix → B-tree can't seek | Trigram/full-text index |
| `OFFSET n` deep pagination | Generates and discards all skipped rows; skips/dups under writes | Keyset pagination (below) |
| Filtering in application code | Ships 10k rows to keep 10 | Push filter/aggregate/limit into SQL |

## The ones that silently return wrong answers

### `NOT IN` + NULL

If the subquery result contains even one `NULL`, `NOT IN` evaluates to
`UNKNOWN` for every row: zero rows returned, no error, no warning.

```sql
-- Incorrect: returns 0 rows if any orders.user_id is NULL
SELECT * FROM users WHERE id NOT IN (SELECT user_id FROM orders);

-- Correct: NOT EXISTS is NULL-safe and usually plans better
SELECT * FROM users u
WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.user_id = u.id);
```

Default to `NOT EXISTS` for subqueries. If `NOT IN` must stay, add
`WHERE user_id IS NOT NULL` inside the subquery.

### OFFSET pagination

Two independent problems: (1) the DB must generate and discard every skipped
row, so page 500 costs 500× page 1; (2) concurrent inserts/deletes shift row
positions between requests → users see skipped or duplicated rows.

```sql
-- Incorrect: cost grows with depth; unstable under writes
SELECT * FROM orders ORDER BY id DESC LIMIT 20 OFFSET 9980;

-- Correct (keyset/seek): client passes back the last id it saw
SELECT * FROM orders WHERE id < :last_seen_id ORDER BY id DESC LIMIT 20;
```

Requires a unique, indexed, totally-ordered key — use a tuple for non-unique
sort columns: `WHERE (created_at, id) < (:last_ts, :last_id) ORDER BY
created_at DESC, id DESC`. Tradeoff: no jump-to-page-N; fine for infinite
scroll and "next" buttons. ORM pagination helpers usually default to OFFSET —
don't accept the default on a growing table.

## The ones that defeat indexes

### Wrapped columns (non-sargable predicates)

Any function, expression, or implicit cast on the *column side* makes the
predicate opaque to the planner.

```sql
-- Incorrect: function on column → seq scan
SELECT * FROM events WHERE date_trunc('day', created_at) = '2026-01-01';
SELECT * FROM users WHERE UPPER(email) = 'A@B.COM';

-- Correct: bare column, range form
SELECT * FROM events
WHERE created_at >= '2026-01-01' AND created_at < '2026-01-02';

-- Or, when the expression is genuinely needed: index the expression
CREATE INDEX users_email_lower ON users (LOWER(email));
SELECT * FROM users WHERE LOWER(email) = 'a@b.com';  -- must match exactly
```

Same trap via type mismatch: comparing a `text`/`varchar` column to an integer
literal casts the *column* in Postgres. Cast the literal instead.

### `OR` across columns

```sql
-- Often can't use either index efficiently:
SELECT * FROM tickets WHERE assignee_id = 7 OR reporter_id = 7;

-- Rewrite as UNION of two index-friendly branches:
SELECT * FROM tickets WHERE assignee_id = 7
UNION
SELECT * FROM tickets WHERE reporter_id = 7;
```

Use `UNION ALL` + dedup key if rows can't overlap. Verify with EXPLAIN — the
rewrite only wins when each branch is selective and separately indexed.
(Postgres can sometimes handle OR via BitmapOr; check the plan before rewriting.)

## The ORM-shaped ones

### N+1 queries

The most common ORM performance bug: fetch a list, then one query per item for
its relations. Invisible in code review, obvious in query logs.

- Detect: query logging in dev, APM, or query-count assertions in tests.
- Fix: eager loading (`include` / `preload` / `joinedload` / `select_related`)
  or an explicit batch fetch (`WHERE id IN (...)`) — never a per-row query.
- Default to eager loading on any list/index endpoint from the start.

### Trusting generated SQL

ORMs hide the SQL, not the cost. When an ORM call is slow, log the generated
statement and EXPLAIN *that*. Common surprises: lazy-loaded relations firing in
loops, implicit `SELECT *`, OFFSET pagination defaults, missing composite-index
support for the generated WHERE order.

## CTE note (folklore check)

In modern engines a non-recursive CTE referenced once is inlined like a
subquery — no "optimization fence". A CTE referenced multiple times is
materialized once. [Postgres ≥12] force either with `MATERIALIZED` /
`NOT MATERIALIZED`. The "CTEs are always slow" advice is pre-2019 folklore;
verify with EXPLAIN instead of assuming either way.

Sources: use-the-index-luke.com (obfuscation, no-offset) · boringsql.com
(NOT IN null trap, CTEs) · cybertec-postgresql.com (OR→UNION rewrites).
