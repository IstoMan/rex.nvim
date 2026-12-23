-- Headless test suite for rex.nvim. Run with:
--   nvim --headless -u tests/minimal_init.lua -i NONE -l tests/run.lua

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local mock_dir = root .. "/tests/mock"
local log_path = vim.fn.tempname() .. "-rex-mock.log"

local passed, failed = 0, 0
local failures = {}

local function fail(msg)
  error(msg, 2)
end

local function assert_true(cond, msg)
  if not cond then
    fail(msg or "expected true")
  end
end

local function assert_eq(actual, expected, msg)
  if actual ~= expected then
    fail(
      (msg or "assertion failed")
        .. string.format(" (expected %s, got %s)", vim.inspect(expected), vim.inspect(actual))
    )
  end
end

local function assert_contains(haystack, needle, msg)
  haystack = haystack or {}
  for _, item in ipairs(haystack) do
    if item == needle then
      return
    end
  end
  fail((msg or "missing value") .. ": " .. tostring(needle) .. " in " .. vim.inspect(haystack))
end

local function assert_not_contains(haystack, needle, msg)
  haystack = haystack or {}
  for _, item in ipairs(haystack) do
    if item == needle then
      fail((msg or "unexpected value") .. ": " .. tostring(needle) .. " in " .. vim.inspect(haystack))
    end
  end
end

local function test(name, fn)
  local ok, err = xpcall(fn, debug.traceback)
  if ok then
    passed = passed + 1
    io.stdout:write("PASS  " .. name .. "\n")
  else
    failed = failed + 1
    failures[#failures + 1] = name .. "\n" .. tostring(err)
    io.stdout:write("FAIL  " .. name .. "\n")
    io.stdout:write(tostring(err) .. "\n")
  end
end

local notes = {}
local original_notify = vim.notify
vim.notify = function(msg, level, opts)
  notes[#notes + 1] = { msg = tostring(msg), level = level, opts = opts }
end

local function clear_notes()
  notes = {}
end

local function last_note()
  return notes[#notes]
end

local saved_path = vim.env.PATH
local saved_env = {
  REX_SESSION = vim.env.REX_SESSION,
  REX_BLOCK = vim.env.REX_BLOCK,
  REX_SERVER = vim.env.REX_SERVER,
  REX_CLIENT = vim.env.REX_CLIENT,
}

local function set_env(name, value)
  vim.env[name] = value
  if value == nil then
    vim.fn.setenv(name, vim.NIL)
  else
    vim.fn.setenv(name, value)
  end
end

local function reset_windows()
  vim.cmd("silent! tabonly")
  vim.cmd("silent! only")
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_is_valid(win) then
      local cfg = vim.api.nvim_win_get_config(win)
      if cfg.relative and cfg.relative ~= "" then
        pcall(vim.api.nvim_win_close, win, true)
      end
    end
  end
  vim.cmd("silent! only")
  vim.cmd("enew!")
end

local function clear_log()
  vim.fn.writefile({}, log_path)
end

local function read_log()
  if vim.fn.filereadable(log_path) ~= 1 then
    return {}
  end
  local records = {}
  for _, line in ipairs(vim.fn.readfile(log_path)) do
    if line ~= "" then
      records[#records + 1] = vim.fn.json_decode(line)
    end
  end
  return records
end

local function last_call()
  local records = read_log()
  return records[#records]
end

local function argv_contains_in_order(argv, expected)
  local i = 1
  for _, arg in ipairs(argv) do
    if arg == expected[i] then
      i = i + 1
      if i > #expected then
        return true
      end
    end
  end
  return i > #expected
end

local function enable_rex()
  set_env("PATH", mock_dir .. ":" .. saved_path)
  set_env("REX_SESSION", "session:test")
  set_env("REX_BLOCK", "block:test")
  set_env("REX_SERVER", "unix:///tmp/rex-test.sock")
  set_env("REX_CLIENT", "client:test")
  set_env("REX_MOCK_LOG", log_path)
  set_env("REX_MOCK_EXIT", nil)
  set_env("REX_MOCK_ZOOMED", nil)
  set_env("REX_MOCK_BAD_JSON", nil)
  vim.env.PATH = mock_dir .. ":" .. saved_path
end

local function disable_rex_env()
  set_env("REX_SESSION", nil)
  set_env("REX_BLOCK", nil)
  set_env("REX_SERVER", nil)
  set_env("REX_CLIENT", nil)
end

local function hide_rex_binary()
  -- Keep a PATH that cannot find `rex`.
  set_env("PATH", "/usr/bin:/bin")
  vim.env.PATH = "/usr/bin:/bin"
end

local rex = require("rex")
local nav = require("rex.nav")

local function setup(opts)
  opts = opts or {}
  if opts.notify == nil then
    opts.notify = true
  end
  rex.setup(opts)
  nav.reset_state()
end

-- ---------------------------------------------------------------------------
-- Tests
-- ---------------------------------------------------------------------------

test("plugin modules load", function()
  for _, name in ipairs({
    "rex",
    "rex.cli",
    "rex.config",
    "rex.nav",
    "rex.split",
    "rex.window",
    "rex.layout",
    "rex.commands",
    "rex.keymaps",
    "rex.health",
    "rex.util",
  }) do
    assert_true(require(name) ~= nil, name)
  end
end)

test("user commands are registered", function()
  local commands = vim.api.nvim_get_commands({})
  for _, name in ipairs({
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
    "RexSplitUp",
    "RexSplitBelow",
    "RexSplitDown",
    "RexNewTab",
    "RexTabNext",
    "RexTabPrev",
    "RexTabPrevious",
    "RexTabFocus",
    "RexTabClose",
    "RexTabRename",
    "RexWindows",
    "RexZoom",
    "RexZoomOn",
    "RexZoomOff",
    "RexClosePane",
    "RexFocusPane",
    "RexStatus",
  }) do
    assert_true(commands[name] ~= nil, "missing command " .. name)
  end
end)

test("default keybindings are installed and preserve <C-\\> in terminal mode", function()
  setup()
  assert_eq(vim.fn.maparg("<C-h>", "n"), "<Cmd>RexNavigateLeft<CR>")
  assert_eq(vim.fn.maparg("<C-j>", "n"), "<Cmd>RexNavigateDown<CR>")
  assert_eq(vim.fn.maparg("<C-k>", "n"), "<Cmd>RexNavigateUp<CR>")
  assert_eq(vim.fn.maparg("<C-l>", "n"), "<Cmd>RexNavigateRight<CR>")
  assert_eq(vim.fn.maparg("<C-\\>", "n"), "<Cmd>RexNavigatePrevious<CR>")
  assert_true(vim.fn.maparg("<C-h>", "t") ~= "", "terminal map missing for <C-h>")
  assert_true(vim.fn.maparg("<C-j>", "t") ~= "", "terminal map missing for <C-j>")
  assert_true(vim.fn.maparg("<C-k>", "t") ~= "", "terminal map missing for <C-k>")
  assert_true(vim.fn.maparg("<C-l>", "t") ~= "", "terminal map missing for <C-l>")
  -- `<C-\>` must not be mapped in terminal mode so `<C-\><C-n>` still works.
  assert_eq(vim.fn.maparg("<C-\\>", "t"), "")
end)

test("custom keybindings replace defaults and map non-<C-\\> previous in terminal mode", function()
  setup({
    keybindings = {
      left = "<A-h>",
      down = "<A-j>",
      up = "<A-k>",
      right = "<A-l>",
      previous = "<A-\\>",
      next = "<A-n>",
    },
  })
  assert_eq(vim.fn.maparg("<A-h>", "n"), "<Cmd>RexNavigateLeft<CR>")
  assert_eq(vim.fn.maparg("<A-n>", "n"), "<Cmd>RexNavigateNext<CR>")
  assert_true(vim.fn.maparg("<A-\\>", "t") ~= "", "custom previous should map in terminal mode")
  assert_eq(vim.fn.maparg("<C-h>", "n"), "")
end)

test("disable_default_keybindings removes maps", function()
  setup({ disable_default_keybindings = true })
  assert_eq(vim.fn.maparg("<C-h>", "n"), "")
  assert_eq(vim.fn.maparg("<C-l>", "n"), "")
end)

test("keybindings = false disables maps", function()
  setup({ keybindings = false })
  assert_eq(vim.fn.maparg("<C-h>", "n"), "")
end)

test("terminal_mode = false skips terminal maps", function()
  setup({ terminal_mode = false })
  assert_eq(vim.fn.maparg("<C-h>", "n"), "<Cmd>RexNavigateLeft<CR>")
  assert_eq(vim.fn.maparg("<C-h>", "t"), "")
end)

test("vsplit navigation stays inside Neovim", function()
  reset_windows()
  enable_rex()
  clear_log()
  setup()
  vim.cmd("vsplit")
  vim.cmd("wincmd l")
  local right = vim.api.nvim_get_current_win()
  rex.navigate("left")
  assert_true(vim.api.nvim_get_current_win() ~= right, "should move to left split")
  assert_eq(#read_log(), 0, "rex should not be invoked while a Neovim split exists")
  rex.navigate("right")
  assert_eq(vim.api.nvim_get_current_win(), right)
  assert_eq(#read_log(), 0)
end)

test("split navigation stays inside Neovim", function()
  reset_windows()
  enable_rex()
  clear_log()
  setup()
  vim.cmd("split")
  vim.cmd("wincmd j")
  local lower = vim.api.nvim_get_current_win()
  rex.navigate("up")
  assert_true(vim.api.nvim_get_current_win() ~= lower)
  assert_eq(#read_log(), 0)
  rex.navigate("down")
  assert_eq(vim.api.nvim_get_current_win(), lower)
  assert_eq(#read_log(), 0)
end)

test("nested splits stay inside Neovim until the edge", function()
  reset_windows()
  enable_rex()
  clear_log()
  setup()
  vim.cmd("vsplit")
  vim.cmd("wincmd l")
  vim.cmd("split")
  vim.cmd("wincmd j")
  -- Layout: left | right-top
  --         left | right-bottom (current)
  rex.navigate("up")
  assert_eq(#read_log(), 0)
  rex.navigate("left")
  assert_eq(#read_log(), 0)
  -- Now on the left edge.
  clear_log()
  rex.navigate("left")
  local call = last_call()
  assert_true(call ~= nil, "expected rex focus at Neovim edge")
  assert_eq(call.argv[1], "focus")
  assert_contains(call.argv, "left")
  assert_eq(call.env.REX_BLOCK, "block:test")
  assert_eq(call.env.REX_SESSION, "session:test")
  assert_eq(call.env.REX_SERVER, "unix:///tmp/rex-test.sock")
end)

test("edge navigation invokes rex focus in every direction", function()
  reset_windows()
  enable_rex()
  setup()
  for _, dir in ipairs({ "left", "down", "up", "right" }) do
    clear_log()
    rex.navigate(dir)
    local call = last_call()
    assert_true(call ~= nil, dir)
    assert_true(argv_contains_in_order(call.argv, { "focus", "-s", "session:test", dir }), vim.inspect(call.argv))
  end
end)

test("previous stays inside Neovim when another split exists", function()
  reset_windows()
  enable_rex()
  setup()
  vim.cmd("vsplit")
  vim.cmd("wincmd l")
  local right = vim.api.nvim_get_current_win()
  vim.cmd("wincmd h")
  clear_log()
  rex.previous()
  assert_eq(vim.api.nvim_get_current_win(), right)
  assert_eq(#read_log(), 0)
end)

test("WinEnter resets last_left_nvim after manual wincmd", function()
  reset_windows()
  enable_rex()
  setup()
  vim.cmd("vsplit")
  vim.cmd("wincmd h")
  local left_win = vim.api.nvim_get_current_win()
  -- Leave Neovim at left edge, setting last_left_nvim = true.
  clear_log()
  rex.navigate("left")
  assert_eq(#read_log(), 1)
  -- Move manually inside Neovim via wincmd l; WinEnter should clear last_left_nvim.
  vim.cmd("wincmd l")
  clear_log()
  rex.previous()
  assert_eq(vim.api.nvim_get_current_win(), left_win, "should return to left split inside Neovim")
  assert_eq(#read_log(), 0, "should not call rex focus prev after WinEnter")
end)

test("user navigation commands work at the Neovim edge", function()
  reset_windows()
  enable_rex()
  setup()
  clear_log()
  vim.cmd("RexNavigateLeft")
  assert_eq(last_call().argv[1], "focus")
  assert_contains(last_call().argv, "left")
  clear_log()
  vim.cmd("RexNavigateDown")
  assert_contains(last_call().argv, "down")
end)

test("previous and next delegate to rex focus prev/next at the edge", function()
  reset_windows()
  enable_rex()
  setup()
  clear_log()
  rex.previous()
  local prev = last_call()
  assert_eq(prev.argv[1], "focus")
  assert_contains(prev.argv, "prev")
  clear_log()
  rex.next()
  local nxt = last_call()
  assert_eq(nxt.argv[1], "focus")
  assert_contains(nxt.argv, "next")
end)

test("next stays inside Neovim when another split exists", function()
  reset_windows()
  enable_rex()
  setup()
  vim.cmd("vsplit")
  vim.cmd("wincmd h")
  local first = vim.api.nvim_get_current_win()
  clear_log()
  rex.next()
  assert_true(vim.api.nvim_get_current_win() ~= first)
  assert_eq(#read_log(), 0)
end)

test("tabpage navigation stays scoped to the current tabpage", function()
  reset_windows()
  enable_rex()
  setup()
  vim.cmd("vsplit")
  vim.cmd("tabnew")
  -- Current tabpage has only 1 window even though tabpage 1 has 2.
  clear_log()
  rex.navigate("left")
  assert_eq(#read_log(), 1)
  assert_contains(last_call().argv, "left")
  clear_log()
  rex.next()
  assert_eq(#read_log(), 1)
  assert_contains(last_call().argv, "next")
  vim.cmd("tabclose")
end)

test("terminal buffer navigation moves to adjacent Neovim split and to Rex at edge", function()
  reset_windows()
  enable_rex()
  setup()
  local editor_win = vim.api.nvim_get_current_win()
  vim.cmd("rightbelow vsplit")
  local term_win = vim.api.nvim_get_current_win()
  local term_buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_win_set_buf(term_win, term_buf)
  local job = vim.fn.termopen({ "sh", "-c", "sleep 5" })
  assert_true(job > 0, "termopen failed")
  -- Move from terminal split left into editor split via terminal-mode mapping rhs.
  clear_log()
  vim.cmd("startinsert")
  local keys = vim.api.nvim_replace_termcodes("<C-h>", true, false, true)
  vim.api.nvim_feedkeys(keys, "mx", false)
  assert_eq(vim.api.nvim_get_current_win(), editor_win)
  assert_eq(#read_log(), 0)
  -- Move back to terminal split, then right at the edge -> rex focus right.
  vim.api.nvim_set_current_win(term_win)
  clear_log()
  vim.cmd("startinsert")
  local right_keys = vim.api.nvim_replace_termcodes("<C-l>", true, false, true)
  vim.api.nvim_feedkeys(right_keys, "mx", false)
  assert_eq(#read_log(), 1)
  assert_contains(last_call().argv, "right")
  pcall(vim.fn.jobstop, job)
  reset_windows()
end)

test("wrap option adds --wrap to rex focus", function()
  reset_windows()
  enable_rex()
  setup({ wrap = true })
  clear_log()
  rex.navigate("left")
  local call = last_call()
  assert_contains(call.argv, "--wrap")
end)

test("floating windows do not navigate or call rex", function()
  reset_windows()
  enable_rex()
  setup()
  local buf = vim.api.nvim_create_buf(false, true)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = 20,
    height = 5,
    row = 1,
    col = 1,
    style = "minimal",
  })
  clear_log()
  local moved = rex.navigate("left")
  assert_eq(moved, false)
  assert_eq(vim.api.nvim_get_current_win(), win)
  assert_eq(#read_log(), 0)
  vim.api.nvim_win_close(win, true)
end)

test("REX_BLOCK-only environment (no REX_SESSION) works end to end", function()
  reset_windows()
  enable_rex()
  set_env("REX_SESSION", nil)
  setup({ cwd = false })

  clear_log()
  rex.navigate("right")
  local nav_call = last_call()
  assert_eq(nav_call.argv[1], "focus")
  assert_not_contains(nav_call.argv, "-s")
  assert_contains(nav_call.argv, "right")

  clear_log()
  assert_true(rex.split_right() ~= nil)
  assert_not_contains(last_call().argv, "-s")

  clear_log()
  assert_true(rex.new_tab("work") ~= nil)
  assert_not_contains(last_call().argv, "-s")

  -- Zoom check uses `rex api call -s <REX_BLOCK> session.view` when REX_SESSION is unset.
  set_env("REX_MOCK_ZOOMED", "1")
  clear_log()
  assert_eq(rex.is_zoomed(), true)
  local view_call = last_call()
  assert_true(
    argv_contains_in_order(view_call.argv, { "api", "call", "-s", "block:test", "session.view" }),
    vim.inspect(view_call.argv)
  )
end)

test("outside Rex, edge navigation does not crash or call rex", function()
  reset_windows()
  disable_rex_env()
  set_env("PATH", mock_dir .. ":" .. saved_path)
  vim.env.PATH = mock_dir .. ":" .. saved_path
  setup()
  clear_log()
  clear_notes()
  local moved = rex.navigate("left")
  assert_eq(moved, false)
  assert_eq(#read_log(), 0)
end)

test("missing rex binary still navigates Neovim splits", function()
  reset_windows()
  enable_rex()
  hide_rex_binary()
  setup()
  vim.cmd("vsplit")
  vim.cmd("wincmd l")
  local current = vim.api.nvim_get_current_win()
  rex.navigate("left")
  assert_true(vim.api.nvim_get_current_win() ~= current)
  clear_notes()
  rex.split_right()
  local note = last_note()
  assert_true(note ~= nil, "expected a friendly notification")
  assert_true(note.msg:find("PATH", 1, true) ~= nil, note.msg)
end)

test("Rex-only commands notify outside Rex", function()
  disable_rex_env()
  setup()
  clear_notes()
  local result = rex.split_right()
  assert_eq(result, nil)
  local note = last_note()
  assert_true(note ~= nil)
  assert_true(note.msg:find("not running inside Rex", 1, true) ~= nil, note.msg)
end)

test("split directions, ratio, cwd, label, focus, and command", function()
  reset_windows()
  enable_rex()
  setup({ cwd = false })
  local cwd = vim.fn.getcwd()

  local cases = {
    { fn = rex.split_right, dir = "right" },
    { fn = rex.split_left, dir = "left" },
    { fn = rex.split_above, dir = "above" },
    { fn = rex.split_up, dir = "above" },
    { fn = rex.split_below, dir = "below" },
    { fn = rex.split_down, dir = "below" },
  }
  for _, case in ipairs(cases) do
    clear_log()
    local created = case.fn({ cwd = cwd })
    assert_true(created ~= nil, case.dir)
    local call = last_call()
    assert_eq(call.argv[1], "split")
    assert_contains(call.argv, "--split=" .. case.dir)
    assert_contains(call.argv, "--cwd")
    assert_contains(call.argv, cwd)
    assert_contains(call.argv, "--json")
    assert_contains(call.argv, "--block")
    assert_contains(call.argv, "block:test")
  end

  clear_log()
  rex.split("below", {
    ratio = 30,
    cwd = "/tmp",
    focus = false,
    label = "logs",
    command = { "tail", "-f", "app.log" },
  })
  local call = last_call()
  assert_true(argv_contains_in_order(call.argv, {
    "split",
    "-s",
    "session:test",
    "--split=below",
    "--ratio",
    "30",
    "--cwd",
    "/tmp",
    "--focus=false",
    "--label",
    "logs",
  }))
  assert_contains(call.argv, "--")
  assert_contains(call.argv, "tail")
  assert_contains(call.argv, "-f")
  assert_contains(call.argv, "app.log")
  -- `--json` must appear before `--`.
  local json_at, dash_at
  for i, arg in ipairs(call.argv) do
    if arg == "--json" then
      json_at = i
    elseif arg == "--" then
      dash_at = i
    end
  end
  assert_true(json_at ~= nil and dash_at ~= nil and json_at < dash_at, "json flag after --")
end)

test("split with explicit window does not inject REX_BLOCK", function()
  enable_rex()
  setup({ cwd = false })
  clear_log()
  assert_true(rex.split_right({ window = "2" }) ~= nil)
  local call = last_call()
  assert_contains(call.argv, "--window")
  assert_contains(call.argv, "2")
  assert_not_contains(call.argv, "--block")
end)

test("split inherits Neovim cwd by default", function()
  enable_rex()
  setup({ cwd = "current" })
  clear_log()
  rex.split_right()
  local call = last_call()
  assert_contains(call.argv, "--cwd")
  assert_contains(call.argv, vim.fn.getcwd())
end)

test("split can inherit the current buffer directory", function()
  enable_rex()
  setup({ cwd = "buffer" })
  local tmp = vim.fn.tempname() .. "-rex-buf"
  vim.fn.mkdir(tmp, "p")
  vim.cmd("edit " .. vim.fn.fnameescape(tmp .. "/file.txt"))
  clear_log()
  rex.split_right()
  local call = last_call()
  assert_contains(call.argv, "--cwd")
  assert_contains(call.argv, tmp)
end)

test("invalid split ratio is rejected without calling rex", function()
  enable_rex()
  setup()
  clear_log()
  clear_notes()
  local created = rex.split_right({ ratio = 0, cwd = false })
  assert_eq(created, nil)
  assert_eq(#read_log(), 0)
  assert_true(last_note() ~= nil)

  clear_log()
  clear_notes()
  vim.cmd("RexSplitRight --ratio abc")
  assert_eq(#read_log(), 0)
  assert_true(last_note() ~= nil)
end)

test("user commands create splits including quoted args and special chars", function()
  enable_rex()
  setup({ cwd = false })
  clear_log()
  vim.cmd("RexSplitRight")
  assert_contains(last_call().argv, "--split=right")

  clear_log()
  vim.cmd("RexSplitLeft --ratio 25 --cwd /tmp --focus=false --label side -- htop")
  local call = last_call()
  assert_contains(call.argv, "--split=left")
  assert_contains(call.argv, "25")
  assert_contains(call.argv, "/tmp")
  assert_contains(call.argv, "--focus=false")
  assert_contains(call.argv, "side")
  assert_contains(call.argv, "htop")

  -- Quoted label, cwd with spaces, and command containing spaces/special chars.
  clear_log()
  vim.cmd([[RexSplitRight --label "dev server" --cwd "/tmp/my dir" -- sh -c "echo 'a & b' && echo $HOME"]])
  local quoted = last_call()
  assert_contains(quoted.argv, "dev server")
  assert_contains(quoted.argv, "/tmp/my dir")
  assert_true(
    argv_contains_in_order(quoted.argv, { "--", "sh", "-c", "echo 'a & b' && echo $HOME" }),
    vim.inspect(quoted.argv)
  )

  -- Directional command must not swallow command words that match directions.
  clear_log()
  vim.cmd("RexSplitRight up")
  local dir_cmd = last_call()
  assert_contains(dir_cmd.argv, "--split=right")
  assert_true(argv_contains_in_order(dir_cmd.argv, { "--", "up" }), vim.inspect(dir_cmd.argv))

  clear_log()
  vim.cmd("RexSplit down")
  assert_contains(last_call().argv, "--split=below")
  clear_log()
  vim.cmd("RexSplitUp")
  assert_contains(last_call().argv, "--split=above")
end)

test("new tab uses rex window new and preserves quoted args", function()
  enable_rex()
  setup({ cwd = false })
  clear_log()
  local created = rex.new_tab("logs", {
    cwd = "/tmp/my dir",
    focus = false,
    command = { "sh", "-c", "echo 'hello world'" },
  })
  assert_true(created ~= nil)
  local call = last_call()
  assert_eq(call.argv[1], "window")
  assert_eq(call.argv[2], "new")
  assert_contains(call.argv, "logs")
  assert_contains(call.argv, "--cwd")
  assert_contains(call.argv, "/tmp/my dir")
  assert_contains(call.argv, "--focus=false")
  assert_contains(call.argv, "--json")
  assert_true(
    argv_contains_in_order(call.argv, { "--", "sh", "-c", "echo 'hello world'" }),
    vim.inspect(call.argv)
  )
end)

test("RexNewTab user command handles quoted labels and commands", function()
  enable_rex()
  setup({ cwd = false })
  clear_log()
  vim.cmd([[RexNewTab "my tests" --cwd "/tmp/app dir" -- sh -c "make test && echo done"]])
  local call = last_call()
  assert_eq(call.argv[1], "window")
  assert_eq(call.argv[2], "new")
  assert_contains(call.argv, "my tests")
  assert_contains(call.argv, "/tmp/app dir")
  assert_true(
    argv_contains_in_order(call.argv, { "--", "sh", "-c", "make test && echo done" }),
    vim.inspect(call.argv)
  )
end)

test("tab focus, list, close, rename, zoom, and pane close", function()
  enable_rex()
  setup()
  clear_log()
  assert_true(rex.next_tab({ wrap = true }))
  local call = last_call()
  assert_eq(call.argv[1], "window")
  assert_eq(call.argv[2], "focus")
  assert_contains(call.argv, "next")
  assert_contains(call.argv, "--wrap")

  clear_log()
  assert_true(rex.prev_tab({ wrap = true }))
  assert_contains(last_call().argv, "prev")

  clear_log()
  local listed = rex.list_windows()
  assert_true(type(listed) == "table")
  assert_eq(last_call().argv[2], "ls")

  clear_log()
  assert_true(rex.rename_tab("editor-main"))
  assert_true(argv_contains_in_order(last_call().argv, { "window", "rename", "-s", "session:test", "editor-main" }))

  clear_log()
  assert_true(rex.close_tab())
  local close = last_call()
  assert_eq(close.argv[1], "window")
  assert_eq(close.argv[2], "close")
  assert_contains(close.argv, "window:current")

  local caller_opts = { block = "block:other" }
  clear_log()
  assert_true(rex.zoom())
  assert_eq(last_call().argv[1], "zoom")
  clear_log()
  assert_true(rex.zoom_on(caller_opts))
  assert_contains(last_call().argv, "--on")
  assert_eq(caller_opts.on, nil, "zoom_on must not mutate caller opts")
  clear_log()
  assert_true(rex.zoom_off(caller_opts))
  assert_contains(last_call().argv, "--off")
  assert_eq(caller_opts.off, nil, "zoom_off must not mutate caller opts")

  clear_log()
  assert_true(rex.close_pane())
  local pane = last_call()
  assert_eq(pane.argv[1], "block")
  assert_eq(pane.argv[2], "close")
  assert_contains(pane.argv, "block:test")

  clear_log()
  vim.cmd("RexClosePane logs")
  local pane_arg = last_call()
  assert_eq(pane_arg.argv[1], "block")
  assert_eq(pane_arg.argv[2], "close")
  assert_contains(pane_arg.argv, "logs")
end)

test("zoom state disables edge navigation for tiled, floating, and active_window_id", function()
  reset_windows()
  enable_rex()
  setup({ disable_when_zoomed = true })

  for _, mode in ipairs({ "tiled", "floating", "active_window_id" }) do
    set_env("REX_MOCK_ZOOMED", mode)
    clear_log()
    assert_eq(rex.is_zoomed(), true, "expected zoomed for mode=" .. mode)
    clear_log()
    local moved = rex.navigate("left")
    assert_eq(moved, false, "should stay in Neovim when zoomed (" .. mode .. ")")
    for _, record in ipairs(read_log()) do
      assert_true(record.argv[1] ~= "focus", "focus should not run while zoomed (" .. mode .. ")")
    end
  end

  -- Malformed JSON or server error during zoom check fails gracefully without crash.
  set_env("REX_MOCK_ZOOMED", nil)
  set_env("REX_MOCK_BAD_JSON", "1")
  clear_notes()
  assert_eq(rex.is_zoomed(), false)
  assert_eq(#notes, 0, "zoom probe should not spam notifications on bad JSON")
  set_env("REX_MOCK_BAD_JSON", nil)

  set_env("REX_MOCK_EXIT", "4")
  clear_notes()
  assert_eq(rex.is_zoomed(), false)
  assert_eq(#notes, 0, "zoom probe should not spam notifications on unreachable server")
  set_env("REX_MOCK_EXIT", nil)
end)

test("vim.system path (Neovim 0.10+) works cleanly", function()
  enable_rex()
  setup({ cwd = false })
  local saved_vim_system = vim.system
  local called_argv = nil
  vim.system = function(argv, _)
    called_argv = argv
    return {
      wait = function()
        return {
          code = 0,
          stdout = '{"block_ids":["block:from-vim-system"]}\n',
          stderr = "warning on stderr ignored by json parser\n",
        }
      end,
    }
  end
  local ok, err = pcall(function()
    local created = rex.split_right()
    assert_true(type(created) == "table", "expected decoded JSON table")
    assert_eq(created.block_ids[1], "block:from-vim-system")
    assert_true(called_argv ~= nil and called_argv[1] == "rex")
  end)
  vim.system = saved_vim_system
  if not ok then
    fail(err)
  end
end)

test("exit code 3 is reported as a missing target", function()
  enable_rex()
  setup()
  set_env("REX_MOCK_EXIT", "3")
  clear_notes()
  local created = rex.split_right({ cwd = false })
  assert_eq(created, nil)
  local note = last_note()
  assert_true(note ~= nil)
  assert_true(note.msg:find("not found", 1, true) ~= nil, note.msg)
  set_env("REX_MOCK_EXIT", nil)
end)

test("exit code 4 is reported as an unreachable server", function()
  enable_rex()
  setup()
  set_env("REX_MOCK_EXIT", "4")
  clear_notes()
  local created = rex.new_tab()
  assert_eq(created, nil)
  local note = last_note()
  assert_true(note ~= nil)
  assert_true(note.msg:find("could not be reached", 1, true) ~= nil, note.msg)
  set_env("REX_MOCK_EXIT", nil)
end)

test("checkhealth rex calls rex session inspect without -s", function()
  enable_rex()
  setup()
  clear_log()
  vim.cmd("silent checkhealth rex")
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local body = table.concat(lines, "\n")
  assert_true(body:find("OK Rex server is reachable", 1, true) ~= nil, body)
  local call = last_call()
  assert_true(call ~= nil, "expected rex session inspect call")
  assert_eq(call.argv[1], "session")
  assert_eq(call.argv[2], "inspect")
  assert_not_contains(call.argv, "-s")
  assert_not_contains(call.argv, "--session")
  assert_contains(call.argv, "--json")
  reset_windows()
end)

test("checkhealth works outside Rex", function()
  disable_rex_env()
  hide_rex_binary()
  vim.cmd("silent checkhealth rex")
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local body = table.concat(lines, "\n")
  assert_true(body:find("Not running inside Rex", 1, true) ~= nil, body)
  assert_true(body:find("was not found on PATH", 1, true) ~= nil, body)
  reset_windows()
end)

test("examples/rex-init.lua passes through keys in Neovim and focuses panes elsewhere", function()
  local bindings = {}
  local focus_calls = {}
  local current_fg = "nvim"
  local env = setmetatable({
    rex = {
      bind = function(key, fn)
        bindings[key] = fn
      end,
      block = {
        call = function(creator, method, _)
          assert_eq(creator, "com.superlogical.terminal")
          assert_eq(method, "process")
          return { foreground = { name = current_fg } }
        end,
      },
      session = {
        focus_direction = function(args)
          focus_calls[#focus_calls + 1] = { method = "focus_direction", direction = args.direction }
        end,
        focus_previous_pane = function(_)
          focus_calls[#focus_calls + 1] = { method = "focus_previous_pane" }
        end,
      },
    },
  }, { __index = _G })

  local chunk, load_err = loadfile(root .. "/examples/rex-init.lua")
  assert_true(chunk ~= nil, "failed to load examples/rex-init.lua: " .. tostring(load_err))
  setfenv(chunk, env)
  chunk()

  assert_true(type(bindings["ctrl+h"]) == "function")
  assert_true(type(bindings["ctrl+j"]) == "function")
  assert_true(type(bindings["ctrl+k"]) == "function")
  assert_true(type(bindings["ctrl+l"]) == "function")
  assert_true(type(bindings["ctrl+\\"]) == "function")

  -- In Neovim: returns false so Rex sends key directly to Neovim.
  current_fg = "nvim"
  assert_eq(bindings["ctrl+h"]({ block_id = "block:1" }), false)
  assert_eq(bindings["ctrl+\\"]({ block_id = "block:1" }), false)
  assert_eq(#focus_calls, 0)

  -- Outside Neovim (e.g. zsh): calls rex.session.focus_* and returns true.
  current_fg = "zsh"
  assert_eq(bindings["ctrl+h"]({ block_id = "block:2" }), true)
  assert_eq(focus_calls[#focus_calls].method, "focus_direction")
  assert_eq(focus_calls[#focus_calls].direction, "left")

  assert_eq(bindings["ctrl+\\"]({ block_id = "block:2" }), true)
  assert_eq(focus_calls[#focus_calls].method, "focus_previous_pane")
end)

-- Restore notify and environment.
vim.notify = original_notify
set_env("PATH", saved_path)
for name, value in pairs(saved_env) do
  set_env(name, value)
end
pcall(vim.fn.delete, log_path)

io.stdout:write(string.format("\n%d passed, %d failed\n", passed, failed))
if failed > 0 then
  vim.cmd("cquit 1")
else
  vim.cmd("qa!")
end
