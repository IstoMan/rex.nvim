local config = require("rex.config")

local M = {}

function M.notify(msg, level)
  if not config.get().notify then
    return
  end
  vim.notify(msg, level or vim.log.levels.INFO, { title = "rex.nvim" })
end

function M.warn(msg)
  M.notify(msg, vim.log.levels.WARN)
end

function M.error(msg)
  M.notify(msg, vim.log.levels.ERROR)
end

function M.trim(s)
  if not s then
    return ""
  end
  return (tostring(s):gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.non_empty_string(v)
  if type(v) == "string" and v ~= "" then
    return v
  end
  return nil
end

function M.decode_json(text)
  text = M.trim(text)
  if text == "" then
    return nil, "empty JSON"
  end
  local decoder = (vim.json and vim.json.decode) or vim.fn.json_decode
  local ok, decoded = pcall(decoder, text)
  if not ok then
    return nil, decoded
  end
  return decoded
end

--- Shell-like argument tokenizer for user commands.
--- Supports single quotes, double quotes, and backslash escapes.
--- @param str string
--- @return string[]
function M.split_args(str)
  local args = {}
  if type(str) ~= "string" or str == "" then
    return args
  end

  local current = {}
  local has_token = false
  local quote = nil
  local i = 1
  local len = #str

  while i <= len do
    local ch = str:sub(i, i)
    if quote == "'" then
      if ch == "'" then
        quote = nil
      else
        current[#current + 1] = ch
      end
    elseif quote == '"' then
      if ch == '"' then
        quote = nil
      elseif ch == "\\" and i < len then
        local nxt = str:sub(i + 1, i + 1)
        if nxt == '"' or nxt == "\\" or nxt == "$" or nxt == "`" then
          current[#current + 1] = nxt
          i = i + 1
        else
          current[#current + 1] = ch
        end
      else
        current[#current + 1] = ch
      end
    else
      if ch == "'" or ch == '"' then
        quote = ch
        has_token = true
      elseif ch == "\\" and i < len then
        current[#current + 1] = str:sub(i + 1, i + 1)
        has_token = true
        i = i + 1
      elseif ch:match("%s") then
        if has_token then
          args[#args + 1] = table.concat(current)
          current = {}
          has_token = false
        end
      else
        current[#current + 1] = ch
        has_token = true
      end
    end
    i = i + 1
  end

  if has_token then
    args[#args + 1] = table.concat(current)
  end

  return args
end

function M.is_float(win)
  win = win or vim.api.nvim_get_current_win()
  if not vim.api.nvim_win_is_valid(win) then
    return false
  end
  local cfg = vim.api.nvim_win_get_config(win)
  return cfg.relative ~= nil and cfg.relative ~= ""
end

function M.listed_wins()
  local wins = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_is_valid(win) and not M.is_float(win) then
      wins[#wins + 1] = win
    end
  end
  table.sort(wins, function(a, b)
    return vim.api.nvim_win_get_number(a) < vim.api.nvim_win_get_number(b)
  end)
  return wins
end

function M.resolve_cwd(explicit)
  if type(explicit) == "string" and explicit ~= "" then
    return explicit
  end
  local mode = config.get().cwd
  if mode == false or mode == nil or mode == "" then
    return nil
  end
  if mode == "buffer" then
    local name = vim.api.nvim_buf_get_name(0)
    if name ~= "" then
      local dir = vim.fn.fnamemodify(name, ":p:h")
      if vim.fn.isdirectory(dir) == 1 then
        return dir
      end
    end
  end
  return vim.fn.getcwd()
end

function M.normalize_split_direction(direction)
  if not direction or direction == "" then
    return "right"
  end
  direction = string.lower(direction)
  local map = {
    right = "right",
    left = "left",
    above = "above",
    up = "above",
    below = "below",
    down = "below",
    h = "left",
    j = "below",
    k = "above",
    l = "right",
  }
  return map[direction]
end

function M.normalize_focus_direction(direction)
  if not direction or direction == "" then
    return nil
  end
  direction = string.lower(direction)
  local map = {
    left = "left",
    right = "right",
    up = "up",
    down = "down",
    next = "next",
    prev = "prev",
    previous = "prev",
    h = "left",
    j = "down",
    k = "up",
    l = "right",
    p = "prev",
    n = "next",
  }
  return map[direction]
end

function M.wincmd_for(direction)
  local map = {
    left = "h",
    down = "j",
    up = "k",
    right = "l",
    prev = "p",
    previous = "p",
  }
  return map[direction]
end

return M
