local config = require("rex.config")
local util = require("rex.util")

local M = {}

M.EXIT = {
  OK = 0,
  FAILED = 1,
  BAD_COMMAND = 2,
  NOT_FOUND = 3,
  UNREACHABLE = 4,
  INTERRUPTED = 130,
}

-- Two-word subcommand prefixes so injected flags sit right after the
-- subcommand (e.g. `rex window new -s work`, `rex api call -s work session.view`).
local TWO_WORD_COMMANDS = {
  window = true,
  block = true,
  session = true,
  api = true,
  client = true,
  forward = true,
  server = true,
  config = true,
  hosts = true,
  terminfo = true,
  skill = true,
}

local function env_nonempty(name)
  local value = vim.env[name]
  return type(value) == "string" and value ~= ""
end

function M.rex_cmd()
  return config.get().rex_cmd or "rex"
end

function M.executable()
  return vim.fn.executable(M.rex_cmd()) == 1
end

function M.inside()
  return env_nonempty("REX_BLOCK") or env_nonempty("REX_SESSION") or env_nonempty("REX_SERVER")
end

function M.session()
  if env_nonempty("REX_SESSION") then
    return vim.env.REX_SESSION
  end
  return nil
end

function M.block()
  if env_nonempty("REX_BLOCK") then
    return vim.env.REX_BLOCK
  end
  return nil
end

function M.server()
  if env_nonempty("REX_SERVER") then
    return vim.env.REX_SERVER
  end
  return nil
end

function M.client()
  if env_nonempty("REX_CLIENT") then
    return vim.env.REX_CLIENT
  end
  return nil
end

function M.available()
  return M.inside() and M.executable()
end

function M.unavailable_reason()
  if not M.inside() then
    return "rex.nvim: not running inside Rex (REX_BLOCK, REX_SESSION, and REX_SERVER are unset)"
  end
  if not M.executable() then
    return "rex.nvim: `" .. M.rex_cmd() .. "` was not found on PATH"
  end
  return nil
end

local function has_flag(args, names)
  for _, arg in ipairs(args) do
    for _, name in ipairs(names) do
      if arg == name or vim.startswith(arg, name .. "=") then
        return true
      end
    end
    if arg == "--" then
      break
    end
  end
  return false
end

local function insert_after_subcommand(args, extra)
  local split_at = 1
  if TWO_WORD_COMMANDS[args[1]] and args[2] and not vim.startswith(args[2], "-") then
    split_at = 2
  end
  local out = {}
  for i = 1, math.min(split_at, #args) do
    out[#out + 1] = args[i]
  end
  for _, item in ipairs(extra) do
    out[#out + 1] = item
  end
  for i = split_at + 1, #args do
    out[#out + 1] = args[i]
  end
  return out
end

local function insert_before_dashdash(args, extra)
  local out = {}
  local inserted = false
  for _, arg in ipairs(args) do
    if not inserted and arg == "--" then
      for _, item in ipairs(extra) do
        out[#out + 1] = item
      end
      inserted = true
    end
    out[#out + 1] = arg
  end
  if not inserted then
    for _, item in ipairs(extra) do
      out[#out + 1] = item
    end
  end
  return out
end

local function with_session(args, session_override)
  local session = session_override or M.session()
  if not session or has_flag(args, { "-s", "--session" }) then
    return args
  end
  return insert_after_subcommand(args, { "-s", session })
end

local function exec(argv)
  if type(vim.system) == "function" then
    local ok, obj = pcall(function()
      return vim.system(argv, { text = true }):wait()
    end)
    if not ok then
      return -1, "", tostring(obj)
    end
    return obj.code or -1, obj.stdout or "", obj.stderr or ""
  end

  local ok, output = pcall(vim.fn.system, argv)
  if not ok then
    return -1, "", tostring(output)
  end
  local code = vim.v.shell_error
  output = output or ""
  -- vim.fn.system merges stderr into stdout.
  if code == 0 then
    return code, output, ""
  end
  return code, "", output
end

function M.status_message(code, stderr)
  stderr = util.trim(stderr)
  if code == M.EXIT.BAD_COMMAND then
    return "rex.nvim: invalid rex command line" .. (stderr ~= "" and (": " .. stderr) or "")
  end
  if code == M.EXIT.NOT_FOUND then
    return "rex.nvim: Rex target was not found or was ambiguous" .. (stderr ~= "" and (": " .. stderr) or "")
  end
  if code == M.EXIT.UNREACHABLE then
    return "rex.nvim: Rex server could not be reached" .. (stderr ~= "" and (": " .. stderr) or "")
  end
  if code == M.EXIT.INTERRUPTED then
    return "rex.nvim: rex command was interrupted"
  end
  if stderr ~= "" then
    return "rex.nvim: " .. stderr
  end
  return "rex.nvim: rex exited with status " .. tostring(code)
end

--- Run `rex` with the given argument list.
--- @param args string[]
--- @param opts? table
--- @return table
function M.run(args, opts)
  opts = opts or {}
  local result = {
    ok = false,
    code = -1,
    stdout = "",
    stderr = "",
    json = nil,
  }

  if opts.require_rex ~= false then
    local reason = M.unavailable_reason()
    if reason then
      result.stderr = reason
      result.skipped = true
      if opts.notify ~= false then
        util.warn(reason)
      end
      return result
    end
  elseif not M.executable() then
    result.stderr = "rex.nvim: `" .. M.rex_cmd() .. "` was not found on PATH"
    result.skipped = true
    if opts.notify ~= false then
      util.warn(result.stderr)
    end
    return result
  end

  local argv = { M.rex_cmd() }
  local final_args = args
  if opts.session ~= false then
    local override = type(opts.session) == "string" and opts.session or nil
    final_args = with_session(args, override)
  end
  if opts.json and not has_flag(final_args, { "--json" }) then
    -- Keep `--json` before `--` so it is not treated as part of COMMAND.
    final_args = insert_before_dashdash(final_args, { "--json" })
  end
  for _, arg in ipairs(final_args) do
    argv[#argv + 1] = arg
  end

  local code, stdout, stderr = exec(argv)
  result.code = code
  result.stdout = stdout
  result.stderr = util.trim(stderr)

  if code == 0 then
    result.ok = true
    if opts.json then
      local decoded, err = util.decode_json(result.stdout)
      if decoded ~= nil then
        result.json = decoded
      else
        result.json_error = err
      end
    end
    return result
  end

  if result.stderr == "" then
    result.stderr = util.trim(result.stdout)
  end
  if opts.notify ~= false then
    util.error(M.status_message(code, result.stderr))
  end
  return result
end

function M.require_rex(opts)
  opts = opts or {}
  local reason = M.unavailable_reason()
  if reason then
    if opts.notify ~= false then
      util.warn(reason)
    end
    return false, reason
  end
  return true
end

return M
