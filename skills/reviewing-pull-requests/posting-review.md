# Posting a review with gh api

One request creates the review, all inline comments, and the verdict together, so the
author gets a single notification.

```bash
gh pr view N --json headRefOid --jq .headRefOid   # anchor SHA
```

```json
{
  "commit_id": "<head sha>",
  "event": "REQUEST_CHANGES",
  "body": "praise: ...\n\nRequesting changes for ...",
  "comments": [
    {
      "path": "src/path/file.ts",
      "line": 343,
      "side": "RIGHT",
      "body": "issue (blocking): this publishes the merchant `apiKey` to the customer device.\n\n`OtacPayment` stores `apiKey` (otac-payment.schema.ts:119) and `db2api` only strips `_`-prefixed keys.\n\nSuggest an explicit whitelist of fields instead of the whole document."
    }
  ]
}
```

```bash
gh api -X POST repos/<owner>/<repo>/pulls/N/reviews --input review.json \
  --jq '{id,state,html_url}'
gh api repos/<owner>/<repo>/pulls/N/comments \
  --jq '.[] | select(.user.login!="<ci-bot>") | "\(.path):\(.line) \(.body[0:40])"'
```

Notes:
- `line` must be a line present in the diff on the given `side`; otherwise the API rejects
  the whole review. Verify with `git show <sha>:<path> | sed -n 'L,Lp'`.
- A ```suggestion block replaces exactly the anchored line(s); include any closing bracket
  the replaced line contained.
- `event` is `APPROVE`, `REQUEST_CHANGES`, or `COMMENT`.
