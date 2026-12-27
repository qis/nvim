require("plugins.search")

local colors = { Error = "#f7768e", Warn = "#e0af68", Info = "#7dcfff", Hint = "#7dcfff" }
local underline = {}
for name, color in pairs(colors) do
  underline[vim.diagnostic.severity[name:upper()]] = { sp = color }
end

vim.diagnostic.config({
  float = {
    border = "rounded",
    header = "",
  },
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = "󰅚",
      [vim.diagnostic.severity.WARN]  = "󰀪",
      [vim.diagnostic.severity.INFO]  = "󰋽",
      [vim.diagnostic.severity.HINT]  = "󰌶",
    },
  },
  virtual_text = false,
  underline = underline,
})

-- Disable diagnostic text foreground (keep underline + signs)
vim.api.nvim_create_augroup("ClearDiagnosticFG", { clear = true })
vim.api.nvim_create_autocmd({ "ColorScheme", "LspAttach" }, {
  group = "ClearDiagnosticFG",
  callback = vim.schedule_wrap(function()
    vim.api.nvim_set_hl(0, "DiagnosticUnnecessary", { fg = "NONE" })
    for name, color in pairs(colors) do
      vim.api.nvim_set_hl(0, "Diagnostic" .. name, { fg = "NONE" })
      vim.api.nvim_set_hl(0, "DiagnosticSign" .. name, { fg = color })
      vim.fn.sign_define("DiagnosticSign" .. name, { texthl = "DiagnosticSign" .. name, priority = 2 })
    end
  end),
})

-- LSP keymaps
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(args)
    vim.keymap.set("n", "<Leader><Leader>", function()
      vim.lsp.buf.hover({ border = "rounded", max_width = 100 })
    end, { buffer = args.buf })
    vim.keymap.set("n", "K", function()
      vim.lsp.buf.hover({ border = "rounded", max_width = 100 })
    end, { buffer = args.buf, desc = "Hover" })
    vim.keymap.set("n", "<Leader>r", vim.lsp.buf.rename, { buffer = args.buf })
    -- Format
    vim.keymap.set("n", "<Leader>ff", function()
      vim.cmd("normal! V")
      vim.lsp.buf.format({ async = true })
      vim.api.nvim_input("<Esc>")
    end, { buffer = args.buf })
    vim.keymap.set("v", "<Leader>ff", function()
      vim.lsp.buf.format({ async = true })
    end, { buffer = args.buf })
    vim.keymap.set("n", "<Leader>fa", function()
      vim.lsp.buf.format({ async = true })
    end, { buffer = args.buf })
  end,
})

-- CMP
pcall(vim.cmd.packadd, "nvim-cmp")
pcall(vim.cmd.packadd, "cmp-nvim-lsp")

require("cmp_nvim_lsp").setup()

local cmp = require("cmp")
cmp.setup({
  formatting = {
    fields = { "kind", "abbr", "menu" },
    format = function(_, item)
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
      item.kind = icons[item.kind] or item.kind
      item.menu = ""
      return item
    end,
  },
  mapping = {
    ["<Up>"] = cmp.mapping.select_prev_item(),
    ["<Down>"] = cmp.mapping.select_next_item(),
    ["<CR>"] = cmp.mapping.confirm({ select = false }),
    ["<Tab>"] = cmp.mapping.confirm({ select = true }),
    ["<C-e>"] = cmp.mapping.abort(),
    ["<Esc>"] = cmp.mapping.abort(),
  },
  window = {
    completion = cmp.config.window.bordered({
      border = "rounded",
    }),
    documentation = cmp.config.window.bordered({
      border = "rounded",
    }),
  },
  sources = { { name = "nvim_lsp" } },
  enabled = function()
    local node = vim.treesitter.get_node()
    if node then
      while node do
        if node:type() == "comment" then
          return false
        end
        node = node:parent()
      end
    end
    local context = require("cmp.config.context")
    return not context.in_treesitter_capture("comment")
        and not context.in_syntax_group("Comment")
  end,
})
