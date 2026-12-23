local cli = require("rex.cli")
local config = require("rex.config")
local util = require("rex.util")

local M = {}

local last_left_nvim = false
local augroup_registered = false

local function ensure_autocmd()
  if augroup_registered then
    return
  end
  augroup_registered = true
  local group = vim.api.nvim_create_augroup("RexNvimNavigation", { clear = true })
  vim.api.nvim_create_autocmd("WinEnter", {
    group = group,
    callback = function()
      last_left_nvim = false
    end,
  })
end

local function current_win()
  return vim.api.nvim_get_current_win()
end

local function try_wincmd(cmd)
  local before = current_win()
  local ok = pcall(vim.cmd, "wincmd " .. cmd)
  if not ok then
    return false
  end
  return current_win() ~= before
end

local function zoomed_block_id()
  if not cli.available() then
    return nil
  end
  -- `rex api call session.view` needs `-s` to attach to the session.
  -- Per Rex CLI docs, `-s` accepts either a session ID/label or a full block ID.
  local session_target = cli.session() or cli.block()
  local result = cli.run({ "api", "call", "session.view" }, {
    notify = false,
    json = false,
    session = session_target or false,
  })
  if not result.ok then
    return nil
  end
  local view = util.decode_json(result.stdout)
  if type(view) ~= "table" then
    return nil
  end

  local block = cli.block()
  local active_window_id = util.non_empty_string(view.active_window_id)
  if type(view.windows) == "table" then
    for _, window in ipairs(view.windows) do
      if type(window) == "table" then
        local tiled = util.non_empty_string(window.tiled_zoomed_block_id)
        local floating = util.non_empty_string(window.zoomed_block_id)
        if block and (tiled == block or floating == block) then
          return block
        end
        local wid = util.non_empty_string(window.window_id) or util.non_empty_string(window.id)
        local is_active = window.active == true
          or window.is_active == true
          or (active_window_id ~= nil and wid == active_window_id)
        if is_active then
          return tiled or floating
        end
      end
    end
  end

  return util.non_empty_string(view.tiled_zoomed_block_id) or util.non_empty_string(view.zoomed_block_id)
end

function M.is_zoomed()
  local zoomed = zoomed_block_id()
  if not zoomed then
    return false
  end
  local block = cli.block()
  if block then
    return zoomed == block
  end
  return true
end

local function rex_focus(direction)
  local args = { "focus", direction }
  if config.get().wrap then
    args[#args + 1] = "--wrap"
  end
  -- `rex focus` does not accept `--json`.
  local result = cli.run(args, { notify = true })
  last_left_nvim = result.ok
  return result.ok
end

local function at_nvim_edge_then_rex(direction)
  if util.is_float() then
    return false
  end

  if config.get().disable_when_zoomed and cli.available() and M.is_zoomed() then
    return false
  end

  if not cli.available() then
    return false
  end

  return rex_focus(direction)
end

function M.left()
  return M.navigate("left")
end

function M.down()
  return M.navigate("down")
end

function M.up()
  return M.navigate("up")
end

function M.right()
  return M.navigate("right")
end

function M.previous()
  return M.navigate("previous")
end

function M.next()
  return M.navigate("next")
end

--- Navigate in a direction. Stays inside Neovim when a split exists.
--- At the Neovim edge, delegates to `rex focus` when running inside Rex.
--- @param direction string left|down|up|right|previous|next|h|j|k|l|p|n
--- @return boolean moved
function M.navigate(direction)
  ensure_autocmd()

  local focus_dir = util.normalize_focus_direction(direction)
  if not focus_dir then
    util.error("rex.nvim: unknown navigation direction: " .. tostring(direction))
    return false
  end

  if util.is_float() or vim.fn.getcmdwintype() ~= "" then
    return false
  end

  if focus_dir == "prev" then
    if last_left_nvim and cli.available() then
      last_left_nvim = false
      return at_nvim_edge_then_rex("prev")
    end
    if try_wincmd("p") then
      last_left_nvim = false
      return true
    end
    return at_nvim_edge_then_rex("prev")
  end

  if focus_dir == "next" then
    local wins = util.listed_wins()
    local current = current_win()
    local index
    for i, win in ipairs(wins) do
      if win == current then
        index = i
        break
      end
    end
    if index and index < #wins then
      vim.api.nvim_set_current_win(wins[index + 1])
      last_left_nvim = false
      return true
    end
    return at_nvim_edge_then_rex("next")
  end

  local cmd = util.wincmd_for(focus_dir)
  if cmd and try_wincmd(cmd) then
    last_left_nvim = false
    return true
  end

  return at_nvim_edge_then_rex(focus_dir)
end

function M.reset_state()
  last_left_nvim = false
end

ensure_autocmd()

return M
