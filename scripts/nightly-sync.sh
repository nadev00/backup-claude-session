#!/bin/sh
set -eu

cd "$HOME/.claude"

git add -A

if ! git diff --cached --quiet; then
  git commit -q -m "chore: sync $(date +%F)"
  echo "$(date '+%F %T') committed $(git rev-parse --short HEAD)"
fi

git push -q origin HEAD
echo "$(date '+%F %T') push ok"
