local cli = require("rex.cli")
local util = require("rex.util")

local M = {}

local function shallow_copy(tbl)
  local out = {}
  if type(tbl) == "table" then
    for k, v in pairs(tbl) do
      out[k] = v
    end
  end
  return out
end

--- Toggle or set zoom with `rex zoom`.
--- @param opts? { on?: boolean, off?: boolean, block?: string }
function M.zoom(opts)
  opts = opts or {}
  if opts.on and opts.off then
    util.error("rex.nvim: cannot pass both on and off to zoom")
    return false
  end
  if not cli.require_rex() then
    return false
  end
  local args = { "zoom" }
  local block = opts.block or cli.block()
  if block then
    args[#args + 1] = "-b"
    args[#args + 1] = block
  end
  if opts.on then
    args[#args + 1] = "--on"
  elseif opts.off then
    args[#args + 1] = "--off"
  end
  local result = cli.run(args)
  return result.ok
end

function M.zoom_on(opts)
  local next_opts = shallow_copy(opts)
  next_opts.on = true
  next_opts.off = nil
  return M.zoom(next_opts)
end

function M.zoom_off(opts)
  local next_opts = shallow_copy(opts)
  next_opts.off = true
  next_opts.on = nil
  return M.zoom(next_opts)
end

function M.close_block(block)
  if not cli.require_rex() then
    return false
  end
  local target = block or cli.block()
  if not target then
    util.error("rex.nvim: no Rex block to close (REX_BLOCK is unset)")
    return false
  end
  local result = cli.run({ "block", "close", target })
  return result.ok
end

function M.focus_block(block)
  if not cli.require_rex() then
    return false
  end
  local args = { "block", "focus" }
  local target = block or cli.block()
  if target then
    args[#args + 1] = target
  end
  local result = cli.run(args)
  return result.ok
end

function M.inspect_block(block)
  if not cli.require_rex() then
    return nil
  end
  local args = { "block", "inspect" }
  local target = block or cli.block()
  if target then
    args[#args + 1] = target
  end
  local result = cli.run(args, { json = true })
  if not result.ok then
    return nil
  end
  return result.json or result.stdout
end

return M
