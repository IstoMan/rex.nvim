#!/usr/bin/env bash
# Live integration tests for rex.nvim against a real Rex server.
#
# Requires: `rex`, `nvim`, and `python3` on PATH.
# Starts an isolated temporary Rex server, creates a throwaway session/block,
# runs tests/live.lua in headless Neovim with that block's environment, validates
# examples/rex-init.lua via `rex config check`, then tears everything down.
#
# Usage:
#   ./scripts/test-live.sh
#
# The mock suite in ./scripts/test.sh does not require a live server.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

need() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "error: $1 is not installed or not on PATH" >&2
    exit 1
  fi
}

need rex
need nvim
need python3

# Avoid leaking ambient Rex identity into newly created terminals.
unset REX_SESSION REX_BLOCK REX_SERVER REX_CLIENT REX_BIN_DIR || true
# Drop any leftover test-only variables from prior runs in this shell.
unset REX_TEST_WINDOW REX_MOCK_LOG REX_MOCK_EXIT REX_MOCK_ZOOMED REX_MOCK_BAD_JSON || true

echo "==> rex version"
rex version

STATE="$(mktemp -d "${TMPDIR:-/tmp}/rex-nvim-live-XXXXXX")"
SOCK_PATH="$STATE/rex.sock"
SOCK="unix://$SOCK_PATH"
LOG="$STATE/server.log"
SERVER_PID=""
SESSION_ID=""

cleanup() {
  set +e
  if [[ -n "${SESSION_ID}" ]]; then
    rex -S "$SOCK" --autostart=false session kill "$SESSION_ID" >/dev/null 2>&1
  fi
  if [[ -n "${SERVER_PID}" ]] && kill -0 "$SERVER_PID" 2>/dev/null; then
    rex -S "$SOCK" --autostart=false server stop >/dev/null 2>&1
    for _ in 1 2 3 4 5; do
      kill -0 "$SERVER_PID" 2>/dev/null || break
      sleep 0.2
    done
    kill -TERM "$SERVER_PID" 2>/dev/null
    wait "$SERVER_PID" 2>/dev/null
  fi
  rm -rf "$STATE"
}
trap cleanup EXIT

echo "==> starting temporary Rex server"
echo "    state:  $STATE"
echo "    socket: $SOCK"

rex server run \
  --listen "$SOCK" \
  --state-dir "$STATE" \
  --restore=false \
  --log-level warn \
  >"$LOG" 2>&1 &
SERVER_PID=$!

for _ in $(seq 1 50); do
  if [[ -S "$SOCK_PATH" ]] && rex -S "$SOCK" --autostart=false --timeout 1s server status >/dev/null 2>&1; then
    break
  fi
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then
    echo "error: Rex server exited early; log:" >&2
    cat "$LOG" >&2 || true
    exit 1
  fi
  sleep 0.1
done

if [[ ! -S "$SOCK_PATH" ]]; then
  echo "error: Rex server socket never appeared; log:" >&2
  cat "$LOG" >&2 || true
  exit 1
fi

echo "==> creating throwaway session"
CREATED="$(rex -S "$SOCK" --autostart=false session new rex-nvim-live --json --shell=none --keep-open -- sleep 7200)"
SESSION_ID="$(printf '%s' "$CREATED" | python3 -c 'import sys,json; print(json.load(sys.stdin)["session_id"])')"
BLOCK_ID="$(printf '%s' "$CREATED" | python3 -c 'import sys,json; print(json.load(sys.stdin)["initial_windows"][0]["block_ids"][0])')"
echo "    session: $SESSION_ID"
echo "    block:   $BLOCK_ID"

echo "==> verifying Rex terminal environment variables"
ENV_FILE="$STATE/block-env.txt"
# Use -S (not REX_SERVER in the client env) so we see what Rex itself injects
# into a terminal, rather than variables inherited from this script.
rex -S "$SOCK" --autostart=false split -b "$BLOCK_ID" --split=right --focus=false --json --shell=none -- \
  bash -c "printenv | sort > '$ENV_FILE'" >/dev/null

for _ in $(seq 1 50); do
  [[ -s "$ENV_FILE" ]] && break
  sleep 0.1
done
if [[ ! -s "$ENV_FILE" ]]; then
  echo "error: failed to capture environment from a Rex terminal block" >&2
  exit 1
fi

echo "    variables set inside a Rex terminal:"
grep -E '^(REX_|TERM_PROGRAM)' "$ENV_FILE" | sed 's/^/      /' || true

if ! grep -q '^REX_BLOCK=' "$ENV_FILE"; then
  echo "error: REX_BLOCK was not set inside the Rex terminal" >&2
  exit 1
fi

if grep -q '^REX_SESSION=' "$ENV_FILE"; then
  echo "    note: REX_SESSION is present in this terminal"
else
  echo "    note: REX_SESSION is unset in terminals (expected; CLI infers from REX_BLOCK)"
fi
if grep -q '^REX_SERVER=' "$ENV_FILE"; then
  echo "    note: REX_SERVER is present in this terminal"
else
  echo "    note: REX_SERVER is unset in terminals (expected; pass -S / REX_SERVER for non-default servers)"
fi

echo "==> validating examples/rex-init.lua with rex config check"
CONFIG_JSON="$STATE/config-check.json"
if ! rex config check --json "$ROOT/examples/rex-init.lua" >"$CONFIG_JSON"; then
  echo "error: rex config check failed:" >&2
  cat "$CONFIG_JSON" >&2 || true
  exit 1
fi
python3 - "$CONFIG_JSON" <<'PY'
import json, sys

path = sys.argv[1]
with open(path, encoding="utf-8") as fh:
    data = json.load(fh)

def as_list(value):
    if value is None:
        return []
    if isinstance(value, list):
        return value
    if isinstance(value, dict):
        return [value]
    return [value]

errors = as_list(data.get("errors") or data.get("error"))
warnings = as_list(data.get("warnings") or data.get("warning"))
report = data.get("report") or {}
if not errors:
    errors = as_list(report.get("errors"))
if not warnings:
    warnings = as_list(report.get("warnings"))

print(f"    path: {data.get('path')}")
print(f"    bindings: {data.get('bindings')}")
print(f"    errors: {len(errors)}")
print(f"    warnings: {len(warnings)}")

bad = False
if errors:
    bad = True
    print("config errors:", file=sys.stderr)
    for item in errors:
        print(f"  - {item}", file=sys.stderr)
if warnings:
    bad = True
    print("config warnings:", file=sys.stderr)
    for item in warnings:
        print(f"  - {item}", file=sys.stderr)
if data.get("status") in (False, "error", "failed") or data.get("ok") is False:
    bad = True
if bad:
    sys.exit(1)
print("    rex config check: OK (0 errors, 0 warnings)")
PY

echo "==> running Neovim inside a real Rex block (smoke)"
INBLOCK_STATUS="$STATE/inblock-status.txt"
INBLOCK_SCRIPT="$STATE/inblock.lua"
cat >"$INBLOCK_SCRIPT" <<EOF
local f = assert(io.open([[$INBLOCK_STATUS]], "w"))
local cli = require("rex.cli")
f:write("inside=" .. tostring(cli.inside()) .. "\\n")
f:write("block=" .. tostring(cli.block()) .. "\\n")
f:write("rex_server_env=" .. tostring(vim.env.REX_SERVER or "") .. "\\n")
f:write("ok\\n")
f:close()
EOF

rex -S "$SOCK" --autostart=false split -b "$BLOCK_ID" --split=below --label nvim-inblock --focus=false --json --shell=none -- \
  nvim --headless -u "$ROOT/tests/minimal_init.lua" -i NONE \
    -c "luafile $INBLOCK_SCRIPT" \
    -c "qa!" >/dev/null

for _ in $(seq 1 100); do
  [[ -s "$INBLOCK_STATUS" ]] && break
  sleep 0.1
done
if [[ ! -s "$INBLOCK_STATUS" ]]; then
  echo "error: in-block Neovim did not write status" >&2
  exit 1
fi
echo "    in-block Neovim status:"
sed 's/^/      /' "$INBLOCK_STATUS"
if ! grep -q '^inside=true' "$INBLOCK_STATUS"; then
  echo "error: Neovim inside Rex block did not report cli.inside()=true" >&2
  exit 1
fi
if ! grep -q '^ok$' "$INBLOCK_STATUS"; then
  echo "error: in-block Neovim smoke did not complete" >&2
  exit 1
fi

echo "==> headless live suite (inherits real block env)"
# Real terminals set REX_BLOCK. REX_SERVER is exported so this temporary server
# is used. REX_SESSION is intentionally unset to match real terminal env.
export REX_SERVER="$SOCK"
export REX_BLOCK="$BLOCK_ID"
unset REX_SESSION || true

nvim --headless -u "$ROOT/tests/minimal_init.lua" -i NONE -l "$ROOT/tests/live.lua"

echo "==> live checks passed"
