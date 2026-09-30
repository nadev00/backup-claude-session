# {{Title: what shipped, in plain words}}

<!-- Layer 1: the skim. TL;DR + The big picture must stand alone. -->

## TL;DR

<!-- 3-5 sentences. What we built, why, current status (merged / in review /
behind a flag), and the one thing the reader should remember. No jargon. -->

## Why we did this

<!-- The problem or goal in 2-4 sentences. Tie it to the user or the
business, not the code. Name the tickets driving it. -->

## The big picture

<!-- How the whole thing works in one pass, start to finish, as a short
story: "You open the app, pick X, we do Y, Z happens." One diagram is
welcome. Mermaid is fine in the .md (GitHub renders it); in the .html use a
<pre> text flow or a table instead. -->

<!-- Layer 2: the technical tour. Every shipped component gets a section.
Add, rename, or split sections to fit the work; do not drop coverage. -->

## The data model

<!-- One subsection per collection/table/entity. Walk the fields that
matter: name, type, what it holds, why it exists. Call out clever bits
(discriminators, snapshots, references) in plain words with brackets.
Small field tables are good; giant dumps of trivial fields are not - group
the boring ones in one line. -->

## The API surface

<!-- Every route that shipped. Group by audience (customer vs admin). For
each: method + path, what it does in one line, the request params that
matter, and what comes back. Tables work well here. Note auth/roles when
relevant. -->

## How each flow works

<!-- One subsection per flow (browse, buy, deliver, manage, fail, retry).
Step-by-step, in order, naming the real services and statuses. Include the
state machine: every status, what moves an order between them, and what
each status means for the customer and for support. -->

## Integrations and moving parts

<!-- External services, queues, webhooks, feature flags. For each: what we
call, when, with what, and what happens when it is slow or down. List every
feature flag with its exact key and what turning it on/off changes. -->

## Edge cases and how we handle them

<!-- The failure paths: payment succeeds but delivery fails, delivery
succeeds but payment status lags, duplicates, retries, maintenance mode.
For each: the scenario, what the code does, what a human may need to do. -->

## What changed, commit by commit

<!-- Table: ticket/commit, what it added, status (merged / in review).
This is also your coverage checklist: every commit must map to content
somewhere above. -->

## Decisions we made (and what we gave up)

<!-- "We chose X over Y because Z." Include what the choice costs us. -->

## Testing and safety nets

<!-- What is covered by tests (rough numbers are fine), what is enforced
(coverage gates, CI), and what protects production (flags, maintenance
mode, admin tools). -->

## Risks and limits

<!-- Honest list: what could bite us, what is not handled yet, known
constraints. Never empty; "no known risks" is a claim to defend. -->

## What's next

<!-- Short list of follow-ups with tickets when they exist. -->

<!--
Length guidance: Layer 1 about 150-250 words; Layer 2 as long as the work
demands (typically 1,500-4,000 words total). Cut padding, never detail.
Optional deep dives some readers will skip: use <details> in HTML, or a
clearly marked "Deep dive:" subsection in Markdown.
-->
