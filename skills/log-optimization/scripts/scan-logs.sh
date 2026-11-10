#!/usr/bin/env bash
# Read-only logging audit for a Node.js/NestJS service.
# Usage: scan-logs.sh <repo-dir> [gitops-service-dir]
# Prints a markdown inventory: logger stack, level sources, call counts,
# PII/secret hotspots, redact coverage, correlation wiring.
# Matches only the first line of multi-line log calls; treat counts as a floor.
# One-off src/scripts and migrations are excluded (not steady-state prod traffic).

set -uo pipefail

REPO="${1:?usage: scan-logs.sh <repo-dir> [gitops-service-dir]}"
GITOPS="${2:-}"
cd "$REPO" || exit 1

SRC="src"
G=(grep -rnE --include='*.ts' --exclude='*.spec.ts' --exclude='*.test.ts' --exclude-dir=node_modules --exclude-dir=dist --exclude-dir=__mocks__ --exclude-dir=scripts --exclude-dir=migrations)

LOGCALL='\b(errorLog|warnLog|infoLog|debugLog|traceLog|fatalLog)\(|\b(this\.)?(logger|log|pinoLogger|loggerService|_logger)\.(trace|debug|info|log|warn|error|fatal|verbose)\(|\bLogger\.(log|error|warn|debug|verbose)\(|\bconsole\.(log|error|warn|info|debug)\('

section() { printf '\n## %s\n\n' "$1"; }
hits() { "${G[@]}" "$@" "$SRC" 2>/dev/null; }
count() { hits "$@" | wc -l | tr -d ' '; }
show() { local n="$1"; shift; local out; out=$(hits "$@" | head -n "$n"); if [ -n "$out" ]; then printf '```\n%s\n```\n' "$out"; else echo "_none_"; fi; }

printf '# Log audit: %s\n\nScanned: %s/%s at %s (git %s)\n' \
  "$(basename "$(pwd)")" "$(pwd)" "$SRC" "$(date -u +%Y-%m-%dT%H:%MZ)" \
  "$(git rev-parse --abbrev-ref HEAD 2>/dev/null)@$(git rev-parse --short HEAD 2>/dev/null)"

section "1. Logger stack (package.json)"
for p in pino pino-http nestjs-pino pino-pretty winston express-http-context cls-hooked newrelic @opentelemetry/instrumentation-pino pino-test; do
  v=$(grep -oE "\"$p\": *\"[^\"]+\"" package.json 2>/dev/null | head -1 | cut -d'"' -f4)
  [ -n "$v" ] && echo "- $p: $v"
done
echo
echo "Logger-related files:"
find "$SRC" -path '*/node_modules' -prune -o -type f \( -iname '*logger*' -o -path '*/logger/*' -o -iname '*interceptor*' -o -iname '*exception*filter*' -o -iname '*http-body*' \) -print 2>/dev/null | grep -v -E '\.spec\.ts$' | sed 's/^/- /'

section "2. Level sources (resolve the effective prod level from all of these)"
for f in config/*.y*ml config/*.json; do
  [ -f "$f" ] || continue
  grep -nE '^\s*(level|enabled|autoLogging|pretty)\s*:' "$f" 2>/dev/null | sed "s|^|$f:|"
done
grep -rnE 'LOG(GER)?_LEVEL|LOG_ENABLED|LOGGER_ENABLED' config/ 2>/dev/null
if [ -n "$GITOPS" ] && [ -d "$GITOPS" ]; then
  echo
  echo "gitops ($GITOPS):"
  grep -rnE '(^|[^A-Z_])LOG(GER)?_[A-Z_]*=' "$GITOPS" 2>/dev/null | grep -v NEWRELIC
fi

section "3. Log call volume by call site (first line only)"
echo "| pattern | sites |"
echo "|---|---|"
for lvl in trace debug verbose info log warn error fatal; do
  n=$(hits "\b(this\.)?(logger|log|pinoLogger|loggerService|_logger)\.${lvl}\(|\b${lvl}Log\(|\bLogger\.${lvl}\(" | wc -l | tr -d ' ')
  [ "$n" != "0" ] && echo "| $lvl | $n |"
done
echo "| console.* | $(count '\bconsole\.(log|error|warn|info|debug)\(') |"
echo "| all | $(count "$LOGCALL") |"
echo
echo "Files with most log call sites:"
hits "$LOGCALL" | cut -d: -f1 | sort | uniq -c | sort -rn | head -10 | sed 's/^/    /'

section "4a. Whole headers / bodies / responses dumped"
show 40 'headers: *req\.headers|body: *req\.body|req\??\.body\b.*(Log|log|logger)|req\.raw\.body|LOG_REQUEST|LOG_RESPONSE|response: *res\b|getHttpRequestLog'

section "4b. Values interpolated into the message string (redact cannot see these)"
show 40 "($LOGCALL)[^)]*\`[^\`]*\\$\\{"

section "4c. Log calls whose line names a secret or PII field"
show 60 "($LOGCALL).*(token|secret|password|passwd|\bpin\b|otp|otac|signature|checksum|apiKey|api_key|authorization|cookie|card|\bpan\b|cvv|email|phone|mobile|msisdn|nric|mykad|icNo|accountNo|accountNumber|address|firstName|lastName|fullName)"

section "4d. Whole downstream payloads logged (data/result/response/payload/body/params as an argument)"
show 60 "($LOGCALL) *\\(? *\\{?[^)]*\\b(data|result|response|payload|body|params|message|dto|Dto)\\b"

section "4e. Whole error objects logged (axios errors carry config.headers and config.data)"
echo "Sites: $(count "($LOGCALL).*\\b(error|err|e)\\b *[,})]")"
show 15 "($LOGCALL).*\\b(error|err|e)\\b *[,})]"

section "4f. console.* calls"
show 20 '\bconsole\.(log|error|warn|info|debug)\('

section "5. Redact backstop coverage"
RFILES=$(grep -rlE 'redact' config/ "$SRC" --include='*.y*ml' --include='*.ts' --include='*.json' 2>/dev/null | grep -v spec)
echo "Files defining redaction: ${RFILES:-none}" | tr '\n' ' '
echo
echo
echo "| key | present in a redact path |"
echo "|---|---|"
for k in authorization cookie set-cookie access-token accessToken refreshToken token password pin otp otac signature checksum x-api-key apiKey secret cardNumber pan cvv email phone mobile nric accountNo accountNumber address; do
  if [ -n "$RFILES" ] && grep -qiE "(^|[^a-z0-9_-])${k}([^a-z0-9_-]|\$)" $RFILES 2>/dev/null; then echo "| $k | yes |"; else echo "| $k | **no** |"; fi
done
DEPTH=$(grep -hE "^\s*-\s*['\"]?[][*a-zA-Z_\"'.-]+['\"]?\s*\$" $(echo "$RFILES" | grep -E '\.ya?ml$') 2>/dev/null \
  | sed -E 's/^\s*-\s*//; s/\["[^"]*"\]/.K/g' | awk -F'.' '{ if (NF > m) m = NF } END { print m + 0 }')
echo
echo "Deepest YAML redact path: ${DEPTH:-0} segments. pino matches one level per segment or *, with no recursive wildcard, so a key nested deeper than every listed path leaks."

section "6. Correlation and context"
echo "- pino mixin: $(count '\bmixin\s*[:(]') sites"
echo "- express-http-context: $(count 'express-http-context') imports"
echo "- AsyncLocalStorage: $(count 'AsyncLocalStorage') sites"
echo "- correlation/request id read inside log calls: $(count "($LOGCALL).*(correlationId|requestId|traceId|trace_id)")"
echo "- genReqId / customProps / customLogLevel / quietReqLogger: $(count 'genReqId|customProps|customLogLevel|quietReqLogger')"
echo "- autoLogging settings:"
show 5 'autoLogging'
