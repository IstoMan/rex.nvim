local M = {}

M.defaults = {
  -- Master switch for the default Ctrl-h/j/k/l and Ctrl-\ maps.
  -- `keybindings = false` is accepted as an alias.
  disable_default_keybindings = false,
  keybindings = {
    left = "<C-h>",
    down = "<C-j>",
    up = "<C-k>",
    right = "<C-l>",
    previous = "<C-\\>",
    next = false,
  },
  -- Also install navigation maps in terminal mode (excluding `<C-\>` so
  -- Neovim's built-in `<C-\><C-n>` escape from terminal mode keeps working).
  terminal_mode = true,
  -- Pass `--wrap` to `rex focus` when moving past a layout edge.
  wrap = false,
  -- When the current Rex block is zoomed, stay inside Neovim.
  disable_when_zoomed = false,
  -- Inherit a working directory for new Rex terminals.
  -- "current" uses vim.fn.getcwd(); "buffer" uses the current buffer's directory.
  cwd = "current",
  -- Default `--ratio` for `rex split`. nil leaves Rex's default of 50.
  split_ratio = nil,
  -- Focus a newly created split or tab.
  split_focus = true,
  tab_focus = true,
  -- Show a notification when a Rex-only command cannot run.
  notify = true,
  -- Executable name or path.
  rex_cmd = "rex",
}

local is_list = vim.islist or vim.tbl_islist

local function deepcopy(value)
  if type(value) ~= "table" then
    return value
  end
  local copy = {}
  for k, v in pairs(value) do
    copy[k] = deepcopy(v)
  end
  return copy
end

local function merge(dst, src)
  for k, v in pairs(src) do
    local nested = type(v) == "table" and type(dst[k]) == "table"
    if nested and not is_list(v) then
      merge(dst[k], v)
    else
      dst[k] = deepcopy(v)
    end
  end
  return dst
end

function M.resolve(opts)
  opts = opts or {}
  local cfg = deepcopy(M.defaults)
  merge(cfg, opts)

  if opts.keybindings == false then
    cfg.disable_default_keybindings = true
  end

  if cfg.keybindings == false then
    cfg.disable_default_keybindings = true
    cfg.keybindings = deepcopy(M.defaults.keybindings)
  end

  return cfg
end

M.current = M.resolve()

function M.set(opts)
  M.current = M.resolve(opts)
  return M.current
end

function M.get()
  return M.current
end

return M
