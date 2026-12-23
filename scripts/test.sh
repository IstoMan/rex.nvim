#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "==> luacheck"
luacheck lua plugin tests --no-color

echo "==> Lua load check"
nvim --headless -u NONE -i NONE \
  --cmd "set runtimepath+=$ROOT" \
  -c "lua local files = vim.fn.glob('lua/rex/*.lua', false, true); vim.list_extend(files, {'plugin/rex.lua', 'examples/rex-init.lua', 'tests/minimal_init.lua', 'tests/run.lua', 'tests/live.lua'}); for _, f in ipairs(files) do local chunk, err = loadfile(f); if not chunk then error(f .. ': ' .. tostring(err)) end end" \
  -c "qa!"

echo "==> headless test suite"
nvim --headless -u "$ROOT/tests/minimal_init.lua" -i NONE -l "$ROOT/tests/run.lua"

echo "==> checkhealth rex"
HEALTH_LOG="$(mktemp)"
trap 'rm -f "$HEALTH_LOG"' EXIT
REX_SESSION=session:health REX_BLOCK=block:health REX_SERVER=unix:///tmp/rex-health.sock \
  PATH="$ROOT/tests/mock:$PATH" \
  nvim --headless -u "$ROOT/tests/minimal_init.lua" -i NONE \
  -c "checkhealth rex" \
  -c "w! $HEALTH_LOG" \
  -c "qa!"
if grep -E "^- ERROR|E[0-9]{2,}:" "$HEALTH_LOG"; then
  echo "checkhealth reported errors:"
  cat "$HEALTH_LOG"
  exit 1
fi
echo "checkhealth output:"
cat "$HEALTH_LOG"

echo "==> all checks passed"
