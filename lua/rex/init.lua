local cli = require("rex.cli")
local commands = require("rex.commands")
local config = require("rex.config")
local keymaps = require("rex.keymaps")
local layout = require("rex.layout")
local nav = require("rex.nav")
local split = require("rex.split")
local window = require("rex.window")

local M = {}

M.did_setup = false

function M.setup(opts)
  config.set(opts)
  commands.register()
  keymaps.apply()
  M.did_setup = true
  return M
end

-- Navigation
M.navigate = nav.navigate
M.left = nav.left
M.down = nav.down
M.up = nav.up
M.right = nav.right
M.previous = nav.previous
M.next = nav.next
M.is_zoomed = nav.is_zoomed

-- Splits
M.split = split.split
M.split_right = split.right
M.split_left = split.left
M.split_above = split.above
M.split_up = split.up
M.split_below = split.below
M.split_down = split.down

-- Windows / tabs
M.new_tab = window.new
M.list_windows = window.list
M.inspect_window = window.inspect
M.focus_window = window.focus
M.next_tab = window.next
M.prev_tab = window.prev
M.close_tab = window.close
M.rename_tab = window.rename

-- Layout
M.zoom = layout.zoom
M.zoom_on = layout.zoom_on
M.zoom_off = layout.zoom_off
M.close_pane = layout.close_block
M.focus_pane = layout.focus_block
M.inspect_pane = layout.inspect_block

-- Environment
M.inside = cli.inside
M.available = cli.available
M.executable = cli.executable

function M.get_config()
  return config.get()
end

return M
