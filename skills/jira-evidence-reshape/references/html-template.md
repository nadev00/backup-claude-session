# HTML template for the evidence comment

Jira comment HTML (the Atlassian MCP converts it to ADF). Emit a body fragment only,
no `<html>`/`<body>`, no code fences. Replace the `{...}` parts. Do not add sections
that are not in this template.

```html
<p><strong>Dev verification: {PASSED | PASSED WITH GAPS | FAILED}</strong> ({env}, <time datetime="{YYYY-MM-DD}">{D Mon YYYY}</time>) {PR link if known}</p>

<table>
  <thead><tr><th>#</th><th>Scenario</th><th>Result</th></tr></thead>
  <tbody>
    <tr><td>1</td><td>{setup: expected result, 15 words at most}</td><td><span data-type="status" data-color="green">PASS</span></td></tr>
    <tr><td>2</td><td>{setup: expected result}</td><td><span data-type="status" data-color="yellow">NEEDS EVIDENCE</span></td></tr>
    <tr><td>3</td><td>{setup: expected result}</td><td><span data-type="status" data-color="red">FAIL</span></td></tr>
  </tbody>
</table>

<p><strong>1.</strong> {what this image proves, 12 words at most}</p>
{media node}
<p><strong>2.</strong> {what this image proves}</p>
{media node}

<p>Not covered: {one line per gap, only when there is a gap}</p>
```

## Status colors

| Result | `data-color` |
|---|---|
| PASS | `green` |
| NEEDS EVIDENCE | `yellow` |
| FAIL | `red` |

## Media nodes

Existing images are copied exactly as fetched, for example:

```html
<figure data-local-id="8a8376e886c1" data-type="media-single" data-layout="align-start" data-width="834" data-width-type="pixel"><div data-type="media" data-media-type="file" data-id="16a26275-55b8-4b4d-8304-1e7a9efb4059" data-alt="image-20260929-073429.png" data-width="1097" data-height="1046"></div></figure>
```

Do not change the sizing attributes of an existing image. The author sized them on
purpose.

New uploads use the node shape from the format guide (`getContentFormatGuide`), with the
`fileId` and collection returned by the upload command.

## Nesting reminders

- Keep media at the top level, directly under its caption line.
- Panels cannot contain tables, and tables should not go inside panels.
- No `<section data-type="layout-*">` in Jira.
