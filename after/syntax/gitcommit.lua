-- The runtime syntax leaves gitcommitOverflow unlinked, so give it the diagnostic red.
-- Body overflow needs its own match; gitcommitBlank would colour the whole line.
vim.cmd([[syntax match gitcommitOverflowBody "\%>1l^[^#].\{71}\zs.\+" containedin=gitcommitBlank]])
vim.api.nvim_set_hl(0, "gitcommitOverflow", { link = "DiagnosticError" })
vim.api.nvim_set_hl(0, "gitcommitOverflowBody", { link = "DiagnosticError" })
