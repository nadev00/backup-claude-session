# Section catalogue

The page reads top-down as an inverted pyramid: a reviewer who stops after the verdict still has the main point, and every later section is proof for something said above it. Keep each section only if it has real content for this change; drop the rest and renumber.

Sources for every "why" below are in `sources/research-2026-11-13.md` (section 1, 3 and 6 there).

## Order and purpose

| # | Section | Always? | What goes in it | Why a reviewer needs it |
|---|---|---|---|---|
| 0 | Header strip | yes | Ticket, epic, PR link, branch, commits, base sha, date (ISO) | Ties every number to a code state. Google CL guide: the first line must stand alone. |
| 0 | Verdict card | yes | Which criteria are met; what still needs a human before merge; one plain sentence of the change; where numbers come from and what was not measured | NN/g inverted pyramid. The "not measured" line is the trust anchor. |
| 1 | Why this ticket | yes | 2 to 3 sentences of context, acceptance criteria as written, 2 to 4 concrete problems with the evidence that showed them | Rust RFC "Motivation", KEP "Motivation". Without the why, a reviewer can only judge style. |
| 2 | Numbers at a glance | if anything was counted | 3 to 6 stat tiles: before, after, unit, scope | Each tile pairs the absolute before and after. Never a bare percent. |
| 3 | Review feedback and what we did | if there was a review round | Reviewer's point (close to their words), what changed, link to proof, status word | Lets the reviewer re-review only the delta. Open points say "Ask NAME". |
| 4 | One flow, before and after | if the change is about how many things happen per request/job | Two numbered lists side by side, tagged leak / duplicate / ok, with a total line | The "N lines become 1" story (Stripe canonical log lines, Honeycomb wide events). |
| 5 | One record, before and after | if a data shape changed (log line, API response, event, DB document) | Two code blocks with removed lines and added lines highlighted | Real output beats prose. Say which side is real and which is reconstructed. |
| 6 | Acceptance criteria and proof | yes | Criterion, change, proof, residual risk, status. Plus a row for scope not in the ticket | Traceability matrix both ways: criteria without proof, and changes without a criterion. |
| 7 | Chart of a measured pattern | if there is a before/after count across 3+ categories | Dumbbell from `scripts/dumbbell.py`, with table view | Visual scan of where the change landed. Table is the accessible twin. |
| 8 | Decisions | if alternatives were weighed | We chose / over / because | ADR "Decision" and "Consequences". Stops "why not X" threads. |
| 9 | Files by group | yes | `<details>` per group, one line per file. First group open | Size and shape of the diff. Google: separate refactor from behaviour change. |
| 10 | Not done, open questions | yes, even if short | Item, why open, next step with owner and default, status | Shape Up no-gos, PEP Open Issues. A visible "Not verified" beats a clean table that hides it. |
| 11 | Risk and rollback | if it ships to prod | Risk, how we would notice, what to do; then one rollback sentence | KEP "Risks and Mitigations" and "Rollback". |
| 12 | Check it yourself | yes | Exact commands that regenerate every number, expected output, known false positives | Reproducibility. Google: descriptions drift from code. |
| 13 | Method footer | yes | Code state, date, what was measured, read from code, not measured | Makes the page's own limits explicit. |

## Writing rules per section

- **Verdict**: state the outcome first, then the gaps. Name blockers by what they are ("the New Relic fix is not committed"), not "a few items remain".
- **Stat tiles**: label says what is counted and the unit. `.from` holds the before value (CSS prints "was "). The note gives scope or the command. Avoid a tile whose before value is unknown.
- **Feedback table**: quote or closely paraphrase the reviewer. If you disagree, say what you did instead and why, with the trade-off. Never mark a disagreement "Done".
- **Flow**: each line is a real message name or step from the code. Tag every before line that is a problem (`leak`, `dup`), every after line with what it carries (`ok`). End each side with a bold total.
- **Record**: wrap the changed lines in `<span class="del">` or `<span class="add">`; the closing tag goes right before the next line's leading spaces so the block stays one line per row. Keep values synthetic. Generate the after side by running the real code on a fixture when you can, and say so.
- **Criteria**: status words are "Met", "Met in code, prod not measured", "Partly met", "Not met". Proof names a test file or test name, a command, or a scan diff.
- **Open items**: every row has a next step and, where someone must decide, the person or role. Use `b-risk` with the `!` icon only for things that block merge or are accepted risks.
- **Rollback**: one sentence on how, and what a revert brings back (including bad things like old leaks).
- **Footer**: separate measured, read from code, and not measured. This is the honest-cost line reviewers look for.
