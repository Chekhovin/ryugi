#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
HOOK="$REPO_ROOT/hooks/run-hook.cmd"
. "$SCRIPT_DIR/hook-bin-path.sh"
BIN="$(test_hook_bin "$REPO_ROOT")" || exit 1
NO_NODE="/usr/bin:/bin"
SESSION=9d2b7c11-5e3f-4a8b-8c6d-1a2b3c4d5e6f
CHANGED='Changed by others since you last looked:\nartboard/home · human in the viewer\n  set color: red on <h1> in pages/a.html'

FAILURES=0
TEST_ROOT="$(mktemp -d)"
HUBS=()
cleanup() {
  for pid in "${HUBS[@]}"; do kill "$pid" 2>/dev/null || true; done
  rm -rf "$TEST_ROOT"
}
trap cleanup EXIT

pass() { echo "  [PASS] $1"; }
fail() {
  echo "  [FAIL] $1"
  FAILURES=$((FAILURES + 1))
}

project() {
  local dir="$TEST_ROOT/$1"
  mkdir -p "$dir/.ryugi/artifacts/.state"
  printf '{"type":"server-started","url":"http://127.0.0.1:9/?key=k"}\n' > "$dir/.ryugi/artifacts/.state/server-info"
  printf '%s\n' "$dir"
}

start_hub() {
  local dir="$1" reply="$2" ready="$TEST_ROOT/port-$RANDOM-$RANDOM"
  node -e '
const http = require("http"), fs = require("fs");
const [reply, log, ready] = process.argv.slice(1);
const server = http.createServer((req, res) => {
  let body = "";
  req.on("data", (chunk) => (body += chunk));
  req.on("end", () => {
    fs.appendFileSync(log, req.url + " " + body + "\n");
    res.writeHead(reply === "404" ? 404 : 200, { "content-type": "application/json" });
    res.end(reply === "404" ? "{}" : reply);
  });
});
server.listen(0, "127.0.0.1", () => fs.writeFileSync(ready, String(server.address().port)));
setTimeout(() => process.exit(0), 120000);
' "$reply" "$dir/hub-requests.log" "$ready" &
  HUBS+=("$!")
  for _ in $(seq 1 100); do [[ -s "$ready" ]] && break; sleep 0.05; done
  printf '{"type":"server-started","url":"http://127.0.0.1:%s/?key=k"}\n' "$(cat "$ready")" > "$dir/.ryugi/artifacts/.state/server-info"
}

write_selection() {
  mkdir -p "$1/.ryugi/artifacts/.state/artboard/node-id"
  cat > "$1/.ryugi/artifacts/.state/artboard/node-id/selection.json" << 'JSON'
{ "artifact": "artboard/node-id", "updatedAt": "2026-10-20T13:00:00.000Z",
  "selected": [{ "id": "hero-2#12", "board": "hero-2", "file": "pages/main/hero-2.html", "tag": "div", "path": "body > div", "name": "Team", "text": "Team", "html": "<div>Team</div>", "tweaks": [] }],
  "more": 0, "tweaks": [],
  "removed": [{ "id": "hero-2#9", "board": "hero-2", "file": "pages/main/hero-2.html", "tag": "small", "path": "body > small", "name": "fine print" }],
  "nodes": [{ "id": "hero-2#5", "board": "hero-2", "file": "pages/main/hero-2.html", "tag": "span", "path": "body > span", "name": "c2" }] }
JSON
}

write_comments() {
  local thread='{ "version": 1, "threads": [{ "id": "t1", "anchor": { "blockId": "b1" }, "status": "open", "statusAt": "2026-10-21T08:00:00.000Z", "statusBy": "human", "messages": [{ "id": "m1", "author": "human", "text": "why?", "at": "2026-10-21T08:00:00.000Z" }] }] }'
  mkdir -p "$1/.ryugi/artifacts/document/relay" "$1/.ryugi/preview/p1"
  printf '%s' "$thread" > "$1/.ryugi/artifacts/document/relay/comments.json"
  printf '%s' "$thread" > "$1/.ryugi/preview/p1/comments.json"
}

run_hook() {
  local dir="$1" prompt="$2"
  shift 2
  printf '{"hook_event_name":"UserPromptSubmit","cwd":"%s","prompt":"%s"}' "$dir" "$prompt" \
    | env -i PATH="$NO_NODE" HOME="$TEST_ROOT" RYUGI_HOOK_BIN="$BIN" CLAUDE_PROJECT_DIR="$dir" "$@" bash "$HOOK" user-prompt-submit
}

expect() {
  local description="$1" output="$2" needle="$3"
  if [[ "$output" == *"$needle"* ]]; then pass "$description"; else
    fail "$description"
    echo "    missing: $needle"
    echo "$output" | sed 's/^/      /'
  fi
}

expect_empty() {
  local description="$1" output="$2"
  if [[ -z "$output" ]]; then pass "$description"; else
    fail "$description"
    echo "$output" | sed 's/^/      /'
  fi
}

echo "UserPromptSubmit hook"

dir="$(project quiet)"
write_selection "$dir"
write_comments "$dir"
expect_empty "injects no selection and no comment reminders" "$(run_hook "$dir" "把 hero-2#5 改一下" CLAUDE_CODE_SESSION_ID="$SESSION")"

dir="$(project changed)"
write_selection "$dir"
start_hub "$dir" "{\"text\":\"$CHANGED\"}"
out="$(run_hook "$dir" "继续" CLAUDE_CODE_SESSION_ID="$SESSION")"
expect "adds what others changed, as the hub reports it" "$out" 'set color: red on <h1> in pages/a.html'
if [[ "$out" != *"hero-2#"* ]]; then pass "adds nothing but the changes"; else fail "adds nothing but the changes"; fi
expect "asks the hub for this session's changes" "$(cat "$dir/hub-requests.log")" "/api/agent/v1/session-changes?key=k {\"host\":\"claude\",\"session\":\"$SESSION\""
expect_empty "asks nothing without a session id" "$(run_hook "$dir" "继续")"

dir="$(project old-hub)"
start_hub "$dir" "404"
expect_empty "is silent when the hub has no session-changes endpoint" "$(run_hook "$dir" "继续" CLAUDE_CODE_SESSION_ID="$SESSION")"

dir="$(project stopped)"
rm "$dir/.ryugi/artifacts/.state/server-info"
expect_empty "is silent when no server is running" "$(run_hook "$dir" "继续" CLAUDE_CODE_SESSION_ID="$SESSION")"
expect_empty "is silent in projects without artifacts" "$(run_hook "$TEST_ROOT/none" "继续" CLAUDE_CODE_SESSION_ID="$SESSION")"

dir="$(project repo)"
mkdir -p "$dir/.git" "$dir/packages/app"
start_hub "$dir" "{\"text\":\"$CHANGED\"}"
expect "finds the repository's hub from a session in a subdirectory" "$(run_hook "$dir/packages/app" "继续" CLAUDE_CODE_SESSION_ID="$SESSION")" 'artboard/home · human in the viewer'

dir="$(project omp)"
start_hub "$dir" "{\"text\":\"$CHANGED\"}"
out="$(printf '{"hook_event_name":"UserPromptSubmit","session_id":"%s","cwd":"%s"}' "$SESSION" "$dir" | env -i PATH="$NO_NODE" HOME="$TEST_ROOT" RYUGI_HOOK_HOST=omp "$BIN" context)"
expect "prints the changes when an extension runs it directly" "$out" 'artboard/home · human in the viewer'
expect "asks as the extension's host" "$(cat "$dir/hub-requests.log")" "{\"host\":\"omp\",\"session\":\"$SESSION\""

if grep -q '"UserPromptSubmit"' "$REPO_ROOT/hooks/hooks.json"; then pass "is registered in hooks.json"; else fail "is registered in hooks.json"; fi

echo "Antigravity PreInvocation"
AGY_SESSION=0b5f6c1e-3f0a-4a52-9d0e-6a4d3c2b1a00
agy_dir="$(project agy-changed)"
write_selection "$agy_dir"
start_hub "$agy_dir" "{\"text\":\"$CHANGED\"}"

agy() {
  env -i PATH="$NO_NODE" HOME="$TEST_ROOT" RYUGI_HOOK_BIN="$BIN" "$@" bash "$HOOK" user-prompt-submit
}

injected() {
  node -e '
const data = JSON.parse(require("fs").readFileSync(0, "utf8"));
const msg = data.injectSteps?.[0]?.systemMessage?.systemMessage || "";
if (!msg.includes("artboard/home · human in the viewer") || msg.includes("hero-2#")) process.exit(1);
'
}

out="$(printf '{"hookEventName":"PreInvocation","conversationId":"%s","cwd":"%s","lastUserInput":"继续","invocationNum":0}' "$AGY_SESSION" "$agy_dir" | agy ANTIGRAVITY_AGENT=1)"
if printf '%s' "$out" | injected; then pass "wraps the changes in injectSteps on invocationNum 0"; else
  fail "wraps the changes in injectSteps on invocationNum 0"
  echo "$out" | sed 's/^/      /'
fi
expect "asks the hub as the Antigravity conversation" "$(cat "$agy_dir/hub-requests.log")" "\"host\":\"antigravity\",\"session\":\"$AGY_SESSION\""

out="$(printf '{"hookEventName":"PreInvocation","conversationId":"%s","cwd":"%s","lastUserInput":"继续","invocationNum":1}' "$AGY_SESSION" "$agy_dir" | agy ANTIGRAVITY_AGENT=1)"
if [[ "$out" == "{}" ]]; then pass "emits {} when invocationNum > 0"; else fail "emits {} when invocationNum > 0 ($out)"; fi

agy_empty_dir="$(project agy-empty)"
rm "$agy_empty_dir/.ryugi/artifacts/.state/server-info"
out="$(printf '{"hookEventName":"PreInvocation","conversationId":"%s","cwd":"%s","lastUserInput":"hello","invocationNum":0}' "$AGY_SESSION" "$agy_empty_dir" | agy ANTIGRAVITY_AGENT=1)"
if [[ "$out" == "{}" ]]; then pass "emits {} when no server is running"; else fail "emits {} when no server is running ($out)"; fi

agy_quiet_dir="$(project agy-quiet)"
write_selection "$agy_quiet_dir"
out="$(printf '{"hookEventName":"PreInvocation","conversationId":"%s","cwd":"%s","lastUserInput":"hero-2#5","invocationNum":0}' "$AGY_SESSION" "$agy_quiet_dir" | agy ANTIGRAVITY_AGENT=1)"
if [[ "$out" == "{}" ]]; then pass "emits {} when only a selection exists"; else fail "emits {} when only a selection exists ($out)"; fi

out="$(printf '{"hookEventName":"PreInvocation","conversationId":"%s","workspacePaths":["%s"],"lastUserInput":"继续"}' "$AGY_SESSION" "$agy_dir" | agy ANTIGRAVITY_AGENT=1)"
if printf '%s' "$out" | injected; then pass "handles omitted invocationNum and the workspacePaths[0] fallback"; else
  fail "handles omitted invocationNum and the workspacePaths[0] fallback"
  echo "$out" | sed 's/^/      /'
fi

out="$(printf '{"hookEventName":"PreInvocation","conversationId":"%s","cwd":"%s/nonexistent-dir"}' "$AGY_SESSION" "$TEST_ROOT" | agy ANTIGRAVITY_AGENT=1)"
if [[ "$out" == "{}" ]]; then pass "emits {} cleanly when cwd does not exist"; else fail "emits {} cleanly when cwd does not exist ($out)"; fi

out="$(printf '{"hookEventName":"PreInvocation","conversationId":"%s","cwd":"%s","lastUserInput":"继续","invocationNum":0}' "$AGY_SESSION" "$agy_dir" | agy PLUGIN_ROOT="$REPO_ROOT")"
if printf '%s' "$out" | injected; then pass "works with PLUGIN_ROOT even without ANTIGRAVITY_AGENT"; else
  fail "works with PLUGIN_ROOT even without ANTIGRAVITY_AGENT"
  echo "$out" | sed 's/^/      /'
fi

out="$(printf '{"hook_event_name":"UserPromptSubmit","cwd":"%s","prompt":"继续"}' "$agy_dir" | agy ANTIGRAVITY_AGENT=1 CLAUDE_PROJECT_DIR="$agy_dir" CLAUDE_CODE_SESSION_ID="$SESSION")"
expect "a Claude Code hook under an inherited ANTIGRAVITY_AGENT=1 still prints plain text" "$out" 'artboard/home · human in the viewer'

if [[ "$FAILURES" -gt 0 ]]; then
  echo "FAILED: $FAILURES"
  exit 1
fi
echo "All passed"
