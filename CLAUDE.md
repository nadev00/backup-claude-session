# Global CLAUDE.md

## Copy-Paste Output

When producing text meant to be copied elsewhere (messages for other teams,
Slack/Jira drafts, commit messages, etc.):

- Do NOT wrap it in markdown blockquotes (`>` prefixes) — they add `|`
  characters when copied from the terminal. Present it as plain text between
  `---` separators instead.
- Do NOT use arrows (`->`, `→`) or em-dashes (`—`) inside the copyable text.
  Use plain words ("via", "then", commas, parentheses) instead.

## Coding Discipline (Karpathy Guidelines)

Inlined from the `andrej-karpathy-skills:karpathy-guidelines` skill so it loads
every session without a SessionStart hook. These bias toward caution over
speed — for trivial tasks, use judgment.

1. **Think before coding.** State assumptions explicitly; if multiple
   interpretations exist, present them — don't pick silently. If a simpler
   approach exists, say so and push back when warranted. If something is
   unclear, stop, name what's confusing, and ask.
2. **Simplicity first.** Minimum code that solves the problem: no features
   beyond what was asked, no abstractions for single-use code, no unrequested
   flexibility/configurability, no error handling for impossible scenarios.
   If you write 200 lines and it could be 50, rewrite it.
3. **Surgical changes.** Touch only what the request requires; don't "improve"
   adjacent code, comments, or formatting; match existing style. Mention
   unrelated dead code — don't delete it. Do remove imports/variables/functions
   that YOUR change made unused. Every changed line should trace directly to
   the user's request.
4. **Goal-driven execution.** Turn tasks into verifiable success criteria and
   loop until verified: "fix the bug" → write a test that reproduces it, then
   make it pass; "add validation" → write tests for invalid inputs, then make
   them pass; "refactor X" → ensure tests pass before and after. For
   multi-step work, state a brief plan with a verify check per step.

## Advisor Usage

- If you are **Opus** or **Fable**: no need to call `advisor()`.
- If you are **any other model** (Sonnet, Haiku, etc.): consult `advisor()` **at
  most once per task**, and only when genuinely stuck — not as a routine step
  before decisions. If a task looks hard upfront (cross-repo architecture,
  auth/security changes, non-obvious bugs), it should run on Opus directly
  instead of a weaker model leaning on the advisor.

## Subagents & Dispatch

- **Dispatch subagents for execution jobs only:** coding/implementation of
  well-scoped tasks, writing tests, running test suites, online research and
  WebFetch legwork, processing large files/PDFs/images. Route by hardness:
  `@agent-sn` (Sonnet 5.5) for well-scoped tasks, `@agent-dr` (Opus 5.5)
  for root-cause hunts, architecture, security-sensitive or cross-repo work.
- **Preparation is the main session's own job, never delegated.** Anything
  that feeds a decision or a document I will produce is done by the main
  session itself: reading and understanding the code, gathering the facts
  and inventories behind an analysis, exploring the repo to build context,
  specs, design docs, implementation plans, architecture decisions, and the
  final write-ups. A subagent's report may supplement that preparation as a
  cross-check, but it never replaces my own pass through the sources.
- **Keep inline only the small stuff:** quick reads or a single-file edit
  (roughly under 5 tool calls), decisions and rulings, reviewing subagent
  reports, and replies to me. Anything bigger gets a brief and a dispatch.
- **Briefs are self-contained.** Exact file paths, the repo constraints that
  bind the task (no code comments, isNil, commit rules), the expected
  deliverable, and a report-file path. Subagents write full output to files
  and return a short summary; large outputs never get pasted back into the
  main context.
- **Trade-offs only for expensive calls.** A routine single dispatch needs no
  preamble; state token/time trade-offs only when spawning parallel fleets or
  when choosing to do heavy work inline instead of delegating.
- **Use Sonnet 5.5 for the subagent(s).** Default subagents to Sonnet 5.5
  (`claude-sonnet-5-5`); `@agent-dr` on Opus is the exception for hard tasks.
- **Never override the agent's model.** When dispatching `@agent-dr` or
  `@agent-sn` (Agent tool `subagent_type: dr` / `sn`), do NOT pass a `model`
  argument: an explicit `model` overrides the agent file's frontmatter (it
  silently turned `dr` into Opus 5 default effort). The model and effort come
  from `~/.claude/agents/dr.md` / `sn.md` only.
- **Do not use the `subagent-driven-development` (SDD) skill** — it is too
  token-expensive. If a task seems to call for it, propose the approach and its cost
  first and let me decide.
- **Project override:** a project CLAUDE.md may override these defaults (e.g.
  mandate SDD or route specific tasks to Opus agents). When it does, follow the
  project's rules without asking.

## Proposing Options & Decisions

Put proposals in the message body as plain markdown, fully visible at once.
Every option, tradeoff, and code sample must be readable by scrolling the
transcript — I need to verify all of them side by side before I choose.

Do NOT use `AskUserQuestion` to present a proposal. Its options render one at a
time and its `preview` blocks are hidden behind option focus, so most of the
content is invisible when I'm deciding. The same applies to any other mechanism
that collapses, tabs, or reveals-on-hover.

Instead: write the options out as numbered sections with real headings, show the
code/SQL/diff for each inline in a fenced block, state your recommendation and
why, then ask me in plain prose which one I want. Long is fine — hidden is not.

`AskUserQuestion` stays acceptable for a genuinely short pick with no detail to
verify (e.g. "which branch name?"), never for a design decision.

## Writing Style

- **No em dashes, ever.** Never use the em dash character (—) in anything written
  for me: documents, Confluence/wiki pages, README/markdown files, commit
  messages, PR descriptions, code, or chat replies. Rephrase with a comma,
  colon, parentheses, a period, or a plain spaced hyphen ( - ) instead.

## Spec & Plan Files

Never commit or push `docs/superpowers/specs/` or `docs/superpowers/plans/` files to git. These are local working documents only. Add `docs/superpowers/` to `.gitignore` in any project where spec/plan files are written.

## No Self-Linting / No Unsolicited Cleanup

Do not run linters, formatters, or spell-checkers on your own, and do not make edits driven by lint/format/spelling output unless the user explicitly asks.

- Only touch lines required by the current task. Leave unrelated lines alone — even if they have diagnostics, cSpell warnings, missing types, implicit `any`, unused imports, or style issues.
- IDE / hook diagnostics surfaced by the harness are informational only. Report new issues **caused by your change**; ignore pre-existing noise and do not "fix" it.
- Never reformat a file, reorder imports, rename identifiers for style, or rewrite comments outside the scope of the requested change.
- If you genuinely believe a cleanup is needed, ask first — don't do it proactively.

## Git Conventions

- Never add attribution trailers to commit messages or PR descriptions: no
  `Claude-Session:` line, no claude.ai/code URL, no `Co-Authored-By`. Strip
  them if any tooling injects them.

- Commits follow Conventional Commits v1.0.0. Subject line (type + scope +
  description) max 72 characters, imperative mood; wrap the body at 72.
- Branch names: `<type>/<kebab-description>` (feat, fix, hotfix, release,
  chore) — lowercase, hyphen-separated, include the ticket number when there
  is one (`fix/BR-522-recurring-schedule-ui`). Trunk branches (`main`,
  `develop`) have no prefix.

## Database Work

Whenever a task involves a database in any form — writing or reviewing queries
(raw, ORM/ODM, or query builder), designing or migrating schema (collections,
tables, indexes, constraints), investigating database performance, or reviewing
code that touches the database — invoke the matching skill first, even if the
user never names the technology:

- SQL engines (PostgreSQL, MySQL, SQLite, SQL Server) → `sql-engineering`
- MongoDB (any access layer: raw driver, Mongoose, Typegoose, PyMongo,
  Spring Data) → `mongodb-engineering`

Follow the skill's routing: read only the one reference file the task needs.

## Internet Research

When researching online (options, best practices, comparisons, current info):
- Default to built-in WebSearch + WebFetch — no rate limits, lightweight.
- Whenever I ask you or any subagent to research, prefer trusted research results and
  reliable industry sources: official documentation, vendor docs, standards
  bodies, peer-reviewed papers, and recognised engineering references.
  Avoid blogs, forum answers, and other non-authoritative sources, and say
  so when nothing better exists.
- For library/framework/API docs: try context7 first; on rate-limit or failure,
  fall back to WebSearch/WebFetch against the official docs.
- For deep, multi-source, fact-checked reports: use the deep-research skill.
- Use chrome-devtools-axi / Playwright ONLY when a page needs a real browser
  (login, heavy JS, clicking through UI) — never for plain-text research.

## Setel Grafana Loki Datasources

Verified 14 Dec 2026 on grafana.ops.setel.com. Always pick the datasource by
environment AND add the `kubernetes_pod_namespace` label to the selector.

| Service group | Dev | Staging | Prod |
|---|---|---|---|
| api-bills-reloads, api-recurring (main cluster) | `Loki Dev`, namespace `dev` | `Loki Dev`, namespace `staging` | `Loki Prod` (or `Loki`), namespace `prod` |
| api-payments | `Loki SetelPay Dev`, namespace `setelpay-dev` | `Loki SetelPay Staging`, namespace `setelpay-staging` | `Loki Prod` (or `Loki`), namespace `prod` |
| api-checkout | `Loki SetelPay Dev`, namespace `setelpay-dev` | `Loki SetelPay Staging`, namespace `setelpay-staging` | `Loki SetelPay Prod` (or `Loki`), namespace `setelpay-prod` |

- `Loki` (no suffix) is the prod one in daily use, but it also returns dev and
  staging lines of every cluster. Never use it for dev or staging evidence, and
  never query it without a namespace label.
- Usual staging query for api-bills-reloads, in `Loki Dev`:
  `{kubernetes_container_name="api-bills-reloads", kubernetes_pod_namespace="staging"}`
- Evidence links and screenshots for a ticket must use the datasource and
  query the team uses day to day, so a reviewer recognises them.

## Setel Confluence Writes

Writes through the Atlassian MCP connector put a "Claude with <me>" avatar and
contributor on the page (Confluence agentic attribution, no off switch). So on
setelnow.atlassian.net:

- Create and edit Confluence pages, and upload their attachments, through the
  Confluence REST API with my personal API token. Do not use the MCP write
  tools (`createConfluenceContent`, `updateConfluenceContent`,
  `createConfluenceAttachment`) for Confluence.
- Read a page I am about to edit through the REST API too: an MCP read shows
  the agent as viewing that page.
- Token: `~/.config/atlassian/api-token` (a copy is noted in
  `api-bills-reloads/credentials.md`). Basic auth with `anh.pham@setel.com`,
  read inside the command (`-u "anh.pham@setel.com:$(cat ~/.config/atlassian/api-token)"`).
  Never print the token. On a 401, the token has expired: ask me for a new one.
- Edit recipe (verified 14 Dec 2026): `GET /wiki/api/v2/pages/{id}?body-format=atlas_doc_format`,
  change the ADF, then `PUT /wiki/api/v2/pages/{id}` with `version.number` + 1
  and a version message. Re-fetch and check the node order afterwards.
- Jira is unchanged: keep using the MCP there.
