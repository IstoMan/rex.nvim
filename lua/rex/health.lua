local cli = require("rex.cli")
local config = require("rex.config")

local M = {}

local function report_start(msg)
  if vim.health and vim.health.start then
    vim.health.start(msg)
  else
    vim.health.report_start(msg)
  end
end

local function report_ok(msg)
  if vim.health and vim.health.ok then
    vim.health.ok(msg)
  else
    vim.health.report_ok(msg)
  end
end

local function report_warn(msg)
  if vim.health and vim.health.warn then
    vim.health.warn(msg)
  else
    vim.health.report_warn(msg)
  end
end

local function report_error(msg)
  if vim.health and vim.health.error then
    vim.health.error(msg)
  else
    vim.health.report_error(msg)
  end
end

local function report_info(msg)
  if vim.health and vim.health.info then
    vim.health.info(msg)
  elseif vim.health.report_info then
    vim.health.report_info(msg)
  end
end

function M.check()
  report_start("rex.nvim")

  if vim.fn.has("nvim-0.9") == 1 then
    report_ok("Neovim >= 0.9")
  else
    report_error("Neovim >= 0.9 is required")
  end

  local cfg = config.get()
  report_info("rex command: " .. tostring(cfg.rex_cmd))

  if cli.executable() then
    report_ok("`" .. cli.rex_cmd() .. "` is executable")
  else
    report_warn("`" .. cli.rex_cmd() .. "` was not found on PATH. Neovim split navigation still works.")
  end

  local vars = { "REX_SESSION", "REX_BLOCK", "REX_SERVER", "REX_CLIENT" }
  for _, name in ipairs(vars) do
    local value = vim.env[name]
    if value and value ~= "" then
      report_ok(name .. "=" .. value)
    else
      report_info(name .. " is unset")
    end
  end

  if cli.inside() then
    report_ok("Running inside a Rex terminal")
  else
    report_warn("Not running inside Rex. Navigation stays inside Neovim; Rex commands notify and return.")
  end

  if cli.inside() and cli.executable() then
    -- `rex session inspect [SESSION]` does not take `-s`; it resolves the
    -- session automatically from REX_BLOCK / REX_SESSION.
    local result = cli.run({ "session", "inspect" }, {
      json = true,
      notify = false,
      require_rex = false,
      session = false,
    })
    if result.ok then
      report_ok("Rex server is reachable (`rex session inspect --json`)")
    elseif result.code == cli.EXIT.UNREACHABLE then
      report_error("Rex server could not be reached (exit 4)")
    elseif result.code == cli.EXIT.NOT_FOUND then
      report_warn("Rex session target was not found or was ambiguous (exit 3)")
    else
      report_warn("Could not inspect the current Rex session: " .. cli.status_message(result.code, result.stderr))
    end
  end
end

return M
