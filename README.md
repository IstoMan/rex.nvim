# rex.nvim

Seamless Neovim integration for [Rex](https://www.superlogical.com/rex), Superlogical's terminal multiplexer.

Move between Neovim splits and Rex panes with the same keys, split Rex panes from Neovim, and create or manage Rex tabs without leaving the editor. The experience follows the same model as `vim-tmux-navigator`, `nvim-tmux-navigation`, `tmux.nvim`, and `smart-splits.nvim`.

Rex organizes work as a **session** of **windows** (tabs). Each window holds a layout of **blocks** (panes). Inside a Rex terminal, Rex sets `REX_BLOCK` (and `REX_BIN_DIR`). The CLI infers your session from `REX_BLOCK`. `REX_SESSION` and `REX_SERVER` are optional overrides — useful for scripts and non-default servers — and are not injected into every terminal.

## Requirements

- Neovim >= 0.9
- The `rex` CLI on `PATH` when you want Rex pane, split, or tab commands
- A Rex terminal (`REX_BLOCK`, `REX_SESSION`, or `REX_SERVER` set) for Rex-side actions

Navigation between Neovim splits always works, including outside Rex and when `rex` is missing.

## Installation

### lazy.nvim

```lua
{
  "IstoMan/rex.nvim",
  event = "VeryLazy",
  opts = {
    -- see Configuration
  },
}
```

### packer.nvim

```lua
use({
  "IstoMan/rex.nvim",
  config = function()
    require("rex").setup()
  end,
})
```

### vim-plug

```vim
Plug 'IstoMan/rex.nvim'
```

The plugin auto-loads and installs the default keymaps. Call `require("rex").setup({...})` to override them.

## Default keymaps

| Key | Modes | Action |
| --- | --- | --- |
| `<C-h>` | `n`, `t` | Navigate left |
| `<C-j>` | `n`, `t` | Navigate down |
| `<C-k>` | `n`, `t` | Navigate up |
| `<C-l>` | `n`, `t` | Navigate right |
| `<C-\>` | `n` | Previous Neovim split, or `rex focus prev` at the edge |

`<C-\>` is intentionally not mapped in terminal mode so Neovim's built-in `<C-\><C-n>` escape from `:terminal` buffers keeps working. If you bind `previous` to another key (such as `<A-\>`), it is mapped in terminal mode as well. Disable all default keymaps with `disable_default_keybindings = true` or `keybindings = false`.

When a Neovim split exists in the requested direction, rex.nvim uses `wincmd`. At the Neovim edge, and only while running inside Rex, it runs `rex focus left|down|up|right`.

## Configuration

```lua
require("rex").setup({
  disable_default_keybindings = false,
  keybindings = {
    left = "<C-h>",
    down = "<C-j>",
    up = "<C-k>",
    right = "<C-l>",
    previous = "<C-\\>",
    next = false, -- set a lhs such as "<C-n>" to enable
  },
  terminal_mode = true,
  wrap = false,                 -- pass `--wrap` to `rex focus`
  disable_when_zoomed = false,  -- stay in Neovim when the Rex pane is zoomed
  cwd = "current",              -- "current", "buffer", or false
  split_ratio = nil,            -- optional default `--ratio`
  split_focus = true,
  tab_focus = true,
  notify = true,
  rex_cmd = "rex",
})
```

## Lua API

```lua
local rex = require("rex")

rex.navigate("left") -- left|down|up|right|previous|next
rex.left(); rex.down(); rex.up(); rex.right()
rex.previous(); rex.next()

rex.split("right", {
  ratio = 30,
  cwd = vim.fn.getcwd(),
  focus = true,
  label = "logs",
  command = { "tail", "-f", "app.log" },
})
rex.split_right(); rex.split_left(); rex.split_above(); rex.split_below()
rex.split_up(); rex.split_down()

rex.new_tab("tests", { cwd = vim.fn.getcwd(), command = { "make", "test" } })
rex.list_windows()
rex.focus_window("next", { wrap = true })
rex.next_tab(); rex.prev_tab()
rex.close_tab(); rex.rename_tab("editor")

rex.zoom(); rex.zoom_on(); rex.zoom_off()
rex.close_pane(); rex.focus_pane("logs")

rex.inside(); rex.available(); rex.executable()
```

## User commands

| Command | Rex CLI |
| --- | --- |
| `:RexNavigateLeft` / `Down` / `Up` / `Right` | `rex focus left\|down\|up\|right` at the Neovim edge |
| `:RexNavigatePrevious` | `wincmd p`, else `rex focus prev` |
| `:RexNavigateNext` | next Neovim split, else `rex focus next` |
| `:RexSplit [direction] [flags] [-- cmd...]` | `rex split --split=right\|left\|above\|below` |
| `:RexSplitRight` / `Left` / `Above` / `Up` / `Below` / `Down` | same, with a fixed direction |
| `:RexNewTab [label] [--cwd DIR] [--focus=false] [-- cmd...]` | `rex window new` |
| `:RexTabNext` / `:RexTabPrev` | `rex window focus next\|prev --wrap` |
| `:RexTabFocus [window]` | `rex window focus` |
| `:RexTabClose [window]` | `rex window close` |
| `:RexTabRename {label}` | `rex window rename` |
| `:RexWindows` | `rex window ls --json` |
| `:RexZoom` / `:RexZoomOn` / `:RexZoomOff` | `rex zoom` / `--on` / `--off` |
| `:RexClosePane [block]` | `rex block close` |
| `:RexFocusPane [block]` | `rex block focus` |
| `:RexStatus` | show Rex environment variables |
| `:checkhealth rex` | plugin health report |

Split flags accepted by `:RexSplit*`: `--ratio PCT`, `--cwd DIR`, `--label TEXT`, `--focus=false`. Quoted arguments and escaped spaces are supported in `:RexSplit*` and `:RexNewTab` (for example, `:RexSplitRight --label "dev server" -- sh -c "npm run dev"`).

By default, new splits and tabs inherit Neovim's current working directory.

## Rex CLI commands used

Every flag below is verified against the official Rex CLI reference:

- `rex focus [-s SESSION] left|right|up|down|next|prev [--wrap]`
- `rex split [-s SESSION] --split=right|left|above|below [--ratio PCT] [--cwd DIR] [--focus=false] [--label TEXT] [--block BLOCK] [--window WINDOW] [--json] [-- COMMAND...]`
- `rex window new [-s SESSION] [--cwd DIR] [--focus=false] [--json] [LABEL] [-- COMMAND...]`
- `rex window ls [-s SESSION] --json`
- `rex window inspect [-s SESSION] [WINDOW] --json`
- `rex window focus [-s SESSION] [--wrap] [WINDOW|next|prev]`
- `rex window close [-s SESSION] WINDOW`
- `rex window rename [-s SESSION] [WINDOW] LABEL`
- `rex zoom [-s SESSION] [-b BLOCK] [--on|--off]`
- `rex block close [-s SESSION] BLOCK`
- `rex block focus [-s SESSION] [BLOCK]`
- `rex block inspect [-s SESSION] [BLOCK] --json`
- `rex session inspect --json`
- `rex api call -s SESSION_OR_BLOCK session.view` (zoom state: `tiled_zoomed_block_id`, `zoomed_block_id`)

Exit codes follow the Rex CLI: `0` success, `2` invalid command line, `3` target not found or ambiguous, `4` server unreachable.

## Companion Rex configuration

Default Rex shortcuts use Alt/Cmd chords and do not bind `ctrl+h/j/k/l` or `ctrl+\`, so those keys reach Neovim without any Rex configuration.

To use the same keys in **other** Rex panes (shells, log panes, agents) to move back into Neovim without breaking Neovim-side bindings, copy [`examples/rex-init.lua`](examples/rex-init.lua) to `~/.config/rex/init.lua` and run `rex config reload`.

How it avoids intercepting Neovim keys:

1. Each `rex.bind(key, fn)` callback checks the focused block's foreground process via `rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })`.
2. When Neovim (`nvim` / `vim`) is in the foreground, the callback returns `false`. Per Rex's keybinding rules, returning `false` passes the original key directly through to the focused terminal so `rex.nvim` handles split navigation inside Neovim and delegates to `rex focus` at the edge.
3. When any other program is in the foreground, the callback calls `rex.session.focus_direction({ direction = ... })` (or `rex.session.focus_previous_pane({})`) and returns `true`.

## Health

```vim
:checkhealth rex
```

The report checks Neovim version, the `rex` executable, Rex environment variables, and server reachability.

## Tests

```bash
make test
# or
./scripts/test.sh
```

The suite runs luacheck, loads every Lua module (and `examples/rex-init.lua`), and executes headless Neovim tests against a strict mock `rex` binary that validates subcommands and flags. It covers split layouts, terminal mode, tabpages, edge navigation, split/tab flags and quoted commands, keymaps, floating windows, zoom state, missing `rex`, exit codes 3 and 4, and `:checkhealth rex`.

### Live integration tests

When the real `rex` CLI is installed, run end-to-end tests against a temporary local Rex server:

```bash
make test-live
# or
./scripts/test-live.sh
```

This starts an isolated Rex server on a temp socket/state dir, creates a throwaway session, verifies the environment variables Rex sets inside a real terminal block, validates `examples/rex-init.lua` with `rex config check`, smokes Neovim inside a Rex block, then runs `tests/live.lua` (splits, navigation with live focus changes, tabs, zoom/`session.view` JSON, pane close/focus, user commands). The mock suite above stays fully offline.

## License

MIT
