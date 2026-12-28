-- C++
local clangd = {
  ace .. "/bin/clangd",
  "--background-index",
  "--background-index-priority=background",
  "--experimental-modules-support",
  "--header-insertion=never",
}
if _G.cmake_compile_commands then
  clangd[#clangd + 1] = "--compile-commands-dir=" .. _G.cmake_compile_commands
end

vim.lsp.config["clangd"] = {
  cmd = clangd,
  filetypes = { "c", "cpp", "ccm", "cxx", "h", "hpp", "hxx" },
  root_markers = { ".git", "CMakeLists.txt", "compile_commands.json" },
  capabilities = require("cmp_nvim_lsp").default_capabilities(),
}
-- In a CMake project clangd must not start before plugins.cmake has chosen the
-- build configuration (it would read the raw multi-config database), so leave
-- enabling to that module; elsewhere start it here.
if _G.cmake or vim.fn.filereadable(vim.uv.cwd() .. "/CMakeLists.txt") == 0 then
  vim.lsp.enable("clangd")
end
