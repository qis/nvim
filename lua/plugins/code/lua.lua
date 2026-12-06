-- Lua
local function initialize()
  if vim.fn.executable("lua-language-server") == 1 then
    return "lua-language-server"
  end

  local dir = vim.fs.joinpath(vim.fn.stdpath("data"), "lua-language-server")
  local bin = vim.fs.joinpath(dir, "bin", "lua-language-server")
  if vim.fn.filereadable(bin) == 1 then
    return bin
  end

  if vim.fn.has("linux") == 0 or vim.uv.os_uname().machine ~= "x86_64" then
    return nil
  end

  local url = "https://github.com/LuaLS/lua-language-server"
      .. "/releases/download/3.19.2/lua-language-server-3.19.2-linux-x64.tar.gz"
  local tgz = vim.fs.joinpath(dir, "lua-language-server.tar.gz")

  if vim.fn.filereadable(tgz) ~= 1 then
    vim.notify("Downloading lua-language-server ...", vim.log.levels.INFO)
    vim.fn.mkdir(dir, "p")
    vim.fn.system({ "curl", "-fsSL", "-o", tgz, url })
    if vim.v.shell_error ~= 0 then
      vim.notify("Could not download lua-language-server.", vim.log.levels.ERROR)
      return nil
    end
  end

  vim.notify("Extracting lua-language-server ...", vim.log.levels.INFO)
  vim.fn.system({ "tar", "-xzf", tgz, "-C", dir })
  if vim.v.shell_error ~= 0 then
    vim.notify("Could not extract lua-language-server.", vim.log.levels.ERROR)
    return nil
  end
  return bin
end

local bin = initialize()
if bin == nil then
  return
end

vim.lsp.config["lua_ls"] = {
  cmd = { bin },
  filetypes = { "lua" },
  root_markers = { ".git", "init.lua" },
  capabilities = require("cmp_nvim_lsp").default_capabilities(),
  settings = {
    Lua = {
      diagnostics = { globals = { "vim" } },
      telemetry = { enable = false },
    },
  },
}
vim.lsp.document_color.enable(false)
vim.lsp.enable("lua_ls")
