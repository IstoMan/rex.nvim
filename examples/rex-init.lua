-- Companion Rex configuration for rex.nvim.
-- Save as ~/.config/rex/init.lua, then run `rex config reload`.
--
-- Default Rex shortcuts do not bind Ctrl-h/j/k/l or Ctrl-\, so those keys
-- reach Neovim without any Rex configuration. Add these function bindings
-- when you also want Ctrl-h/j/k/l and Ctrl-\ to navigate out of non-Neovim
-- Rex panes (shells, logs, agents) back into Neovim.
--
-- How passthrough works in Rex:
-- `rex.bind(key, fn)` passes the original key straight to the focused
-- terminal whenever `fn` returns `false` (or `nil`), and consumes the key
-- when `fn` returns `true`. So when Neovim is the foreground process, Rex
-- leaves the key untouched for rex.nvim to handle; otherwise Rex moves
-- pane focus directly via `rex.session.focus_direction`.

local terminal = "com.superlogical.terminal"

local function foreground_name(ctx)
  local args = {}
  if ctx and ctx.block_id then
    args.block_id = ctx.block_id
  end
  local ok, proc = pcall(rex.block.call, terminal, "process", args)
  if not ok or type(proc) ~= "table" or type(proc.foreground) ~= "table" then
    return nil
  end
  return proc.foreground.name
end

local function is_nvim(ctx)
  local name = foreground_name(ctx)
  if not name then
    return false
  end
  name = string.lower(name)
  return name == "nvim" or name == "vim" or name:match("[/\\]n?vim$") ~= nil
end

local function nav(direction)
  return function(ctx)
    if is_nvim(ctx) then
      return false
    end
    rex.session.focus_direction({ direction = direction })
    return true
  end
end

rex.bind("ctrl+h", nav("left"))
rex.bind("ctrl+j", nav("down"))
rex.bind("ctrl+k", nav("up"))
rex.bind("ctrl+l", nav("right"))
rex.bind("ctrl+\\", function(ctx)
  if is_nvim(ctx) then
    return false
  end
  rex.session.focus_previous_pane({})
  return true
end)

-- Optional tmux-style leader bindings. Uncomment only if you want `ctrl+b`
-- to act as a Rex sequence prefix (note: binding `ctrl+b>...` intercepts
-- Vim's `<C-b>` page-up unless you also bind `ctrl+b>ctrl+b` to send it).
--
-- rex.bind("ctrl+b>c", "client.tab.new")
-- rex.bind("ctrl+b>n", "client.tab.next")
-- rex.bind("ctrl+b>p", "client.tab.previous")
-- rex.bind("ctrl+b>shift+5", "pane.split", { direction = "right" })
-- rex.bind("ctrl+b>shift+'", "pane.split", { direction = "down" })
-- rex.bind("ctrl+b>z", "pane.zoom")
-- rex.bind("ctrl+b>x", "pane.close")
-- rex.bind("ctrl+b>ctrl+b", "pane.send_key", { key = "ctrl+b" })
