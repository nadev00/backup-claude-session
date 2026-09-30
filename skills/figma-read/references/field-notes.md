# figma-read field notes

One dated entry per run. Newest at the bottom. Record what actually happened on this
account so the ladder in procedure.md can be reordered from evidence.

## 2026-09-29, BR-727 baseline (before this skill existed)

- Board: FigJam `lrYHXmx210sEMM9Nv0bU1M`, node `2491:60849`, view-only access.
- Method: zoom with Ctrl+wheel, pan, full screenshots in a loop.
- Cost: about 153k subagent tokens, 66 tool calls, about 8 minutes.
- Worked: Shift+1 fit, Ctrl+wheel zoom, Shift+2 zoom to selection (clicking a frame
  selects it even on view-only).
- Result quality: complete; all 10 in-scope frames transcribed verbatim.
- Not tried: REST API, window.figma, screen-reader text copy, clipped screenshots.

## 2026-09-29, BR-727 skill evaluation run (sn subagent, top row of Section 1 in full)

- Method: 3c. Step 2 skipped (no ~/.config/figma/token, confirmed). Both 3a and 3b were run on purpose.
- 3a (window.figma): FAILED. "no figma global"; only bundler and timer globals match /figma/i. Do not retry; consider demoting to a one-line check.
- 3b (screen-reader copy): PARTIAL. Ctrl+/ opens quick actions search here (the page status text says Ctrl+K). browser_type cannot target body, so type with page.keyboard.type inside run_code, then click the "Accessibility settings" result (testid accessibility-settings) and tick "Adapt content for screen readers". "Include everything on canvas" is not offered. After click canvas + Tab x2 the snapshot exposes only a window of the board around the focused node (items 4 to 6 of 41): Section name, one Text node with its full string, Frame names. Mockup content is "Custom item" with no text. Tab did not advance the window in a 60-step automated walk. Verdict: cannot replace screenshots for mockups; useful only for annotation text near the focused node.
- 3c: worked. Click frame center at Shift+1 overview (frames are selectable, one click selects the top-level frame), Shift+2, Escape, clip screenshot. 1300x900 clip of a 1600x1000 viewport, one frame per image, all field text legible at that size. Frames zoom to about x 144..1396, y 46..870 on screen, so the clip should be x:100,y:40,w:1300,h:900. My first clip (x:60,w:1240) cut the right edge, costing 4 re-shoots.
- Annotation labels above frames (small text nodes) are NOT inside the Shift+2 view. Ctrl+wheel only gave 1.5x per 500 delta, too weak. What worked: click the label text at the Shift+1 overview, Shift+2 (zooms to the tiny text, huge), screenshot a full-width 1600x100 strip, then stitch strips with PIL (Image.paste) into one image so one Read covers 12 labels. Clip must be full width and must include the text vertically (use y 440 to 560, not 450 to 550). Hit-testing a 4 px tall label is fiddly: one label was missed at three y values.
- Cost: about 56 tool calls, 46 screenshot files, 17 image reads. Not measured in tokens by me. Time about 10 minutes.
- Surprises: browser_run_code_unsafe has no require, so it cannot write files; return data or use browser_evaluate/snapshot with a filename. Clicking the canvas changes the URL node-id (harmless). The "view only" banner Close button was hit by a role-based click without trouble.
- Fix suggestions for procedure.md: (1) in 3b, say to type via page.keyboard and click the result, not browser_type; note it is partial and only worth one snapshot. (2) In 3c, specify the clip x:100,y:40,w:1300,h:900 for a 1600x1000 viewport with Shift+2. (3) Add a labels recipe (click label, Shift+2, strip, PIL stitch). (4) Step 1 cache only applies to REST; say browser runs write nothing to cache. (5) SKILL.md says always run in a subagent, fine, but the brief should state the viewport size.

## 2026-09-29, procedure revised after the evaluation run

- Renumbered browser steps: old 3c (clipped screenshot per frame) is now 3a; labels
  recipe is new 3b; export is 3c. Entries above this line use the old numbers.
- window.figma and screen-reader probes moved to "Tried and not useful on view-only".
- Added viewport 1600 x 1000 and clip x:100 y:40 w:1300 h:900, a "(sic)" re-check rule,
  and an UNTESTED cheaper label idea (Shift+2 then "-" once). Verify it on the next run.

## 2026-09-30 BR-727 handoff file "Bill payment" (node 324:44063), exact numbers

- Method: browser only (Playwright, logged in, view-only). No REST token, skipped. Labels-above-frames recipe not needed.
- Worked (VERIFIED): the right-hand Properties panel gives Layout (flow, fixed/hug/fill sizes, padding, gap), Typography (style name, weight, size, line height, letter spacing), Colors with token names and hex, Borders (width, position, dash pattern), Shadows, and component descriptions (dev notes) even though Dev Mode says "Request access". Read it with page.evaluate: elementFromPoint(1480,500), climb to the ancestor with height above 700 and left above 1300, use innerText.
- Selection recipe: page.goto(section URL), wait 6 s, mouse.move then click twice on a thumbnail (first click only keeps the section selected), wait 800 ms, Shift+2. Ctrl+click deep-selects the innermost layer. Shift+Enter selects the parent and can be chained to walk up the component tree. goto with a frame node-id and Shift+2 also works for a clean modal screenshot.
- Failed or flaky: Shift+1 then clicking (coordinates drift, wrong frame), single click after goto (selects nothing), Shift+2 sometimes not applied without longer waits (6 s load, 800 ms after clicks, 600 ms after Shift+Enter, 1500 ms after Shift+2). Thin strokes (dashed dropzone, outline button, radio ring) cannot be hit: select an inner text or icon and press Shift+Enter.
- Colours not in the panel (transparent or state not designed) were sampled with PIL from a Playwright PNG clip (x100,y40,1300x900); note zoom is about 1.05 to 2 so 1px borders blur, take the most extreme pixel.
- Costs: about 55 tool calls, about 50 screenshots, about 20 read. Contact sheets (2x2 PIL montage of cropped screenshots) cut image reads by about 4x.
- Surprises: all frames are named "FInancial services - Bill payment - Biller list"; dev notes live in component descriptions (select the Form instance and walk up); page-level frames need a Shift+Enter loop.
