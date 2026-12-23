if vim.g.loaded_rex_nvim == 1 then
  return
end
vim.g.loaded_rex_nvim = 1 -- luacheck: ignore

if vim.fn.has("nvim-0.9") ~= 1 then
  vim.notify("rex.nvim requires Neovim >= 0.9", vim.log.levels.ERROR, { title = "rex.nvim" })
  return
end

require("rex.commands").register()

if vim.g.rex_nvim_no_setup ~= true then
  require("rex").setup()
end
