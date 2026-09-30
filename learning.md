# Learnings

Mistakes and corrections collected during sessions. Reviewed bi-weekly: each
entry is either promoted into a CLAUDE.md rule (global or project), kept for
the next review, or dropped. After promoting, run the doctor.

Entry format: what happened, the correct rule, proposed CLAUDE.md change,
status (open / promoted / dropped).

---

## 2026-09-28: Conventional Commits, ticket in scope and non-standard PR titles

Context: web-bills-reloads, BR-731 hotfix.

What happened:
- Commit `9a19657` was `fix(BR-731): use border token in enter reload details page`.
  The ticket ID was used as the scope.
- PR #296 title was `Fix (BR-731): Update border color ...`, copied from the
  team's existing PR titles instead of following the spec. Hotfix PR titles
  were drafted as `HOTFIX (BR-731): ...`.
- Existing repo/team style was treated as overriding the explicit global rule.

Correct rule (https://www.conventionalcommits.org/en/v1.0.0/):
- Format: `<type>(<scope>): <description>`, lowercase type, imperative description.
- Scope MUST be a noun describing a section of the codebase (e.g. `reload`,
  `bill-payment`, `release`), never a ticket ID.
- Ticket references go in a footer: `Refs: BR-731`.
- PR titles follow the same format, since squash merges turn them into commits.
- The global rule wins over whatever style existing commits or PRs use.

Example:

```
fix(reload): update border color in enter reload details page

Replace hard-coded border colors with the offwhite token (#ECEEF1).

Refs: BR-731
```

Proposed CLAUDE.md change (global, Git Conventions): add "Scope is a
codebase section noun, never a ticket ID; put tickets in a `Refs:` footer.
PR titles use the same format. Do not copy non-conforming team style." Also
include these rules verbatim in subagent briefs that commit or open PRs.

Status: open

---

## 2026-09-28: Setel hotfix versioning, one ticket per patch

Context: web-bills-reloads, BR-731 vs Jayce's open `release/1.210.3`.

What happened: I recommended putting BR-731 into an existing open hotfix
branch (`release/1.210.3`) to avoid creating a new one.

Correct rule: each hotfix ticket gets its own patch version (1.210.3, then
1.210.4, ...). A new `release/<patch>` can be created while another is open;
only the final merge to `master` must follow version order, and the later
branch merges `master` in first (expect a version line conflict in
`package.json` / `package-lock.json`).

Proposed change: add to `~/Code/setel/setel-wiki/processes/hotfix-release.md`
(one ticket per patch, parallel hotfix order).

Status: open

---

## 2026-09-28: Subagent briefs, report files and cleanup

Context: Playwright verification agents for BR-731.

What happened:
- A subagent was told to write a report file; the harness blocks subagent
  report files, so it returned text instead.
- The Playwright MCP left a `.playwright-mcp/` folder (screenshots, console
  logs) in the repo root; the user had to ask for cleanup.

Correct rule: in browser-testing briefs, include mandatory cleanup (close the
browser, delete `.playwright-mcp/`, confirm `git status` is unchanged), save
screenshots outside the repo, and ask for the report as returned text.

Proposed CLAUDE.md change (global, Subagents & Dispatch): "Subagents return
reports as text (report files are blocked). Browser-test briefs must include
cleanup of browser and `.playwright-mcp/` artifacts."

Status: open
