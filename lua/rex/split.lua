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

--- Split the current Rex block.
--- Uses `rex split --split=right|left|above|below`.
--- @param direction? string
--- @param opts? table
function M.split(direction, opts)
  opts = opts or {}
  local split_dir = util.normalize_split_direction(direction or opts.direction or "right")
  if not split_dir then
    util.error("rex.nvim: split direction must be right, left, above/up, or below/down")
    return nil
  end

  if not cli.require_rex() then
    return nil
  end

  local args = { "split", "--split=" .. split_dir }

  local ratio = opts.ratio
  if ratio == nil then
    ratio = config.get().split_ratio
  end
  if ratio ~= nil then
    ratio = tonumber(ratio)
    if not ratio or ratio < 1 or ratio > 99 then
      util.error("rex.nvim: --ratio must be a percent between 1 and 99")
      return nil
    end
    args[#args + 1] = "--ratio"
    args[#args + 1] = tostring(math.floor(ratio))
  end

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
    focus = config.get().split_focus
  end
  if focus == false then
    args[#args + 1] = "--focus=false"
  end

  if opts.label and opts.label ~= "" then
    args[#args + 1] = "--label"
    args[#args + 1] = opts.label
  end

  local block = opts.block
  if block == nil and not opts.window then
    block = cli.block()
  end
  if block then
    args[#args + 1] = "--block"
    args[#args + 1] = block
  end

  if opts.window then
    args[#args + 1] = "--window"
    args[#args + 1] = opts.window
  end

  append_command(args, opts.command or opts.cmd)

  local result = cli.run(args, { json = true })
  if not result.ok then
    return nil
  end
  return result.json or result.stdout
end

function M.right(opts)
  return M.split("right", opts)
end

function M.left(opts)
  return M.split("left", opts)
end

function M.above(opts)
  return M.split("above", opts)
end

function M.up(opts)
  return M.split("above", opts)
end

function M.below(opts)
  return M.split("below", opts)
end

function M.down(opts)
  return M.split("below", opts)
end

return M
