local config = require("rex.config")

local M = {}

M.applied = {}

local ACTIONS = {
  left = "RexNavigateLeft",
  down = "RexNavigateDown",
  up = "RexNavigateUp",
  right = "RexNavigateRight",
  previous = "RexNavigatePrevious",
  next = "RexNavigateNext",
}

local function is_term_escape_prefix(lhs)
  return type(lhs) == "string" and string.lower(lhs) == "<c-\\>"
end

local function map_one(mode, lhs, rhs, desc)
  if not lhs or lhs == false or lhs == "" then
    return
  end
  vim.keymap.set(mode, lhs, rhs, {
    silent = true,
    noremap = true,
    desc = desc,
  })
  M.applied[#M.applied + 1] = { mode = mode, lhs = lhs }
end

function M.clear()
  for _, item in ipairs(M.applied) do
    pcall(vim.keymap.del, item.mode, item.lhs)
  end
  M.applied = {}
end

function M.apply()
  M.clear()
  local cfg = config.get()
  if cfg.disable_default_keybindings then
    return
  end

  local keys = cfg.keybindings or {}
  for name, command in pairs(ACTIONS) do
    local lhs = keys[name]
    if lhs and lhs ~= false then
      map_one("n", lhs, "<Cmd>" .. command .. "<CR>", "Rex navigate " .. name)
      -- Do not shadow `<C-\><C-n>` in terminal mode.
      if cfg.terminal_mode and not is_term_escape_prefix(lhs) then
        map_one("t", lhs, "<C-\\><C-n><Cmd>" .. command .. "<CR>", "Rex navigate " .. name)
      end
    end
  end
end

return M
