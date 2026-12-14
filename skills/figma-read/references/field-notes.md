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

## 2026-10-06 BR-495 board "Bills - Reload" (key WUiAauPbajmXhK0o4TFuR2, nodes 5319:67395, 5319:69559, 5319:70394)

- Method: browser (Playwright). No REST token (~/.config/figma/token missing), cache empty.
- Result: BLOCKED at login. browser_resize 1600x1000 then browser_navigate to the board URL redirected to https://www.figma.com/email_only (Figma login page, title "Figma"). The Playwright browser session was not logged in this time, unlike earlier runs. Brief said "Login fallback: ask me", so stopped and reported to the parent.
- Tool calls: 1 Read (procedure), 1 ToolSearch, 1 Bash, 1 resize, 1 navigate, 0 screenshots, 0 images read.
- Surprise: the "account is logged in in Playwright browser" assumption in procedure.md failed; the session cookie may have expired. Suggest the parent log in once in the Playwright browser, or create ~/.config/figma/token.

## 2026-10-06 (second attempt) BR-495 board "Bills - Reload"

- Method: browser (Playwright). No REST token (~/.config/figma/token still missing).
- Result: BLOCKED before reaching Figma. browser_resize and browser_navigate both failed with "Browser is already in use for /home/anhpn/.cache/ms-playwright-mcp/mcp-chrome-99159a5, use --isolated to run multiple instances of the same browser". Another process (probably the parent session or a leftover Chrome) holds the Playwright profile, so login state could not be checked. Did not kill that process or try to log in.
- Tool calls: 1 Read, 1 Bash (token check + notes), 1 ToolSearch, 2 failed Playwright calls, 0 screenshots.
- Suggestion: close the other Playwright browser (browser_close from the parent, or kill the Chrome using that profile), then retry.

## 2026-10-06 BR-495 (Bills---Reload board, 3 links)

- Method: browser (Playwright), no REST token. Viewport 1600x1000. Logged in, no "browser in use" error this time.
- Surprise: the 3 node-ids in the brief were not 3 sections. 5319-67395 is a frame inside one section ("Scheduled payment temporarily disabled due to Biller is down") that holds all the screens. Opening a node-id URL zooms to that frame at about 100%, with the section extending off-screen both sides.
- Worked (VERIFIED): goto node-id URL, wait 6 s, Escape, press "-" three times gives a stable overview of the whole section (labels readable, body text not). Then click a frame center + Shift+2 + clip {x:100,y:40,w:1300,h:900} gives a readable shot, and neighbours often come into frame too (one shot covered push + inbox). Re-goto between frames to restore the same view.
- Worked: mouse.wheel(1000,0) after Escape pans horizontally.
- Failed/wasted: clicking a section label at the Shift+1 overview picked the wrong section (cost one screenshot). Clicking near the right edge of the section (x>1500) zoomed to the wrong thing twice; click a frame nearer the middle and pan with wheel instead.
- The label above the first push frame was readable at "-" x3 plus a 1600x560 clip, no PIL stitch needed (step 3b try-first variant works at this zoom).
- Tool calls: about 9 run_code, 1 resize, 7 screenshots read. 0 API calls.

## 2026-10-07 BR-689 Prepaid-reload design file (key 6vYhFgNIOmGk9YnLeyj6lZ, node 189:40922)

- Method: browser (Playwright). No REST token (~/.config/figma/token missing), cache empty.
- Result: BLOCKED before reaching Figma. browser_resize and browser_navigate both failed with "Browser is already in use for /home/anhpn/.cache/ms-playwright-mcp/mcp-chrome-99159a5, use --isolated to run multiple instances of the same browser". Same failure as the 2026-10-06 second attempt. Did not kill the holding process or work around it.
- Tool calls: 2 Read, 1 ToolSearch, 1 Bash (token check + mkdir), 2 failed Playwright calls, 0 screenshots read.
- Suggestion: the parent should browser_close (or kill the Chrome using that profile) before dispatching, or the brief should say whether --isolated is acceptable.

## 2026-10-07 (retry, after coordinator killed the stale Chrome) BR-689 Prepaid-reload (6vYhFgNIOmGk9YnLeyj6lZ)

- Method: browser (Playwright). Browser available, logged in, view-only. 0 API calls. About 20 run_code calls, 18 images read, about 70 screenshots (most discarded).
- Surprise 1: page.goto with any node-id on this file (design/ URL) lands zoomed on the node, then redirects to node-id=1-24859 (the page default). Landing screenshot taken after 7 s still shows the zoomed node, so that is a cheap single frame view. Node 189:40922 itself is a child inside a modal frame (189:40921) that Ctrl+click and Enter could not enter, so no Properties numbers for inner elements.
- Surprise 2: a pink outline on a frame in the overview was another viewer's selection (avatars W/A at top right), not a designer highlight.
- Failed: clicking small frames at the section-zoom view drifted (same frame selected repeatedly, URL lagged); layers-search icon click; Enter to select children.
- Worked (VERIFIED, best recipe here): click a top-level layer row in the left panel, then loop { Shift+2, wait 1.1 s, log URL node-id, clip screenshot x298 y0 w1062 h940, Tab } to walk every sibling frame. Node ids reveal recency (new frames had higher 189:* ids). Then PIL contact sheets (3x3 at 354x313) to triage, and re-read only the 4 relevant frames cropped (250,205,810,735) in one 2x2 sheet.
- Section header strip was template text, no notes. Comments panel empty.
- Content surprise: the "updated" design was not what the brief described; radio still present. Reported as an open question.

## 2026-10-27 BR-814 Prepaid-reload board (gCB2hVTn3I0nHsHdZWMkYa, node 390:177124) and design file (6vYhFgNIOmGk9YnLeyj6lZ, node 350:70416)

- Method: browser (Playwright), logged in, view-only, no REST token. 0 API calls. About 22 run_code calls, about 8 canvas screenshots read, 11 panel contact sheets read.
- FigJam: node-id redirected to the section (385:130700) on page 2; landing screenshot after 6 s already shows the whole section. Click frame center + Shift+2 + clip {100,40,1300,900} worked first time for all 10 frames (VERIFIED again). Page list is the name pill at top left (click, then pick page); Shift+1 after switching page gives the overview.
- NEW, VERIFIED (pixel specs without REST): in the design file the right Properties panel shows layout, typography (token name, size, line height, letter spacing, case), colour token plus hex, component props and the component description text (designer dev notes) for any selected layer, even on view-only. Recipe: ctrl+click a canvas element (deepest node), Shift+Enter walks to the parent, screenshot clip {x:1360,y:80,w:240,h:700} at each step, then stitch with PIL into 6-column contact sheets (python3 -I script kept in /tmp, not in the image dir) so one Read covers 6 panels. About 100 panels cost 4 sheet reads of about 2.5k tokens each.
- Panel limits: no x/y for children in auto layout (only Top/Left for absolute ones), no corner radius for image fills, second shadow colour cut off at the panel bottom.
- Layer search (magnifier in the layers header, type, click a result) selects nodes that are clipped outside their frame (pagination at Top 1333 inside a 1000 px frame). Also a cheap way to prove an empty/loading state is absent (0 results).
- Surprise: the design frames were 1440x1000 but the card inside is 1397 high, so pagination is invisible in the handoff frames; the FigJam copies show it. Dev notes were hiding in component descriptions (Form, Search & filters, Table / Base) not on the canvas. Doc header (MAD Kit / Handoff) is unfilled template.
- Mid-task scope change from the coordinator asked for a pixel spec; REST unavailable so the Properties panel was used instead. Reported per-value n/s where the panel showed nothing.

## 2026-10-27 BR-495 web banner design (Bill payment file TfAG67rRlr0qIeVbRuQSd9, node 3902:160076)

- Method: browser (Playwright). No REST token (~/.config/figma/token missing), cache empty.
- Result: BLOCKED before reaching Figma. browser_resize and browser_navigate both failed with "Browser is already in use for /home/anhpn/.cache/ms-playwright-mcp/mcp-chrome-99159a5, use --isolated to run multiple instances of the same browser". Same failure as 2026-10-06 (second attempt) and 2026-10-07. Did not kill the holding Chrome, did not switch to the figma-console MCP (not in the procedure).
- Tool calls: 2 Read, 1 Bash (ls), 1 ToolSearch, 2 failed Playwright calls, 1 Bash (this note), 0 screenshots.
- Suggestion: parent should browser_close or kill the Chrome holding that profile before dispatching, then re-dispatch.

## 2026-10-27 BR-495 (Bill payment design file, node 3902:160076) - partial, no visuals

- Why: Playwright MCP profile was locked by another Claude session, so tried figma-console MCP, then chrome-devtools-axi.
- figma-console: Desktop Bridge plugin NOT connected (get_status probe false, list_open_files empty; 10 MCP instances on ports 9223-9232). But figma_get_file_data (with fileUrl) still worked through the MCP's own REST token (never visible). Fine for titles (characters of top-level TEXT nodes, bounding boxes) and structure.
- Surprises: (1) node-id in the URL was a canvas title TEXT node, not a frame; the real frames are siblings on the page, matched by order/name. (2) depth=0 with several frame ids and verbosity=full returns the whole subtree, 1.5MB, auto-compressed, with TEXT characters stripped for nested nodes, so no copy. Use verbosity=full only for TEXT title nodes. (3) Page children list: verbosity=summary depth=2 on a page id gives ~170 children names (72KB, saved to file, parse with python).
- REST then hit HTTP 429 after about 8 calls (get_file_data x7); get_component_image x4 and a later get_file_data all 429. Budget REST calls: spend them on figma_get_component_image first (renders), not on tree dumps.
- chrome-devtools-axi: default bridge returned BRIDGE_NOT_READY; CHROME_DEVTOOLS_AXI_PORT=9341 gave a private bridge, but every page command (open, snapshot, eval, run, selectpage) failed with "pageId expected number" (version mismatch), newpage showed url ERROR. Unusable on 2026-10-27.
- Outcome: report is structure-only (.scratch/BR-495/figma-web-banner.md); no screenshots read. Next time: check figma_get_status first; if plugin not connected, spend the REST budget on figma_get_component_image of the target frames before any tree dump.
- Update (same day): after the Playwright profile unlocked, 3a with run_code (goto node-id URL, Shift+2, Escape, clip x300 y40 w1050 h860) worked, 3 frames read in one pass; the node-id URL for a sibling frame zooms straight to it (no Shift+1 click needed), but 'Got it' dev-mode popup must be dismissed. Layers panel in the screenshot reveals extra related frames. Coordinator then withdrew Playwright mid-task, so Manage/detail page was never read. Lesson: take Playwright screenshots first when available, they cost no REST quota; REST 429 after about 8 get_file_data calls.

## 2026-10-27 BR-495 icon export (Bill payment TfAG67rRlr0qIeVbRuQSd9, Pay_error 4093:26904)

- Goal: export one illustration as SVG and PNG@3x, read-only. No ~/.config/figma/token. figma-console get_file_data and get_component_image both 429 (still blocked after a few minutes), so REST was not used.
- Worked (VERIFIED): Playwright export on a view-only file. The Properties panel has an Export section even without edit access. Recipe: (1) find the node id by pressing Enter on the selected frame (it multi-selects children and expands the layers tree), then clicking the layer name via getByText in the layers panel; the URL then carries node-id of that layer. (2) goto the URL with that node-id (&m=design), wait ~20 s, dismiss the Dev Mode "Not now" dialog, the node is preselected. (3) page.getByRole('button',{name:'Add export settings'}).click(), then in [data-testid="export-inspection-panel"] use combobox for format (SVG/PNG), the "Select an option" button for scale (then getByText('3x',{exact:true}).last()), all with click({force:true}) after page.mouse.move(900,100) because a tooltip intercepts pointer events. (4) Promise.all([page.waitForEvent('download'), panel.getByRole('button',{name:/^Export /}).click({force:true})]) then dl.saveAs(path). Figma always delivers a zip ("Bill payment.zip") with the file under Section/Container/.../Name.ext; unzip it. The MCP also drops a copy in <cwd>/.playwright-mcp/, delete it.
- Failed: raw page.mouse.click on right-panel coordinates deselected the node and selected the huge "MAD Kit / Handoff" wrapper instead; use locators. Ctrl+click on canvas also landed on that wrapper, so do not rely on it for nested design.
- Observation: exported SVG matches the repo asset except for the clip group and rounding.

## 2026-10-28 BR-496 (FigJam board WUiAauPbajmXhK0o4TFuR2 nodes 5319:66817 / 5319:68748, handoff TfAG67rRlr0qIeVbRuQSd9)

- Method: Playwright only (profile free this time), no REST token, 0 REST calls. About 38 tool calls.
- Worked (VERIFIED): the FigJam board loads in about 15 s after goto; the node-id URL centres the viewport on the target frame at readable zoom, so the first screenshot already showed the flow. Pressing "-" once or twice zoomed out enough to see the whole section with its title label (3b step 1 UNTESTED idea now VERIFIED for FigJam). Pan with page.mouse.wheel(dx,0) (horizontal) and (0,dy); wheel of 3000 moves about 90 px at that zoom, so loop ~6-9 times. On the design file, Ctrl+wheel up zooms in, Ctrl+\ hides the UI.
- Failed: click a frame then Shift+2 did not change the viewport on the FigJam board (the click selected nothing at the overview, a second goto was needed); on the design file clicking selected the whole page section so Shift+2 fit the full section, not a frame. Overshooting pans with wheel is easy (blank grey screenshots).
- Handoff node 4160:60064 resolved to the section "Set up/Manage scheduled payment page"; frame labels (Listing - biller under maintenance bottom sheet etc.) are readable at about 2x zoom, tiny "Section / Listing" labels are not.
- Tip: delete redundant screenshots, but keep the ones the report cites (I removed 06-sheet.png by mistake and had to cite 07 instead).

## 2026-11-03 BR-846 GrabPay in monthly statement (fuETDbho3BGFtPWEl4J6vs, node 3689:54068)

- Method: Playwright 3a, view-only. Brief claimed the browser was not logged in; it was (avatar A, comments panel worked), so check the landing screenshot before assuming a login wall. ~/.config/figma/token missing; FIGMA_TOKEN env var exists but procedure does not document it, so not used (name only checked, value never printed).
- figma-console: Desktop Bridge not connected, but get_file_data (nodeIds page id, depth 1, summary) and get_comments worked via the MCP's own token. get_file_data on the PDF page gave all top-level frame names/ids in one call (~8k tokens); get_comments gave all comments with node_id (cheap, shows if the target node has any).
- Worked (VERIFIED): node-id URL lands with the frame selected; Shift+2 then Ctrl+\ (hide UI) gives a clean frame image. To read small table text: Ctrl+wheel up 3 ticks (about 2.6x) with the cursor over the table, text becomes fully legible in one 1600x1000 screenshot. Click on an adjacent frame then Shift+2 selects the neighbour and the URL node-id shows its id (right panel title shows its name).
- Surprise: mouse.wheel pans are clamped at about 120 px per event regardless of delta, so loop wheel(1160,0) several times (8 events moved about 940 px). Shift+1 with the UI hidden fits the whole page, not the selection.
- Calls: about 22 Playwright/Bash/Read, 2 REST (MCP). 10 screenshots, 8 read.

## 2026-11-09 BR-882 biller category management (FigJam lrYHXmx210sEMM9Nv0bU1M node 2646:100548, handoff uFvZ5gBXixg0MIJbuBEiM5 node 502:132253)

- Method: Playwright 3a, view-only, logged in. No token file. 0 own REST calls; figma-console get_comments worked twice (whole board, handoff node) then 429 on the third.
- Worked (VERIFIED): the FigJam node-id URL (a SECTION) lands with the whole section selected and visible at about 1.3x; clicking a frame center on that landing view and Shift+2 gave a legible full-frame shot with clip x100 y40 w1300 h900. Panning right with wheel(1160,0) x11 moved exactly one frame to the neighbour. Handoff design: goto node-id, wait 20 s, Ctrl+\ then '-' twice shows the sibling frames with names.
- Failed / surprised: after every reload the landing viewport was not the same (the first load differed from later ones, dependent on the t= param and a leftover selection), so fixed click coordinates from the first landing screenshot hit the wrong frame or deselected, and Shift+2 then fit the whole board. I wasted about 5 batches. Lesson: after each goto take one cheap clip screenshot of the landing view before clicking, or do all frames in one page session by Escape plus Shift+2 on the section then clicking, instead of reloading per frame. The URL node-id never updates on click in FigJam (stayed 2474-57421), do not use it to identify the clicked frame. Frame order must be verified from arrows: check the incoming/outgoing arrow stubs in each shot.
- A typo "Uitlities" appears in the dropdown list but the Manage rows say "Utilities"; verified by cropping and upscaling both.
- figma_get_comments with node_id on a handoff frame is cheap and shows 0 for it; board comments here were unrelated (group service frames).
- Calls: about 22 tool calls total, 13 screenshots read.

## 2026-11-26 BR-930 delete category popup (uFvZ5gBXixg0MIJbuBEiM5 node 579:116882, board lrYHXmx210sEMM9Nv0bU1M node 2646:100548) BLOCKED

- Method: tried Playwright first, blocked ("Browser is already in use for ...mcp-chrome-99159a5", the profile was held by Chrome started by another session mid-run, retried ~4 times over 4 min). Fell back to figma-console REST.
- Worked: get_file_data with nodeIds [node] depth 2 summary (cheap), get_component_image scale 1 returned an S3 URL, curl download gave a legible 826x597 PNG of the Manage categories modal. get_comments node_id works (0 for the node, 6 in file).
- Failed: 5 further get_component_image calls all 429 right after the first success (one render per window seems to be the budget). The page-level get_file_data (1:2, depth 1) costs ~10k tokens and does not show which frame is the delete popup.
- Surprise: the URL node-id 579:116882 was the 3-row Manage modal, not the delete dialog; the dialog is a different frame. Render only the sibling/parent frame ids you can identify, spend the one render on the most likely one first.
- Never killed the other Chrome (not mine to kill). Coordinator-approved Playwright did not help because the lock was external.
- Calls: ~16 tool calls, 1 screenshot read. Report incomplete.

## 2026-12-14 BR-940/BR-947 customer payment flow screenshots (TfAG67rRlr0qIeVbRuQSd9 node 4160:60064, uFvZ5gBXixg0MIJbuBEiM5 node 324:44063, 6vYhFgNIOmGk9YnLeyj6lZ node 350:70416) BLOCKED by login wall

- Method: Playwright only (figma-console MCP failed to connect, no REST token). Profile was NOT locked, but NOT logged in: goto on the first link redirected to https://www.figma.com/email_only ("Log in to Figma to continue", EMAIL field, Log in button, cookie banner). Second link (Prepaid reload) redirected to the same page, so the wall is profile-wide, not per file. Profile still holds 8 figma.com cookies, so the session expired rather than being cleared.
- Per brief, did not sign in or read credentials. Saved the wall screenshot as .scratch/br-940/figma/login-wall.png and stopped. 0 design screenshots, 0 images read except the wall.
- Contrast: 2026-11-03 BR-846 and earlier runs were logged in; this is the first logged-out profile seen. Suggestion: user re-logs in to figma.com in the Playwright browser (visible window), then re-dispatch.
- Calls: 3 Read/ToolSearch, 1 resize, 2 run_code (goto + screenshot), 2 Bash.

## 2026-12-14 BR-940/BR-947 customer mobile web screenshots, Bill payment (TfAG67rRlr0qIeVbRuQSd9) and Prepaid reload (nUoDPq0x3SV0QSmtIt87Ua), SUCCESS

- Method 3a via Playwright MCP, viewport 1600x1000, profile logged in by the user after the earlier block (view-only). Recipe per frame: goto `?node-id=<id>&m=design`, wait 11-12 s, Ctrl+\ (hide UI), Shift+2 (zoom to selection), Escape (drop outline), wait 4-4.5 s (the "Zoom to selection" toast must be gone), then screenshot. A fixed clip (574,26,452x948) fits most phone frames; success/failed frames differ in size, so take a full viewport shot and autocrop with PIL against the grey 226 background.
- What worked: Tab / Shift+Tab walks root-level sibling frames in layer order, and the URL node-id reports the current id with no lag. Use it to discover neighbours of a known id and to batch contact sheets (PIL montage at 0.5 scale) so ids can be matched to content with one image read. Do not press Escape between steps or the walk stops.
- What failed: canvas clicks on the Bill file select the giant wrapper or nothing (URL falls back to the page node), so click selection is unusable. Typing into the canvas fires shortcuts (typing "limit" navigated to another node). Mouse hover leaves a purple outline on a frame in overview shots, so move the mouse to a corner (1590,10) before the screenshot.
- Surprises: node 3893-38786 is Success First fold, the full page is 3910-181942. The reload handoff lives in nUoDPq0x3SV0QSmtIt87Ua, not 6vYhFgNIOmGk9YnLeyj6lZ (admin). The reload landing section header reads "Bill payment > Handoff", so the file reuses the Bill handoff template. No Prepaid reload failed-payment frame exists; the 1-21105 sibling walk shows only success credit, success internet, All services and Enter details variants.
- Cost: about 25 run_code batches, about 12 image reads (contact sheets and a few full shots), roughly 250 probe PNGs created and removed (kept 20 finals). Over-scoping the probe shots was the main time sink; contact sheets of Tab walks are the cheap way to map a file.
- Cleaned .playwright-mcp of this run's console and page files. Never signed in, no credentials read, no tokens logged.
