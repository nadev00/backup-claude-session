# mongodb-engineering — Version Ledger

**Maintenance rule:** when MongoDB Server or Mongoose (or another ODM this
skill advises on) ships a new **major or minor** version: diff its release
notes against `references/`, update the inline version gates (`≥X.Y`
annotations), add a row to the ledger below, and re-run one eval from
`../mongodb-engineering-workspace/evals/` to confirm no regression. Patch
releases don't require a pass unless they change planner/index/transaction
behavior (it happens — e.g. 8.3.5's active-transaction limit, SERVER-108215).

Full research notes with source URLs:
`../mongodb-engineering-workspace/research/version-notes.md`.

## Ledger

| Date | Skill iteration | MongoDB server | Mongoose | Node driver | Notes |
|---|---|---|---|---|---|
| 2026-07-16 | iteration-1 (initial build) | 8.3-series stable (8.3.4; 8.3.5 upcoming). No 9.0 GA. | 9.7.4 (major 9 since 2025-11-21; 8.x still common in the wild) | 7.5.0 | Initial build. Official anti-pattern series now has 5 entries (older 6-item lists are stale). Watch: 8.3.5 adds a hard limit on active multi-document transactions (SERVER-108215); CWI bounds bugfix (SERVER-83322). |
| 2026-07-16 | iteration-2 (eval-trained) | unchanged | unchanged | unchanged | No upstream version change — skill-content refinement from iteration-1 eval gaps. SKILL.md edits: (1) "reference fields are never auto-indexed / no FK indexes" promoted to the short list; (2) Output expectations now require quoting `totalDocsExamined` vs `nReturned` in a diagnosis. Eval-1 re-run: 6/7 at lower cost (59.4k tok / 166s vs 61.6k / 197s); the promoted rule surfaced verbatim. Final trained scoreboard: 13/14 with_skill vs 11/14 without. Benchmark: `../mongodb-engineering-workspace/iteration-2/benchmark.md`; pre-edit snapshot: `../mongodb-engineering-workspace/skill-snapshot-iter1/SKILL.md`. |
