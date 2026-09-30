---
name: manager-brief
description: >
  Use when finished engineering work needs a technical analysis an
  engineering manager, director, or busy senior reader can actually digest -
  requests like "help <name> understand what we built", "write a technical
  analysis of the feature", "explain our implementation", or any ask for a
  plain-language but technically complete write-up of a feature, refactor,
  migration, or integration. Produces a matched pair: one Markdown file and
  one standalone HTML file with the same content.
---

# Manager Brief

Turn finished work into a deep technical analysis a busy manager can still
read: every technical detail explained, but in plain, friendly language.
Output is a pair: one `.md` file (renders on GitHub and in editors) and one
self-contained `.html` file (double-click to open, no server, no internet).

## The depth model (the point of this skill)

The doc has two layers. Both are mandatory.

- **Layer 1 - the skim (top of doc):** TL;DR plus a big-picture section.
  Readable alone in about 2 minutes. Answers what, why, status, and how it
  works in one pass.
- **Layer 2 - the technical tour (rest of doc):** every component that
  shipped gets explained: data model field by field, the full API surface,
  each flow step by step, the state machine, integrations, edge and failure
  cases, testing. The test: if someone reviewing the code would ask "how
  does X actually work?", the answer is already in the doc.

Length follows the work, not a cap. Typical: 1,500-4,000 words. Never pad;
never cut a real detail to hit a number. Deep-dive material that only some
readers need goes in collapsible blocks (HTML `<details>`) or clearly
marked optional subsections.

## Five hard rules

1. **Facts from the repo, never from memory.** Collect what actually
   shipped before drafting: `git log`, diffs, schemas, DTOs, service code,
   tickets. For a large feature, first build a fact inventory (delegate to
   a subagent if available) and write only from it. Never invent scope,
   numbers, statuses, or field names. Mark anything unverified as such.
2. **Skim layer first, depth layer complete.** Layer 1 stands alone; Layer
   2 covers every shipped component. Check the finished doc against the
   commit list: a commit whose work appears nowhere in the doc means the
   doc isn't done.
3. **Simple words, friendly tone - at full depth.** Sentences average
   15-20 words, one idea each. Active voice, positive contractions, "we"
   and "you". Depth comes from covering everything, not from writing like
   a spec. Explain each mechanism the way you'd walk a smart friend
   through the code.
4. **Bracket every fancy word.** Any technical or advanced (C1/C2-level)
   word gets a plain explanation in square brackets at first use:
   "idempotent [safe to run twice, same result]". If three brackets land
   in one sentence, rewrite the sentence with plainer words.
5. **Decisions and risks are content, not footnotes.** Every notable
   decision reads "we chose X over Y because Z". Risks, limits, and known
   edge cases get their own sections, always.

## Workflow

1. **Gather facts deeply.** Inventory the data model (every field), the
   API surface (every route with its params), each service flow, status
   enums and transitions, external integrations, feature flags, and the
   test suite. List commits and tickets. Write only from this inventory.
2. **Draft the Markdown** following the section order in
   `assets/template.md` exactly. Delete its guidance comments after
   filling. Skip a section only when the work truly has nothing for it,
   and say so in one line rather than deleting it silently.
3. **Edit** against `assets/writing-rules.md`: word swaps, tone, the
   bracket rule in detail, scanability.
4. **Build the HTML** from `assets/html-template.html` with the same
   content. One file: embedded CSS, system fonts, no CDN, no webfonts, no
   JS frameworks. Use `<details>` for optional deep dives.
5. **Quality gate** (all must pass before delivering):
   - Reading only the headings still tells the story.
   - Layer 1 (TL;DR + big picture) stands alone.
   - Every commit's work is represented somewhere in the doc.
   - Field names, routes, enums, and statuses match the code exactly.
   - Every fancy word is bracketed at its first use.
   - The HTML opens from a `file://` double-click with the network off.

Name both files with the same slug (for example `reload-feature-brief.md`
and `reload-feature-brief.html`). Save them where the user asks; if they
did not say, propose a location before writing.

## Assets

| Need | File |
|---|---|
| Section-by-section deep skeleton with guidance | `assets/template.md` |
| Full writing and editing checklist (words, tone, brackets) | `assets/writing-rules.md` |
| Standalone HTML shell with embedded, accessible CSS | `assets/html-template.html` |
