-- Language servers, diagnostics and completion.
local api, lsp = vim.api, vim.lsp
local map = vim.keymap.set
lsp.log.set_level("off")

vim.cmd.packadd("cmp-nvim-lsp")

-- The completion plugin supplies the extra capabilities clangd/lua_ls can use.
local capabilities = require("cmp_nvim_lsp").default_capabilities()

local servers = {
  clangd = {
    cmd = {
      "--log=error",
      "--background-index",
      "--background-index-priority=background",
      "--experimental-modules-support",
      "--header-insertion=never",
    },
    filetypes = { "c", "cpp" },
    root_markers = { ".git", "CMakeLists.txt", "compile_commands.json" },
  },
  lua_ls = {
    cmd = { vim.fn.executable("lua-language-server") == 1 and "lua-language-server"
      or vim.fn.stdpath("data") .. "/lua-language-server/bin/lua-language-server" },
    filetypes = { "lua" },
    root_markers = { ".git", "init.lua" },
    settings = { Lua = { diagnostics = { globals = { "vim" } }, telemetry = { enable = false } } },
  },
}

-- Diagnostics: colored underline and sign, text keeps its color.
local severities = {
  Error = { "#f7768e", "󰅚" }, Warn = { "#e0af68", "󰀪" }, Info = { "#7dcfff", "󰋽" }, Hint = { "#7dcfff", "󰌶" },
}
local signs = {}
api.nvim_set_hl(0, "DiagnosticUnnecessary", {})
for name, s in pairs(severities) do
  signs[vim.diagnostic.severity[name:upper()]] = s[2]
  api.nvim_set_hl(0, "DiagnosticSign" .. name, { fg = s[1] })
  api.nvim_set_hl(0, "DiagnosticUnderline" .. name, { sp = s[1], underline = true })
end
vim.diagnostic.config({ float = { border = "rounded", header = "" }, signs = { text = signs }, virtual_text = false })

local completion
local function complete()
  if completion then return end
  completion = true
  vim.cmd.packadd("nvim-cmp")
  local cmp = require("cmp")
  require("cmp_nvim_lsp").setup()
  local icons = {
    Text = "󰉿",
    Method = "󰊕",
    Function = "󰊕",
    Constructor = "󰒓",
    Field = "󰜢",
    Variable = "󰀫",
    Class = "󰠱",
    Interface = "󰿨",
    Module = "󰏗",
    Property = "󰜢",
    Unit = "󰑭",
    Value = "󰎠",
    Enum = "󰒻",
    Keyword = "󰌆",
    Snippet = "󰩫",
    Color = "󰏘",
    File = "󰈔",
    Reference = "󰈇",
    Folder = "󰉋",
    EnumMember = "󰒻",
    Constant = "󰏿",
    Struct = "󰠱",
    Event = "󰉁",
    Operator = "󰆕",
    TypeParameter = "󰉁",
  }
  cmp.setup({
    formatting = {
      fields = { "kind", "abbr", "menu" },
      format = function(_, item)
        item.kind, item.menu = icons[item.kind] or item.kind, ""
        return item
      end,
    },
    mapping = {
      ["<Up>"]   = cmp.mapping.select_prev_item(),
      ["<Down>"] = cmp.mapping.select_next_item(),
      ["<CR>"]   = cmp.mapping.confirm({ select = false }),
      ["<Tab>"]  = cmp.mapping.confirm({ select = true }),
      ["<C-e>"]  = cmp.mapping.abort(),
      ["<Esc>"]  = cmp.mapping.abort(),
    },
    window = {
      completion = cmp.config.window.bordered({ border = "rounded" }),
      documentation = cmp.config.window.bordered({ border = "rounded" }),
    },
    sources = { { name = "nvim_lsp" } },
    -- No completion popup while typing prose in a comment.
    enabled = function()
      return not require("cmp.config.context").in_treesitter_capture("comment")
    end,
  })
end

local function hover()
  local dap = package.loaded["dap"]
  if dap and dap.session() then return require("dap-view").hover() end
  lsp.buf.hover({ border = "rounded", max_width = 80 })
end

local function format()
  lsp.buf.format({ async = true })
end

-- Keys exist only while a server is attached; completion loads with the first one.
api.nvim_create_autocmd("LspAttach", {
  callback = function(args)
    vim.schedule(complete)
    local function key(lhs, rhs, desc, mode)
      map(mode or "n", lhs, rhs, { buffer = args.buf, desc = desc })
    end
    local function pick(lhs, picker, desc)
      key(lhs, function() require("find")[picker]() end, desc)
    end
    key("K", hover, "Hover")
    key("<Leader><Leader>", hover, "Hover")
    key("<Leader>r", lsp.buf.rename, "Rename Symbol")
    key("<Leader>f", function() lsp.buf.format({ async = true, range = {
      start = { vim.fn.line("."), 0 }, ["end"] = { vim.fn.line("."), vim.fn.col("$") - 1 } } })
    end, "Format line")
    key("<Leader>f", format, "Format selection", "x")
    key("<Leader>F", format, "Format buffer")
    key("<Leader>dd", vim.diagnostic.open_float, "Line")
    pick("<Leader>da", "diagnostics", "Buffer")
    pick("<Leader>dw", "workspace_diagnostics", "Workspace")
    pick("<Leader>sv", "symbols", "Symbols")
    pick("<Leader>sV", "workspace_symbols", "Workspace symbols")
    key("<F12>", lsp.buf.definition, "Definition")
    pick("<S-F12>", "references", "References")
  end,
})

local M = {}

function M.enable(name)
  local config = vim.tbl_extend("keep", { capabilities = capabilities }, servers[name])
  if name == "clangd" then
    config.cmd = vim.list_extend({ require("ace").path() .. "/bin/clangd" }, config.cmd)
  end
  if vim.fn.executable(config.cmd[1]) == 0 then
    return vim.notify(name .. ": " .. config.cmd[1] .. " not found (:Sync installs lua_ls)", vim.log.levels.WARN)
  end
  if name == "lua_ls" and lsp.document_color then lsp.document_color.enable(false) end
  lsp.config(name, config)
  lsp.enable(name)
end

-- Restart clangd so it rereads the compilation database.
function M.restart(name)
  lsp.enable(name, false)
  lsp.enable(name)
end

-- Call this before M.enable: the server config is copied once enabled.
function M.arg(name, arg)
  table.insert(servers[name].cmd, arg)
end

return M
