# Claude Code config backup

Portable Claude Code config (`~/.claude`). It only tracks what can be carried to a
new machine. Everything else (logins, transcripts, plugin caches, runtime state) is
blocked by the allowlist in `.gitignore`.

## What is tracked

| Path | Purpose |
|---|---|
| `CLAUDE.md` | Global instructions for every project |
| `settings.json` | Model, effort, hooks, skill overrides, enabled plugins, marketplaces |
| `agents/` | `dr` (Opus, hard tasks) and `sn` (Sonnet, scoped tasks) subagents |
| `commands/` | Slash commands (`/resume` and others) |
| `hooks/` | `resume-progress.py` (compact hook), `claude-mem-strip-read-hook.sh` |
| `skills/` | Personal skills (`synced/` and `*-workspace/` are excluded) |
| `learning.md`, `LEARNING.md` | Bi-weekly review notes |
| `projects/*/memory/` | Per-project memory |

Never commit: `.credentials.json`, `history.jsonl`, `~/.claude.json`, `ccswap/`,
`plugins/cache`, `projects/*.jsonl`. The `.gitignore` already blocks them; do not
force-add them.

## New MacBook setup from scratch

### 1. Base tools

```bash
xcode-select --install
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
brew install git gh
brew install --cask google-chrome
```

Chrome is needed by `chrome-devtools-axi` and the Playwright plugin.

### 2. Node via nvm

The claude-mem plugin looks for Node under `~/.nvm/versions/node`, so use nvm
rather than Homebrew Node.

```bash
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/master/install.sh | bash
exec zsh
nvm install 22
nvm alias default 22
npm i -g chrome-devtools-axi
```

Optional globals used on the old machine: `gh-axi`, `pnpm`, `yarn`.

### 3. Restore this repo into `~/.claude`

Do this before the first `claude` run. Copying through `/tmp` works whether or not
`~/.claude` already exists.

```bash
gh auth login
gh repo clone nadev00/backup-claude-session /tmp/claude-cfg
mkdir -p ~/.claude
cp -R /tmp/claude-cfg/. ~/.claude/
rm -rf /tmp/claude-cfg
```

### 4. Rename project memory folders to Mac paths

Claude Code keys memory by the project's absolute path. Linux `/home/anhpn/...`
becomes `/Users/<you>/...`. This assumes the same `~/Code/...` layout.

```bash
cd ~/.claude/projects
for d in -home-anhpn-*; do mv -- "$d" "-Users-$USER-${d#-home-anhpn-}"; done
ls
```

### 5. Install Claude Code and log in

```bash
curl -fsSL https://claude.ai/install.sh | bash
claude
```

Inside Claude, run `/login`. On macOS the login is stored in the Keychain, not in
`.credentials.json`.

### 6. Plugins

Only these five are enabled in `settings.json`:

```bash
claude plugin marketplace add thedotmack/claude-mem
claude plugin install frontend-design@claude-plugins-official
claude plugin install atlassian@claude-plugins-official
claude plugin install security-guidance@claude-plugins-official
claude plugin install playwright@claude-plugins-official
claude plugin install claude-mem@thedotmack
```

If `claude-plugins-official` is not found, add it first with
`claude plugin marketplace add anthropics/claude-plugins-official`.

After installing (and after every claude-mem update), strip claude-mem's Read
rewrite hook:

```bash
sh ~/.claude/hooks/claude-mem-strip-read-hook.sh
```

claude-mem runs a local worker on `localhost:37777` and sets up Bun on first run.
If the worker will not start, install Bun with `brew install oven-sh/bun/bun`.

### 7. MCP servers

`figma-console` is user-scoped and lives in `~/.claude.json`, which is not tracked.
Add it again with your Figma token:

```bash
claude mcp add --scope user \
  --env FIGMA_ACCESS_TOKEN=<your-figma-token> \
  --env ENABLE_MCP_APPS=true \
  figma-console -- npx -y figma-console-mcp@latest
```

Project-scoped MCPs (`atlassian` for api-blacklist, `stitch` for poc-side-project)
are added per project when needed.

### 8. Optional: carry over claude-mem history

Only `claude-mem.db` is worth copying (about 180 MB). Skip `chroma/` and `logs/`.
On the old machine, stop Claude sessions first so the `-wal` file is merged in.

```bash
mkdir -p ~/.claude-mem
scp anhpn@<old-machine>:~/.claude-mem/claude-mem.db ~/.claude-mem/
```

### 9. Verify

Inside `claude`:

- `/doctor` reports no errors
- `/agents` lists `dr` and `sn`
- `/skills` lists the personal skills (figma-read, manager-brief, mongodb-engineering, and others)
- `/mcp` shows `figma-console` connected
- A new session prints the `chrome-devtools-axi` SessionStart output

### 10. Retire the old machine

Run `/logout` in Claude Code on the old machine so its old tokens stop working.

## Known leftovers

- `skills/{caveman*,tdd,to-prd,to-issues,grill-me,improve-codebase-architecture,setup-matt-pocock-skills,cavecrew}`
  are symlinks into `~/.agents/skills`, which is not in this repo. They are broken
  on a fresh machine but disabled in `skillOverrides`, so they are harmless.
- `commands/{add-account,swap}.md` depend on `ccswap`, which is not carried over.

## Keeping it in sync

```bash
cd ~/.claude
git status
git add -A
git commit -m "chore: update claude config"
git push
```

`git add -A` is safe here because `.gitignore` is an allowlist: only the paths
above can be staged. To track a new top-level file, add a `!<name>` line to
`.gitignore`.
