local cli = require("rex.cli")
local config = require("rex.config")
local util = require("rex.util")

local M = {}

local function append_command(args, command)
  if command == nil then
    return args
  end
  local list
  if type(command) == "string" then
    if command == "" then
      return args
    end
    list = { command }
  elseif type(command) == "table" then
    list = command
  else
    return args
  end
  if #list == 0 then
    return args
  end
  args[#args + 1] = "--"
  for _, part in ipairs(list) do
    args[#args + 1] = tostring(part)
  end
  return args
end

local function window_id_from(value)
  if type(value) ~= "table" then
    return nil
  end
  local id = util.non_empty_string(value.window_id) or util.non_empty_string(value.id)
  if not id and type(value.window) == "table" then
    id = util.non_empty_string(value.window.window_id) or util.non_empty_string(value.window.id)
  end
  return id
end

--- Create a Rex window (tab) with `rex window new`.
--- @param label? string|table
--- @param opts? table
function M.new(label, opts)
  if type(label) == "table" then
    opts = label
    label = opts.label
  end
  opts = opts or {}
  if not cli.require_rex() then
    return nil
  end

  local args = { "window", "new" }

  local cwd
  if opts.cwd == false then
    cwd = nil
  else
    cwd = util.resolve_cwd(opts.cwd)
  end
  if cwd then
    args[#args + 1] = "--cwd"
    args[#args + 1] = cwd
  end

  local focus = opts.focus
  if focus == nil then
    focus = config.get().tab_focus
  end
  if focus == false then
    args[#args + 1] = "--focus=false"
  end

  if label and label ~= "" then
    args[#args + 1] = label
  end

  append_command(args, opts.command or opts.cmd)

  local result = cli.run(args, { json = true })
  if not result.ok then
    return nil
  end
  return result.json or result.stdout
end

function M.list()
  if not cli.require_rex() then
    return nil
  end
  local result = cli.run({ "window", "ls" }, { json = true })
  if not result.ok then
    return nil
  end
  return result.json or result.stdout
end

function M.inspect(window)
  if not cli.require_rex() then
    return nil
  end
  local args = { "window", "inspect" }
  if window and window ~= "" then
    args[#args + 1] = window
  end
  local result = cli.run(args, { json = true })
  if not result.ok then
    return nil
  end
  return result.json or result.stdout
end

function M.focus(target, opts)
  opts = opts or {}
  if not cli.require_rex() then
    return false
  end
  local args = { "window", "focus" }
  if opts.wrap then
    args[#args + 1] = "--wrap"
  end
  if target and target ~= "" then
    args[#args + 1] = tostring(target)
  end
  local result = cli.run(args)
  return result.ok
end

function M.next(opts)
  return M.focus("next", opts)
end

function M.prev(opts)
  return M.focus("prev", opts)
end

function M.close(window)
  if not cli.require_rex() then
    return false
  end
  local target = window
  if not target or target == "" then
    local info = M.inspect()
    target = window_id_from(info)
    if not target then
      util.error("rex.nvim: could not determine the current Rex window to close")
      return false
    end
  end
  local result = cli.run({ "window", "close", tostring(target) })
  return result.ok
end

function M.rename(label, window)
  if not label or label == "" then
    util.error("rex.nvim: window label is required")
    return false
  end
  if not cli.require_rex() then
    return false
  end
  local args = { "window", "rename" }
  if window and window ~= "" then
    args[#args + 1] = window
    args[#args + 1] = label
  else
    args[#args + 1] = label
  end
  local result = cli.run(args)
  return result.ok
end

return M
