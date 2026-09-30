# Transactions, Locking, Isolation

The one universal rule: **keep transactions short**. A transaction held open
across a network round-trip, an external API call, or user think-time is the
single most common cause of both lock contention and cleanup/bloat problems
(MVCC engines cannot reclaim row versions a live transaction might still see).

## Isolation levels — what you actually get

| Level | Dirty read | Non-repeatable read | Phantom | Serialization anomaly | App must retry? |
|---|---|---|---|---|---|
| Read Committed | No | Possible | Possible | Possible | No |
| Repeatable Read | No | No | No (PG) / mostly (MySQL) | Possible | Yes |
| Serializable | No | No | No | No | Yes |

**Defaults differ — this bites when porting assumptions:**

- **Postgres**: Read Committed. Each *statement* gets a fresh snapshot — two
  SELECTs in one transaction can see different data.
- **MySQL/InnoDB**: **Repeatable Read** (stronger default than Postgres),
  implemented with **gap/next-key locks**, not pure MVCC — different anomaly
  and deadlock behavior; see `mysql.md`.
- **SQL Server**: Read Committed, but *lock-based* (readers block writers)
  unless `READ_COMMITTED_SNAPSHOT` (RCSI) is on — see `sqlserver.md`.
- **SQLite**: Serializable by nature (single writer, file-level locking).

**Repeatable Read / Serializable [PG] require retry logic**: concurrent
conflicting writes raise `could not serialize access due to concurrent update`
(SQLSTATE 40001) — the application must catch and retry the *whole
transaction* with backoff. Adopting a stricter level without retry handling
trades silent anomalies for user-visible errors.

## Deadlock debugging

A deadlock is almost always **inconsistent lock-acquisition order** across two
code paths. The durable fix is standardizing the order (e.g. always update
rows in ascending PK order; always lock parent before child), not retrying
harder.

- **Postgres**
  - Turn on `log_lock_waits = on` — logs any wait > `deadlock_timeout`
    (default 1s); shows contention *before* an actual deadlock.
  - Live: `pg_blocking_pids(pid)` for who blocks whom; `pg_locks` joined to
    `pg_stat_activity` for the full picture.
  - On a deadlock, the error `DETAIL` prints the whole wait-for cycle —
    process, lock mode held, mode wanted, blocking PID. Read it; it names the
    two code paths to reorder.
- **MySQL/InnoDB**
  - `SHOW ENGINE INNODB STATUS` → `LATEST DETECTED DEADLOCK`; set
    `innodb_print_all_deadlocks=ON` to log all of them.
  - InnoDB-specific causes beyond lock order: **gap locks** under Repeatable
    Read — a range scan on a poorly-indexed column locks the whole key range
    and deadlocks with concurrent inserts into that gap;
    `INSERT ... ON DUPLICATE KEY UPDATE` takes gap + record locks. A missing
    index makes InnoDB lock far more rows/gaps than necessary — **adding the
    index is often the actual deadlock fix.**
- **SQL Server** — deadlock graph via Extended Events
  (`system_health` session captures them by default); same lock-order
  discipline applies.

## Long-running transactions block cleanup (the bloat spiral)

MVCC engines keep old row versions until no live snapshot can see them.
**[Postgres]** the *xmin horizon* — held back by any long-open transaction, an
`idle in transaction` session, a stale replication slot, or an orphaned
prepared transaction — prevents VACUUM from reclaiming dead tuples
**system-wide**, even when autovacuum runs on schedule.

- Symptom: bloat grows although autovacuum is active; `n_dead_tup` climbs in
  `pg_stat_user_tables` and VACUUM reclaims nothing.
- Find it: `SELECT pid, state, xact_start, query FROM pg_stat_activity WHERE
  xact_start IS NOT NULL ORDER BY xact_start LIMIT 10;`
- Fix: kill/commit the offender; set `idle_in_transaction_session_timeout` as
  a backstop; audit ORM/request middleware that opens a transaction per
  request and holds it across slow work.

[MySQL] the analogue is purge lag / undo-log growth under old Repeatable Read
snapshots; [SQL Server] version-store growth under snapshot isolation. The
rule generalizes: *a long-open transaction prevents cleanup of every row
version it might still see.*

## Patterns worth knowing

- **External call + local transaction**: an HTTP/identity-provider call cannot
  join a DB transaction. Do the external call first, then the transaction; on
  transaction failure run an idempotent compensating action. Never hold a
  transaction open while awaiting the network.
- **Transactional outbox**: "write a row AND notify something" = enqueue the
  job/message in the *same transaction* as the write; a separate worker
  delivers it. Avoids the half-committed state of write-then-publish.
- **`SELECT ... FOR UPDATE SKIP LOCKED`** [PG, MySQL 8+]: the correct primitive
  for job-queue workers competing for rows — each worker locks a disjoint set
  instead of serializing on the head row.
- **Lock timeouts**: set `lock_timeout` [PG] / `innodb_lock_wait_timeout`
  [MySQL] in interactive/API paths so a stuck lock fails fast instead of
  piling up connection-pool waiters.

Sources: postgresql.org (transaction-iso, lock monitoring wiki) · incident.io &
cybertec-postgresql.com (deadlock debugging) · citusdata.com & pganalyze.com
(autovacuum, xmin horizon) · dev.mysql.com (InnoDB locking, deadlocks).
