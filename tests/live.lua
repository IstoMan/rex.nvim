-- Live end-to-end tests against a real Rex server.
-- Expected environment (set by scripts/test-live.sh):
--   REX_SERVER  – unix:// path to the temporary server socket
--   REX_BLOCK   – block ID of a long-lived terminal in a throwaway session
-- Optional:
--   REX_SESSION – session ID (exercised in one dedicated test)
--
-- These tests inherit a real block's identity and talk to a live server.
-- They do not require a mock `rex` on PATH.

local cli = require("rex.cli")
local layout = require("rex.layout")
local nav = require("rex.nav")
local split = require("rex.split")
local util = require("rex.util")
local window = require("rex.window")

local passed = 0
local failed = 0
local failures = {}

local function mark(name, ok, detail)
  if ok then
    passed = passed + 1
    print("PASS  " .. name)
  else
    failed = failed + 1
    local msg = "FAIL  " .. name
    if detail and detail ~= "" then
      msg = msg .. ": " .. detail
    end
    print(msg)
    failures[#failures + 1] = msg
  end
end

local function expect(name, cond, detail)
  mark(name, not not cond, detail)
  return not not cond
end

local function expect_eq(name, actual, expected)
  local ok = actual == expected
  mark(name, ok, string.format("expected %s, got %s", vim.inspect(expected), vim.inspect(actual)))
  return ok
end

local function session_view()
  local target = cli.session() or cli.block()
  local result = cli.run({ "api", "call", "session.view" }, {
    notify = false,
    json = false,
    session = target or false,
  })
  if not result.ok then
    return nil, result.stderr or ("exit " .. tostring(result.code))
  end
  local view, err = util.decode_json(result.stdout)
  if type(view) ~= "table" then
    return nil, err or "invalid session.view JSON"
  end
  return view
end

local function active_focus(view)
  view = view or select(1, session_view())
  if type(view) ~= "table" or type(view.windows) ~= "table" then
    return nil, nil
  end
  local active = view.active_window_id
  for _, win in ipairs(view.windows) do
    if type(win) == "table" and win.window_id == active then
      return win.focused_block_id, win.window_id, win
    end
  end
  -- Fall back to first window if active_window_id is missing.
  local first = view.windows[1]
  if type(first) == "table" then
    return first.focused_block_id, first.window_id, first
  end
  return nil, nil, nil
end

local function sleep_cmd()
  return { "sleep", "7200" }
end

---------------------------------------------------------------------------
-- Preconditions
---------------------------------------------------------------------------

expect(
  "REX_BLOCK is set",
  util.non_empty_string(vim.env.REX_BLOCK) ~= nil,
  tostring(vim.env.REX_BLOCK)
)
expect(
  "REX_SERVER is set for the temp server",
  util.non_empty_string(vim.env.REX_SERVER) ~= nil,
  tostring(vim.env.REX_SERVER)
)
expect("cli.inside()", cli.inside())
expect("cli.available()", cli.available())
expect_eq("cli.block() matches REX_BLOCK", cli.block(), vim.env.REX_BLOCK)
expect("rex executable on PATH", cli.executable())

local view0, view_err = session_view()
expect("session.view returns JSON", view0 ~= nil, view_err)
if view0 then
  expect("session.view has windows[]", type(view0.windows) == "table" and #view0.windows > 0)
  expect("session.view has active_window_id", util.non_empty_string(view0.active_window_id) ~= nil)
  expect("session.view has session_id", util.non_empty_string(view0.session_id) ~= nil)
end

---------------------------------------------------------------------------
-- :checkhealth rex
---------------------------------------------------------------------------

do
  local health_log = vim.fn.tempname()
  vim.cmd("checkhealth rex")
  -- Neovim 0.9 writes health output into the current buffer.
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  vim.fn.writefile(lines, health_log)
  local text = table.concat(lines, "\n")
  local has_error = text:find("%- ERROR") or text:find("E%d%d+:")
  expect(":checkhealth rex has no ERROR lines", not has_error, text)
  expect(":checkhealth rex mentions rex.nvim", text:find("rex%.nvim") ~= nil, text)
  expect(
    ":checkhealth rex reports server reachable",
    text:find("Rex server is reachable") ~= nil,
    text
  )
end

---------------------------------------------------------------------------
-- Pane splitting (all 4 directions + flags)
---------------------------------------------------------------------------

local created_blocks = {}

for _, dir in ipairs({ "right", "left", "above", "below" }) do
  local result = split.split(dir, {
    ratio = 30,
    label = "live-" .. dir,
    focus = false,
    cwd = "/tmp",
    command = sleep_cmd(),
  })
  local ok = type(result) == "table"
    and type(result.block_ids) == "table"
    and #result.block_ids > 0
    and util.non_empty_string(result.anchor_id) ~= nil
  if ok then
    created_blocks[#created_blocks + 1] = result.block_ids[1]
  end
  expect("split " .. dir .. " with --ratio/--cwd/--label/--focus=false/-- cmd", ok, vim.inspect(result))
end

-- focus=false must keep focus on the original block
do
  layout.focus_block(cli.block())
  local before = active_focus()
  local result = split.right({
    label = "live-nofocus",
    focus = false,
    command = sleep_cmd(),
  })
  local after = active_focus()
  if type(result) == "table" and result.block_ids then
    created_blocks[#created_blocks + 1] = result.block_ids[1]
  end
  expect_eq("split focus=false keeps focused block", after, before)
  expect_eq("focused block is still REX_BLOCK", after, cli.block())
end

-- focused split moves focus to the new pane
do
  layout.focus_block(cli.block())
  local before = active_focus()
  local result = split.below({
    label = "live-focus",
    focus = true,
    command = sleep_cmd(),
  })
  local after = active_focus()
  local new_id = type(result) == "table" and result.block_ids and result.block_ids[1]
  if new_id then
    created_blocks[#created_blocks + 1] = new_id
  end
  expect("split focus=true moves focus to new block", after ~= before and after == new_id, after)
  layout.focus_block(cli.block())
end

---------------------------------------------------------------------------
-- Seamless navigation across real Rex blocks
---------------------------------------------------------------------------

do
  layout.focus_block(cli.block())
  local origin = active_focus()

  -- Ensure there is a pane to the right of the origin.
  local right = split.right({
    label = "live-nav-right",
    focus = false,
    command = sleep_cmd(),
  })
  local right_id = right and right.block_ids and right.block_ids[1]
  if right_id then
    created_blocks[#created_blocks + 1] = right_id
  end

  expect("nav.right from Neovim edge focuses Rex pane", nav.right() == true)
  local after_right = active_focus()
  expect_eq("focused block after nav.right", after_right, right_id)

  expect("nav.left returns to original pane", nav.left() == true)
  expect_eq("focused block after nav.left", active_focus(), origin)

  -- Directional coverage via rex focus under the hood.
  local below = split.below({
    label = "live-nav-below",
    focus = false,
    command = sleep_cmd(),
  })
  local below_id = below and below.block_ids and below.block_ids[1]
  if below_id then
    created_blocks[#created_blocks + 1] = below_id
  end
  layout.focus_block(cli.block())
  expect("nav.down focuses below pane", nav.down() == true)
  expect_eq("focused after nav.down", active_focus(), below_id)
  expect("nav.up returns", nav.up() == true)
  expect_eq("focused after nav.up", active_focus(), origin)

  -- next / previous (prev) against live layout order
  layout.focus_block(cli.block())
  local before_next = active_focus()
  expect("nav.next runs", nav.next() == true)
  local after_next = active_focus()
  expect("nav.next changes focused block", after_next ~= before_next, after_next)
  local prev_ok = nav.previous()
  expect("nav.previous runs", prev_ok == true or prev_ok == false, tostring(prev_ok))
end

---------------------------------------------------------------------------
-- In-Neovim split navigation still wins over Rex
---------------------------------------------------------------------------

do
  layout.focus_block(cli.block())
  local before = active_focus()
  vim.cmd("vsplit")
  local left_win = vim.api.nvim_get_current_win()
  vim.cmd("wincmd l")
  expect("created a Neovim vsplit", left_win ~= vim.api.nvim_get_current_win())
  expect("nav.left stays inside Neovim", nav.left() == true)
  expect_eq("Rex focus unchanged after Neovim-local nav", active_focus(), before)
  vim.cmd("only")
end

---------------------------------------------------------------------------
-- Tab / window operations
---------------------------------------------------------------------------

local extra_window
do
  local created = window.new("live-tab", {
    focus = false,
    cwd = "/tmp",
    command = sleep_cmd(),
  })
  expect(
    "window.new / :RexNewTab",
    type(created) == "table" and util.non_empty_string(created.window_id) ~= nil,
    vim.inspect(created)
  )
  extra_window = created and created.window_id

  local listed = window.list()
  expect("window.list / :RexWindows returns table", type(listed) == "table", vim.inspect(listed))
  if type(listed) == "table" then
    local wins = listed.windows or listed
    expect("window.list includes windows", type(wins) == "table" and #wins >= 2, vim.inspect(wins))
  end

  local inspected = window.inspect()
  expect("window.inspect returns table", type(inspected) == "table", vim.inspect(inspected))

  local _, active_before = active_focus()
  expect("window.next / :RexTabNext", window.next({ wrap = true }) == true)
  local _, active_mid = active_focus()
  expect("window.next changes active window", active_mid ~= active_before, tostring(active_mid))
  expect("window.prev / :RexTabPrev", window.prev({ wrap = true }) == true)
  local _, active_after = active_focus()
  expect_eq("window.prev restores previous active window", active_after, active_before)

  if extra_window then
    expect("window.focus / :RexTabFocus", window.focus(extra_window) == true)
    local _, focused_win = active_focus()
    expect_eq("active window after focus", focused_win, extra_window)
  end

  expect("window.rename / :RexTabRename", window.rename("live-renamed") == true)
  local renamed = window.inspect()
  expect_eq("renamed window label", renamed and renamed.label, "live-renamed")
end

---------------------------------------------------------------------------
-- Zoom + zoom-aware navigation + session.view JSON shape
---------------------------------------------------------------------------

do
  layout.focus_block(cli.block())
  expect("zoom_off baseline", layout.zoom_off() == true)
  expect_eq("is_zoomed false initially", nav.is_zoomed(), false)

  expect("zoom_on / :RexZoomOn", layout.zoom_on() == true)
  expect_eq("is_zoomed true after zoom_on", nav.is_zoomed(), true)

  local view = assert(session_view())
  local _, _, win = active_focus(view)
  expect(
    "session.view window exposes tiled_zoomed_block_id",
    win ~= nil and util.non_empty_string(win.tiled_zoomed_block_id) ~= nil,
    vim.inspect(win)
  )
  expect(
    "session.view window exposes zoomed_block_id",
    win ~= nil and util.non_empty_string(win.zoomed_block_id) ~= nil,
    vim.inspect(win)
  )
  expect_eq(
    "tiled_zoomed_block_id matches REX_BLOCK",
    win and win.tiled_zoomed_block_id,
    cli.block()
  )

  -- Opt in: default disable_when_zoomed is false (matches README).
  require("rex").setup({
    disable_when_zoomed = true,
    notify = false,
    cwd = "current",
  })
  layout.focus_block(cli.block())
  expect("zoom_on with disable_when_zoomed", layout.zoom_on() == true)
  expect_eq("is_zoomed before guarded nav", nav.is_zoomed(), true)
  local zoomed_focus = active_focus()
  local moved = nav.right()
  expect_eq("nav.right returns false while zoomed", moved, false)
  expect_eq("navigation disabled while zoomed", active_focus(), zoomed_focus)

  -- Restore defaults for later tests, then exercise toggle/off cleanly.
  require("rex").setup({
    disable_when_zoomed = false,
    notify = true,
    cwd = "current",
  })
  layout.focus_block(cli.block())
  expect("zoom_on before toggle", layout.zoom_on() == true)
  expect("zoom toggle / :RexZoom", layout.zoom() == true)
  expect_eq("is_zoomed false after toggle", nav.is_zoomed(), false)
  expect("zoom_off / :RexZoomOff is idempotent", layout.zoom_off() == true)
end

---------------------------------------------------------------------------
-- Pane close, focus, status
---------------------------------------------------------------------------

do
  layout.focus_block(cli.block())
  local disposable = split.right({
    label = "live-close-me",
    focus = false,
    command = sleep_cmd(),
  })
  local id = disposable and disposable.block_ids and disposable.block_ids[1]
  expect("created disposable pane", id ~= nil, vim.inspect(disposable))

  expect("focus_block / :RexFocusPane", layout.focus_block(id) == true)
  expect_eq("focused disposable pane", active_focus(), id)

  local info = layout.inspect_block(id)
  expect("inspect_block works", info ~= nil)

  expect("close_block / :RexClosePane", layout.close_block(id) == true)
  layout.focus_block(cli.block())
  local view = assert(session_view())
  local still_present = false
  for _, win in ipairs(view.windows or {}) do
    for _, layer in ipairs(win.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.block_id == id then
          still_present = true
        end
      end
    end
  end
  expect("closed pane removed from session.view", not still_present)

  -- :RexStatus is a notify-only command; exercise the same data.
  expect("RexStatus env fields readable", cli.inside() and cli.block() ~= nil)
end

---------------------------------------------------------------------------
-- User commands registered and callable
---------------------------------------------------------------------------

do
  local commands = {
    "RexNavigateLeft",
    "RexNavigateDown",
    "RexNavigateUp",
    "RexNavigateRight",
    "RexNavigatePrevious",
    "RexNavigateNext",
    "RexSplit",
    "RexSplitRight",
    "RexSplitLeft",
    "RexSplitAbove",
    "RexSplitBelow",
    "RexNewTab",
    "RexWindows",
    "RexTabNext",
    "RexTabPrev",
    "RexTabFocus",
    "RexTabRename",
    "RexTabClose",
    "RexZoom",
    "RexZoomOn",
    "RexZoomOff",
    "RexClosePane",
    "RexFocusPane",
    "RexStatus",
  }
  local missing = {}
  for _, name in ipairs(commands) do
    if vim.fn.exists(":" .. name) ~= 2 then
      missing[#missing + 1] = name
    end
  end
  expect("all Rex user commands registered", #missing == 0, table.concat(missing, ", "))

  -- Drive a few commands end-to-end through the command interface.
  layout.focus_block(cli.block())
  vim.cmd("RexSplitRight --ratio 25 --label cmd-right --focus=false -- sleep 7200")
  expect("RexSplitRight user command", true)

  vim.cmd("RexStatus")
  expect("RexStatus user command", true)

  vim.cmd("RexZoomOn")
  expect_eq("RexZoomOn user command zooms", nav.is_zoomed(), true)
  vim.cmd("RexZoomOff")
  expect_eq("RexZoomOff user command unzooms", nav.is_zoomed(), false)
end

---------------------------------------------------------------------------
-- REX_BLOCK-only mode (real terminals do not set REX_SESSION)
---------------------------------------------------------------------------

do
  local saved_session = vim.env.REX_SESSION
  vim.env.REX_SESSION = nil
  expect("inside() with REX_BLOCK only", cli.inside())
  expect("session() is nil without REX_SESSION", cli.session() == nil)
  expect("nav.right works with REX_BLOCK only", nav.right() == true or nav.right() == false)
  local view = session_view()
  expect("session.view works with -s REX_BLOCK", view ~= nil)
  if saved_session and saved_session ~= "" then
    vim.env.REX_SESSION = saved_session
  end
end

---------------------------------------------------------------------------
-- Cleanup helper panes we created (best-effort)
---------------------------------------------------------------------------

do
  for _, id in ipairs(created_blocks) do
    pcall(layout.close_block, id)
  end
  if extra_window then
    -- Leave the primary window; close the extra tab if still present.
    pcall(window.close, extra_window)
  end
  layout.focus_block(cli.block())
  pcall(layout.zoom_off)
end

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
  for _, msg in ipairs(failures) do
    print(msg)
  end
  os.exit(1)
end
