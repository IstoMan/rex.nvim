local cli = require("rex.cli")
local layout = require("rex.layout")
local nav = require("rex.nav")
local split = require("rex.split")
local util = require("rex.util")
local window = require("rex.window")

local M = {}

local registered = false

local function parse_split_args(arg_str, accept_direction)
  local tokens = util.split_args(arg_str)
  local opts = { command = {} }
  local direction
  local i = 1
  while i <= #tokens do
    local arg = tokens[i]
    if arg == "--" then
      for j = i + 1, #tokens do
        opts.command[#opts.command + 1] = tokens[j]
      end
      break
    elseif arg == "--ratio" or arg == "-ratio" then
      opts.ratio = tokens[i + 1] or ""
      i = i + 1
    elseif vim.startswith(arg, "--ratio=") then
      opts.ratio = arg:sub(9)
    elseif arg == "--cwd" then
      opts.cwd = tokens[i + 1]
      i = i + 1
    elseif vim.startswith(arg, "--cwd=") then
      opts.cwd = arg:sub(7)
    elseif arg == "--label" then
      opts.label = tokens[i + 1]
      i = i + 1
    elseif vim.startswith(arg, "--label=") then
      opts.label = arg:sub(9)
    elseif arg == "--focus=false" or arg == "--nofocus" then
      opts.focus = false
    elseif arg == "--focus=true" or arg == "--focus" then
      opts.focus = true
    elseif accept_direction and not direction and util.normalize_split_direction(arg) then
      direction = arg
    else
      opts.command[#opts.command + 1] = arg
    end
    i = i + 1
  end
  if #opts.command == 0 then
    opts.command = nil
  end
  return direction, opts
end

local function parse_tab_args(arg_str)
  local tokens = util.split_args(arg_str)
  local opts = { command = {} }
  local label
  local i = 1
  while i <= #tokens do
    local arg = tokens[i]
    if arg == "--" then
      for j = i + 1, #tokens do
        opts.command[#opts.command + 1] = tokens[j]
      end
      break
    elseif arg == "--cwd" then
      opts.cwd = tokens[i + 1]
      i = i + 1
    elseif vim.startswith(arg, "--cwd=") then
      opts.cwd = arg:sub(7)
    elseif arg == "--focus=false" or arg == "--nofocus" then
      opts.focus = false
    elseif arg == "--focus=true" or arg == "--focus" then
      opts.focus = true
    elseif not label and not vim.startswith(arg, "-") then
      label = arg
    else
      opts.command[#opts.command + 1] = arg
    end
    i = i + 1
  end
  if #opts.command == 0 then
    opts.command = nil
  end
  return label, opts
end

local function command(name, rhs, opts)
  vim.api.nvim_create_user_command(name, rhs, opts or {})
end

function M.register()
  if registered then
    return
  end
  registered = true

  command("RexNavigateLeft", function()
    nav.left()
  end, { desc = "Navigate left across Neovim splits and Rex panes" })
  command("RexNavigateDown", function()
    nav.down()
  end, { desc = "Navigate down across Neovim splits and Rex panes" })
  command("RexNavigateUp", function()
    nav.up()
  end, { desc = "Navigate up across Neovim splits and Rex panes" })
  command("RexNavigateRight", function()
    nav.right()
  end, { desc = "Navigate right across Neovim splits and Rex panes" })
  command("RexNavigatePrevious", function()
    nav.previous()
  end, { desc = "Navigate to the previous Neovim split or Rex pane" })
  command("RexNavigateNext", function()
    nav.next()
  end, { desc = "Navigate to the next Neovim split or Rex pane" })

  command("RexSplit", function(cmd)
    local direction, opts = parse_split_args(cmd.args, true)
    split.split(direction or "right", opts)
  end, {
    nargs = "*",
    desc = "Split the current Rex pane",
    complete = function()
      return { "right", "left", "above", "below", "up", "down" }
    end,
  })
  command("RexSplitRight", function(cmd)
    local _, opts = parse_split_args(cmd.args, false)
    split.right(opts)
  end, { nargs = "*", desc = "Split the current Rex pane to the right" })
  command("RexSplitLeft", function(cmd)
    local _, opts = parse_split_args(cmd.args, false)
    split.left(opts)
  end, { nargs = "*", desc = "Split the current Rex pane to the left" })
  command("RexSplitAbove", function(cmd)
    local _, opts = parse_split_args(cmd.args, false)
    split.above(opts)
  end, { nargs = "*", desc = "Split the current Rex pane above" })
  command("RexSplitUp", function(cmd)
    local _, opts = parse_split_args(cmd.args, false)
    split.up(opts)
  end, { nargs = "*", desc = "Split the current Rex pane above" })
  command("RexSplitBelow", function(cmd)
    local _, opts = parse_split_args(cmd.args, false)
    split.below(opts)
  end, { nargs = "*", desc = "Split the current Rex pane below" })
  command("RexSplitDown", function(cmd)
    local _, opts = parse_split_args(cmd.args, false)
    split.down(opts)
  end, { nargs = "*", desc = "Split the current Rex pane below" })

  command("RexNewTab", function(cmd)
    local label, opts = parse_tab_args(cmd.args)
    window.new(label, opts)
  end, { nargs = "*", desc = "Create a new Rex tab/window" })
  command("RexTabNext", function()
    window.next({ wrap = true })
  end, { desc = "Focus the next Rex tab/window" })
  command("RexTabPrev", function()
    window.prev({ wrap = true })
  end, { desc = "Focus the previous Rex tab/window" })
  command("RexTabPrevious", function()
    window.prev({ wrap = true })
  end, { desc = "Focus the previous Rex tab/window" })
  command("RexTabFocus", function(cmd)
    local target = util.trim(cmd.args)
    window.focus(target ~= "" and target or nil)
  end, { nargs = "?", desc = "Focus a Rex tab/window by id, label, or position" })
  command("RexTabClose", function(cmd)
    local target = util.trim(cmd.args)
    window.close(target ~= "" and target or nil)
  end, { nargs = "?", desc = "Close a Rex tab/window" })
  command("RexTabRename", function(cmd)
    window.rename(util.trim(cmd.args))
  end, { nargs = 1, desc = "Rename the current Rex tab/window" })
  command("RexWindows", function()
    local listed = window.list()
    if listed == nil then
      return
    end
    if type(listed) == "table" then
      vim.notify(vim.inspect(listed), vim.log.levels.INFO, { title = "rex.nvim" })
    else
      vim.notify(tostring(listed), vim.log.levels.INFO, { title = "rex.nvim" })
    end
  end, { desc = "List Rex windows in the current session" })

  command("RexZoom", function()
    layout.zoom()
  end, { desc = "Toggle zoom on the current Rex pane" })
  command("RexZoomOn", function()
    layout.zoom_on()
  end, { desc = "Zoom the current Rex pane" })
  command("RexZoomOff", function()
    layout.zoom_off()
  end, { desc = "Restore the current Rex pane from zoom" })
  command("RexClosePane", function(cmd)
    local target = util.trim(cmd.args)
    layout.close_block(target ~= "" and target or nil)
  end, { nargs = "?", desc = "Close a Rex pane (defaults to the current pane)" })
  command("RexFocusPane", function(cmd)
    local target = util.trim(cmd.args)
    layout.focus_block(target ~= "" and target or nil)
  end, { nargs = "?", desc = "Focus a Rex pane by id, label, or suffix" })

  command("RexStatus", function()
    local lines = {
      "inside: " .. tostring(cli.inside()),
      "executable: " .. tostring(cli.executable()),
      "REX_SESSION: " .. tostring(vim.env.REX_SESSION or ""),
      "REX_BLOCK: " .. tostring(vim.env.REX_BLOCK or ""),
      "REX_SERVER: " .. tostring(vim.env.REX_SERVER or ""),
      "REX_CLIENT: " .. tostring(vim.env.REX_CLIENT or ""),
    }
    vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO, { title = "rex.nvim" })
  end, { desc = "Show rex.nvim environment status" })
end

return M
