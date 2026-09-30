# figma-read procedure (for the sn subagent)

Work through the method ladder top to bottom. Stop climbing as soon as you have what the
brief asks for. Record every probe result (worked, failed, and why) because it goes into
the field notes.

Status markers: VERIFIED means seen working on this account. UNTESTED means taken from
official docs but not yet run here. Update field-notes.md when you change a status.

## 0. Parse the link

```bash
URL='<figma url>'
KEY=$(echo "$URL" | sed -E 's#https?://[^/]+/(file|design|board|proto|make)/([^/?]+).*#\2#')
NODE=$(echo "$URL" | sed -nE 's/.*node-id=([^&#]+).*/\1/p' | tr '-' ':')
CACHE=~/.cache/figma-read; mkdir -p "$CACHE"
echo "$KEY $NODE"
```

URL `node-id=2491-60849` is API id `2491:60849`. `/board/` means FigJam.

## 1. Cache first

If `$CACHE/${KEY}_${NODE//:/_}.json` exists and is younger than 7 days, skip to step 2b
and query it. Never re-fetch a board you already have: the API quota is tiny.
The cache only holds REST responses; browser runs (step 3) write nothing to it.

## 2. REST API (UNTESTED), only if a token file exists

Token lives in `~/.config/figma/token` (chmod 600). If the file is missing, skip to
step 3. Do not ask the user for a token mid-task.

Quota: GET file, GET file nodes and GET images are Tier 1. View and Collab seats get
"up to 20/month" per the table, while the same page's prose says 6, and it may be lower
under load. The plan that owns the file decides, not your best seat elsewhere.
Source: https://developers.figma.com/docs/rest-api/rate-limits/ . Budget one nodes call
and at most one images call per board.

### 2a. One nodes call, saved to cache

```bash
OUT="$CACHE/${KEY}_${NODE//:/_}.json"
curl -sS -D "$CACHE/last-headers.txt" -H "X-Figma-Token: $(cat ~/.config/figma/token)" \
  "https://api.figma.com/v1/files/$KEY/nodes?ids=$NODE" -o "$OUT"
head -1 "$CACHE/last-headers.txt"; grep -i '^x-figma\|^retry-after' "$CACHE/last-headers.txt"
```

No node id in the URL: use `https://api.figma.com/v1/files/$KEY` (root is `.document`).
HTTP 429: note `Retry-After`, `X-Figma-Rate-Limit-Type` and `X-Figma-Plan-Tier` in the
field notes, delete the partial `$OUT`, go to step 3. Never pass `geometry=paths`.

### 2b. Extract text, frames and arrows with jq (never cat the raw JSON)

The filters were only tested on a hand-made sample. If a field name is wrong, inspect
one node with `jq '.. | objects | select(.type=="CONNECTOR") ' "$OUT" | head -40` and fix
the filter, then record the fix in field-notes.md.

```bash
jq -r 'def w($p): if type=="object" then ((if .type=="SECTION" or .type=="FRAME" then .name else $p end) as $q | (if (.characters? // null) != null and .type!="CONNECTOR" then [$q,.id,.type,.characters] | @tsv else empty end), (.children[]? | w($q))) else empty end; (.nodes[]?.document // .document) | w("")' "$OUT" > "$CACHE/text.tsv"

jq -r '.. | objects | select(.type=="CONNECTOR") | [.id,(.connectorStart.endpointNodeId // "free"),(.connectorEnd.endpointNodeId // "free"),(.connectorStartStrokeCap // "NONE"),(.connectorEndStrokeCap // "NONE"),(.characters // "")] | @tsv' "$OUT" > "$CACHE/arrows.tsv"

jq -r '.. | objects | select(.type=="FRAME" or .type=="SECTION") | [.id,.type,.name,(.absoluteBoundingBox.x // 0),(.absoluteBoundingBox.y // 0),(.absoluteBoundingBox.width // 0),(.absoluteBoundingBox.height // 0)] | @tsv' "$OUT" > "$CACHE/frames.tsv"
wc -l "$CACHE"/*.tsv
```

Arrow direction: the end whose cap is `TRIANGLE_ARROW` or `LINE_ARROW` is the target.
Order frames by following arrows, and by x then y for frames with none.

### 2c. Render only frames whose visuals matter, in one call

Mockups drawn as images or flattened groups have no text nodes, so a frame with little
text in `text.tsv` needs a render. Put all such ids in one call:

```bash
IDS='<id1>,<id2>'   # comma separated, one call
curl -sS -H "X-Figma-Token: $(cat ~/.config/figma/token)" \
  "https://api.figma.com/v1/images/$KEY?ids=$IDS&format=png&scale=1" \
  | jq -r '.images | to_entries[] | select(.value != null) | "\(.key) \(.value)"' \
  | while read id url; do curl -sS "$url" -o "<output dir>/figma/${id//:/_}.png"; done
```

Pick `scale` so the long edge lands near 1200 px (`1200 / width`, between 0.01 and 4).
Downloading the returned URLs is not an API call.

## 3. Browser, no quota (Playwright MCP)

The account is logged in to figma.com in the Playwright browser. If you land on a login
page, use the login fallback from the brief. Close the "You can only view and comment"
banner (its X, a role-based click works) before any screenshot.

Viewport: set it to 1600 x 1000 first (`browser_resize` or `page.setViewportSize`). All
clip numbers below assume that size.

`browser_run_code_unsafe` has no `require`, so it cannot write arbitrary files, but
`page.screenshot({ path })` does write to disk. Return paths, not image data.

### 3a. One tight screenshot per frame (VERIFIED on BR-727)

Aim for one readable image per frame, not zoom loops.

1. Overview once: press `Shift+1`, save one screenshot to a file. From it, note the
   rows and the approximate screen position of every frame in scope.
2. For each frame in reading order, inside `browser_run_code_unsafe`: at the `Shift+1`
   overview, click the frame's center (one click selects the top-level frame, even on
   view-only), press `Shift+2` (zoom to selection), wait about 800 ms, press `Escape` to
   drop the selection outline, then
   `page.screenshot({ path, clip: { x: 100, y: 40, width: 1300, height: 900 } })`.
   A zoomed frame lands at about x 144 to 1396, y 46 to 870, so this clip holds the
   whole frame and excludes the Figma top bar and bottom toolbar. Press `Shift+1` again
   before the next frame. Batch several frames per call once positions are known.
3. Check the first shot before batching the rest. If an edge is cut, fix the clip once,
   then batch.
4. Read each image once, transcribe it into the report immediately, and do not open it
   again. If one word is too small, re-shoot only that region with a tighter clip. Do not
   zoom and pan around it.

Token facts: an image costs about (width / 28) x (height / 28) tokens up to a cap, so a
tight clip is far cheaper than a full screenshot that shrinks the text. JPEG saves bytes,
not tokens; keep PNG if small text blurs.

### 3b. Annotation labels above frames

The small text labels above frames (for example "Single service biller details page")
are outside the `Shift+2` view.

1. Try first (UNTESTED): right after `Shift+2` on a frame, press `-` once (zoom out one
   step) and take a clip that includes the strip above the frame. If the label is
   readable, shoot every labelled frame this way, so the label and frame are one image.
2. Fallback (VERIFIED, costly): at the `Shift+1` overview, click the label text itself,
   press `Shift+2` (zooms to the tiny text), screenshot a full-width strip
   (`clip: { x: 0, y: 440, width: 1600, height: 120 }`), then stitch all strips into one
   image with Python PIL (`Image.paste`) so a single Read covers them. Labels are about
   4 px tall at the overview, so a click can miss: after two misses, zoom the overview
   one step in and retry rather than guessing more y values.

Only frames that carry a label need this. Record in the report which frames have none.

### 3c. Export (only with edit access)

FigJam export needs can-edit, so on view-only boards skip it.

### Tried and not useful on view-only (do not run by default)

- `window.figma` Plugin API global: absent on view-only boards (BR-727, 2026-09-29).
  Only bundler and timer globals exist. Retry only if the user has edit access.
- Screen-reader text copy (Ctrl+/, "Accessibility settings", "Adapt content for screen
  readers"): only exposes frame names and one annotation around the focused node;
  mockup content is an opaque "Custom item" and Tab does not advance through the board.
  If you ever retry it, type into the quick actions box with `page.keyboard.type` (not
  `browser_type`, which cannot target the body) and click the result with testid
  `accessibility-settings`.

## 4. Report format (`<output dir>/figma-flow.md`)

Transcribe text verbatim, typos included. Before writing "(sic)" on any word, look at
that word in the image again; a wrong "(sic)" is worse than none, because the reader
will treat it as a design bug. Name the frame the typo is in. No em dashes.

- Header: link, file key, node id, method used (2 or 3a), date.
- Board layout: rows or clusters, and which are in scope.
- For every in-scope frame, in flow order:
  - title or annotation text above it, and its screenshot file
  - every field: label, control type, placeholder, default or prefilled value,
    optional or required (only "(Optional)" labels count, say when it is implied),
    options, units or prefixes, helper and validation text
  - buttons and their enabled or disabled state
  - outgoing arrows: target frame and trigger
  - toasts, dialogs, and their exact wording
- Out-of-scope rows: one line per frame.
- "Not designed": states a developer will need that the board does not show (errors,
  validation, empty states, missing steps).
- "Open questions": ambiguities and contradictions between frames.
- "Run metrics": method, API calls used, tool calls, screenshots taken and read, probes
  tried with results.
