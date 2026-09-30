# Transactions, Sessions, and Concerns

## Single-document atomicity is the primary tool

Every write to one document — however many fields, array elements, and
embedded docs it touches — is already atomic. MongoDB's first answer to "I
need a transaction" is **restructure so the invariant lives in one
document** (`schema-design.md`). Reaching for multi-document transactions to
stitch together a schema that scattered one logical fact across collections
is treating the symptom.

Legitimate multi-document cases exist: cross-collection invariants that
genuinely can't be embedded — the classic being double-entry postings
(debit + credit must commit together), or a state change plus an outbox
record.

## Mechanics

Requirements: replica set (≥4.0) or sharded cluster (≥4.2) — **never a
standalone `mongod`** (a single-node replica set works for dev). Version
gates that matter: `$lookup` targeting a sharded collection inside a
transaction ≥8.0; 8.3.5 introduces a hard limit on concurrently active
transactions (SERVER-108215) — one more reason they are not a default tool.

Use the callback API — it handles retries of transient errors and commit
retries for you:

```js
await session.withTransaction(async () => {
  await Debit.create([{ ... }],  { session });
  await Credit.create([{ ... }], { session });
});  // retries TransientTransactionError / UnknownTransactionCommitResult
```

Every operation inside must pass the `session` explicitly — an un-sessioned
write inside the callback silently runs *outside* the transaction. That is
the most common transaction bug in ODM code.

Keep transactions **short**:
- Default lifetime is 60s (`transactionLifetimeLimitSeconds`) — then the
  server kills it.
- An open transaction pins its snapshot in the WiredTiger cache and holds
  document locks — long transactions degrade the whole node, not just the
  caller.
- **No external calls inside a transaction** — no HTTP, no queue publish, no
  identity-provider round-trip. Do the external call before or after; on
  failure, run an idempotent compensating action. (An orphaned external
  resource is recoverable; a transaction held open across a network stall is
  a cluster problem.) For "write a row and tell someone", write an outbox
  document in the same transaction and publish from a relay.
- Writes conflicting with a transaction abort it (`WriteConflict`) — the
  callback API retries, but a hot document under transactional contention is
  a design smell (see: invariant in one document).

## Write and read concerns

- **Write concern** — how many nodes acknowledge: default `w: majority`
  since 5.0 (survives failover; watch the arbiter edge case where the
  default falls back to `w:1`). `w: 1` is faster and can lose acknowledged
  writes on failover — a deliberate choice for low-value data only.
- **Read concern** — what you're allowed to see: `local` (default, may be
  rolled back), `majority` (durable), `snapshot` (in transactions),
  `linearizable` (single-document, real-time guarantee, expensive).
- **Read preference** — *which node*: secondary reads are **stale reads**,
  full stop. Fine for analytics/reporting tolerance; wrong for
  read-your-own-write flows. For those, primary reads — or causal
  consistency sessions (`startSession({ causalConsistency: true })`) which
  order reads after your own acknowledged writes even across nodes.

## Retryable writes

On by default in modern drivers: single-document writes are retried once
across transient network errors/failovers safely (server dedupes by
transaction number). It does **not** make your *application logic*
idempotent — a retried "insert order" API call is still your duplicate to
prevent (unique index on an idempotency key).
