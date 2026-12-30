-- Install missing plugins, parsers and lua-language-server. `:Sync!` also updates plugins.
local plugins = {
  "folke/tokyonight.nvim",
  "folke/which-key.nvim",
  "nvim-tree/nvim-web-devicons",
  "ibhagwan/fzf-lua",
  "MunifTanjim/nui.nvim",
  "nvim-lua/plenary.nvim",
  "nvim-neo-tree/neo-tree.nvim",
  "lewis6991/gitsigns.nvim",
  "akinsho/git-conflict.nvim",
  "FabijanZulj/blame.nvim",
  "nvim-treesitter/nvim-treesitter",
  "hrsh7th/nvim-cmp",
  "hrsh7th/cmp-nvim-lsp",
  "Civitasv/cmake-tools.nvim",
  "stevearc/overseer.nvim",
  "mfussenegger/nvim-dap",
  "igorlfs/nvim-dap-view",
}

-- Only languages that treesitter actually highlights; comment injection stays off.
local parsers = {
  "lua",
  "cpp",
  "glsl",
  "bash",
  "make",
  "cmake",
  "json5",
  "markdown",
  "markdown_inline",
}

local data = vim.fn.stdpath("data")

local function run(command)
  local result = vim.system(command, { text = true }):wait()
  if result.code ~= 0 then
    vim.notify(table.concat(command, " ") .. "\n" .. (result.stderr or ""), vim.log.levels.ERROR)
  end
  return result.code == 0
end

-- Prebuilt LuaLS exists for Linux x64 only; elsewhere it must be on PATH.
local function lua_ls()
  local dir = data .. "/lua-language-server"
  local machine = vim.uv.os_uname()
  if vim.fn.executable("lua-language-server") == 1 or vim.uv.fs_stat(dir .. "/bin/lua-language-server")
    or machine.sysname ~= "Linux" or machine.machine ~= "x86_64" then
    return
  end
  vim.fn.mkdir(dir, "p")
  local archive = dir .. "/lua-language-server.tar.gz"
  local url = "https://github.com/LuaLS/lua-language-server/releases/download/3.19.2/"
    .. "lua-language-server-3.19.2-linux-x64.tar.gz"
  if run({ "curl", "-fsSL", "-o", archive, url }) then run({ "tar", "-xzf", archive, "-C", dir }) end
end

return function(update)
  for _, repo in ipairs(plugins) do
    local path = data .. "/site/pack/plugins/opt/" .. repo:match("[^/]+$")
    if not vim.uv.fs_stat(path) then
      print("Installing " .. repo)
      run({ "git", "clone", "--depth", "1", "https://github.com/" .. repo, path })
    elseif update then
      print("Updating " .. repo)
      run({ "git", "-C", path, "pull", "--ff-only" })
    end
  end
  vim.cmd.packadd("nvim-treesitter")
  local treesitter = require("nvim-treesitter")
  treesitter.install(parsers):wait(600000)
  if update then treesitter.update():wait(600000) end
  lua_ls()
end
