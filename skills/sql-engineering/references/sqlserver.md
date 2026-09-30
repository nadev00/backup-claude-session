# SQL Server — Engine-Specific Traps & Tools

## Traps that change answers

- **Parameter sniffing.** The signature SQL Server mystery: the same query is
  fast in SSMS and slow in the app (or alternates fast/slow). A cached plan
  compiled for one parameter's cardinality is reused for a very different
  one. Diagnose by comparing plans in Query Store for the same query text.
  Fixes, least to most invasive: `OPTION (RECOMPILE)` on the statement,
  `OPTIMIZE FOR` a representative value, rewriting to avoid wildly-skewed
  parameters, Parameter Sensitive Plan optimization (2022+). Note SSMS vs app
  can also differ via `SET ARITHABORT` defaults — same root cause family.
- **Default READ COMMITTED is lock-based** — readers block writers and vice
  versa, unlike Postgres/MySQL MVCC. `ALTER DATABASE ... SET
  READ_COMMITTED_SNAPSHOT ON` (RCSI) switches to row-versioning (tempdb
  version store) and removes most reader/writer blocking. Many "deadlock"
  reports on SQL Server are actually this blocking behavior.
- **`NOLOCK` is not a performance hint** — it's READ UNCOMMITTED: dirty reads,
  double-reads, skipped rows. If it "fixes" a problem, the real fix is RCSI or
  proper indexing.
- **Clustered index choice = physical row order** (like InnoDB): default PK is
  clustered; random GUID keys fragment — use `NEWSEQUENTIALID()`, an identity
  column, or UUIDv7-style keys. Every nonclustered index carries the
  clustering key.
- **FK columns are not auto-indexed** — same manual rule as Postgres
  (`indexing.md`).
- **Filtered indexes** (`CREATE INDEX ... WHERE deleted_at IS NULL`) are the
  partial-index equivalent — with a quirk: queries must not depend on
  session `SET` options that conflict, and parameterized predicates often
  can't match the filter; verify usage in the plan.

## Reading SQL Server plans

- Actual Execution Plan (SSMS/ADS), or `SET STATISTICS IO, TIME ON` for
  logical reads — logical reads are the most stable tuning currency.
- Read right-to-left, bottom-to-top; thick arrows = row volume.
- Red flags: Clustered Index *Scan* on a large table (≈ seq scan), Key Lookup
  with high executions (missing covering columns — add `INCLUDE`), Sort or
  Hash spills (warning icons; tempdb spills), big estimate-vs-actual gaps
  (statistics), implicit conversion warnings (`CONVERT_IMPLICIT` — the
  type-mismatch trap; fix the parameter/column type, especially
  `varchar` column vs `nvarchar` parameter, which kills the index).
- **Missing-index hints are leads, not commands**: they over-suggest, ignore
  existing near-identical indexes, and never consider write cost. Merge and
  verify manually.

## Tools

- **Query Store** (`ALTER DATABASE x SET QUERY_STORE = ON`) — plans + runtime
  stats over time, plan regression detection, plan forcing. The starting
  point for any slow-query hunt (2016+).
- DMVs: `sys.dm_exec_query_stats` (cache), `sys.dm_db_index_usage_stats`
  (unused indexes), `sys.dm_db_missing_index_details` (with the caveat above),
  `sys.dm_tran_locks` (live locks).
- Deadlocks: the default `system_health` Extended Events session already
  captures deadlock graphs — retrieve them there before adding tooling.
- Statistics: `UPDATE STATISTICS t` / auto-update is sampled and lags on big
  tables — big estimate gaps often just need a stats refresh with `FULLSCAN`.

Sources: learn.microsoft.com (query store, missing indexes,
parameter-sensitive plans, RCSI) · sommarskog.se ("Slow in the Application,
Fast in SSMS").
