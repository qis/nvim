-- Summary overflow is italic; body overflow after 72 columns is not.
vim.cmd([[syntax match gitcommitBodyOverflow "\%>1l^[^#].\{71}\zs.\+" containedin=gitcommitBlank]])
vim.api.nvim_set_hl(0, "gitcommitOverflow", { fg = "#f7768e", italic = true })
vim.api.nvim_set_hl(0, "gitcommitBodyOverflow", { fg = "#f7768e" })
