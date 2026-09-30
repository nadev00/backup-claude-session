# HTML template for the reshaped evidence comment

Jira comment HTML (the Atlassian MCP converts it to ADF). Emit a body fragment only,
no `<html>`/`<body>`, no code fences. Replace the `{...}` parts; drop sections that
have no content (for example, no Builds known means no Builds block).

```html
<p><strong>Dev verification: {PASSED | PASSED WITH GAPS | FAILED}</strong> ({env}, <time datetime="{YYYY-MM-DD}">{D Mon YYYY}</time>)</p>
<p>{One or two sentences: what changed and what must stay the same.}</p>

<h3>Builds</h3>
<ul>
  <li>{repo}: <code>{branch}</code> ({short sha}) {PR smart link if known}</li>
</ul>

<h3>Results</h3>
<table>
  <thead><tr><th>#</th><th>Scenario</th><th>Result</th></tr></thead>
  <tbody>
    <tr><td>1</td><td>{scenario name}</td><td><span data-type="status" data-color="green">PASS</span></td></tr>
    <tr><td>2</td><td>{scenario name}</td><td><span data-type="status" data-color="yellow">NEEDS EVIDENCE</span></td></tr>
    <tr><td>3</td><td>{scenario name}</td><td><span data-type="status" data-color="red">FAIL</span></td></tr>
  </tbody>
</table>

<h3>Scenario 1: {name}</h3>
<p><strong>Given</strong> {starting state}</p>
{original media node(s) for the Before state, moved byte-identical}
<p><strong>When</strong> {action}</p>
{original media node(s) for the action}
<p><strong>Then</strong> {expected result}</p>
{original media node(s) for the After state}

<h3>Scenario 2: {name}</h3>
<p><strong>Given</strong> ...</p>
<p><strong>When</strong> ...</p>
<p><strong>Then</strong> ...</p>
<div data-type="panel-warning"><p>Screenshot needed: {exactly what to capture}</p></div>
```

## Status colors

| Result | `data-color` |
|---|---|
| PASS | `green` |
| NEEDS EVIDENCE | `yellow` |
| FAIL | `red` |

## Media nodes

Copy them exactly as fetched, for example:

```html
<figure data-local-id="8a8376e886c1" data-type="media-single" data-layout="align-start" data-width="834" data-width-type="pixel"><div data-type="media" data-media-type="file" data-id="16a26275-55b8-4b4d-8304-1e7a9efb4059" data-alt="image-20260929-073429.png" data-width="1097" data-height="1046"></div></figure>
```

Do not change the sizing attributes, even if they look inconsistent. The author sized
them on purpose, and changing them is not what the user asked for.

## Allowed nesting reminders

- Media can sit at the top level, in a list item, a panel, or a table cell, but keep it
  at the top level under its Given/When/Then line: that reads best and avoids nesting
  errors.
- Panels cannot contain tables, and tables should not go inside panels.
- No `<section data-type="layout-*">` in Jira.
