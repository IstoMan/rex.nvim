local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.runtimepath:prepend(root)
vim.opt.shadafile = "NONE"
vim.opt.swapfile = false
vim.g.rex_nvim_no_setup = true
vim.cmd("runtime plugin/rex.lua")
require("rex").setup({
  notify = true,
  cwd = "current",
})
