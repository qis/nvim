-- C++
vim.lsp.config["clangd"] = {
  cmd = { ace .. "/bin/clangd", "--background-index", "--experimental-modules-support", "--header-insertion=never" },
  filetypes = { "c", "cpp", "ccm", "cxx", "h", "hpp", "hxx" },
  root_markers = { ".git", "CMakeLists.txt", "compile_commands.json" },
  capabilities = require("cmp_nvim_lsp").default_capabilities(),
}
vim.lsp.enable("clangd")
