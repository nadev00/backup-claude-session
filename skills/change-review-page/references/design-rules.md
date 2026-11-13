# Design rules and pitfalls

The template already implements most of these. Read this when adding a new kind of visual, or when the render check shows something off. Citations are in `sources/research-2026-11-13.md` sections 2, 5 and 7.

## Picking the visual

| Data | Use | Not |
|---|---|---|
| One headline before and after number | Stat tile with "was X" above the new value | Gauge, donut, percent-only |
| Before and after counts across 3 to 10 categories | Dumbbell (`scripts/dumbbell.py`): hollow gray ring for before, filled accent dot for after, one shared zero-based axis | Grouped bars with two saturated colors, dual axis |
| Steps or lines per request/job | Numbered flow strip, before and after side by side | A chart; the list is the visual |
| A record whose shape changed | Side-by-side code blocks with del/add row highlight | Prose describing fields |
| A matrix of yes/no results (probe, compatibility) | Small table with text cells ("LEAK", "ok") plus tint | Color-only cells |
| Many files | Grouped `<details>` lists | A treemap or a giant table |

For anything else, load the `dataviz` skill before drawing it.

## Color

- Before is recessive (gray ring, `--muted`), after is the one accent (`--accent`). This is emphasis, not two categories, so the palette has one hue and needs no CVD check. If you introduce two or more categorical hues, run the dataviz validator.
- Status color (green, amber, red dot) always ships with a word, and red also with the `!` icon. WCAG 1.4.1: never color alone.
- Removed and added rows use pale tints (`--del-bg`, `--add-bg`) behind normal ink. Text never takes the series color.
- Dark mode is its own set of variables under `@media screen and (prefers-color-scheme: dark)`. Inline SVG uses the same CSS variables, so it follows the theme. `screen` keeps print light.

## Accessibility and print

- Chart in `<figure>` with a `<figcaption>` that states the encoding; the SVG has `role="img"`, `<title>` and a `<desc>` listing every value; each row is a focusable `<g tabindex="0">` with its own `<title>` tooltip; a table view sits in `<details>` under the chart.
- The surrounding paragraph states the takeaway in words.
- Body text 4.5:1, chart marks 3:1 against neighbors. The template's tokens meet this; recheck if you change them.
- At most two disclosure levels. Open the first `<details>` of a group list so the page doesn't look empty.
- Print: `@page` margin, `break-inside: avoid` on cards and tables, `print-color-adjust: exact` so tints survive.
- Single file: inline CSS, inline SVG, system fonts, no JS needed, no external assets.

## Pitfalls (each one has burned a real review page)

- **Hand-edited "after" examples.** Generate the after record by running the real code on a fixture. A hand-typed `[Redacted]` where the real output shows `******` is exactly the kind of mismatch a careful reviewer catches, and it costs the whole page its credibility.
- **Counts in summaries that don't match the list.** If a `<summary>` says "(6 files)", count the list.
- **Numbers from an older code state.** Regenerate every number after the last code change, and put the sha and date in the header and footer.
- **Percent-only claims.** Always "144 to 111", optionally "(minus 23%)".
- **Measured vs estimated vs not measured mixed together.** Say which, per number. Prod volume that was not queried is "not measured", not "reduced".
- **Hiding gaps.** Untested suites, unapproved queries, uncommitted fixes: put them in the open table with a status.
- **Tooling false negatives presented as facts.** If a scanner misses a pattern (for example a regex that misses shorthand properties), say so next to the number.
- **Real secrets or PII in examples.** Use reserved values: `203.0.113.x` IPs, `example` domains, `FAKE-TOKEN`.
- **Long code lines clipped in side-by-side blocks.** `.compare pre` wraps; check the narrow render too.
- **Em dashes and arrows** if the user's style forbids them. The render check counts em dashes.
