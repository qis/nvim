-- Comment tags, inline `code` and `///` overflow for the regex highlighter.
vim.cmd([[
  silent! syntax clear cTodo
  syntax keyword CommentTodo contained TODO PERF OPTIMIZE
  syntax keyword CommentNote contained NOTE
  syntax keyword CommentWarning contained HACK WARN WARNING
  syntax keyword CommentError contained BUG XXX FIXME

  " A region, so text after the closing backtick stays a comment.
  " An unclosed one runs to the end of the line or comment.
  syntax region CommentCode matchgroup=CommentCodeDelimiter start="`" end="`" end="\ze\*\/" end="$" contained oneline

  " Everything past 80 columns, counted from the `///` marker.
  " \%>80v rejects most positions before the costlier lookbehind runs.
  syntax match CommentOverflow contained containedin=CommentCode "\%>80v\%(\/\/\/.\{77}\)\@320<=.\+"

  " Markdown inline markup clangd understands. Longer spans are defined later,
  " so they win over the single-character ones at the same start position.
  syntax match CommentItalic contained "_[^_]*_"
  syntax match CommentItalic contained "\*[^*]*\*"

  " An unescaped ~ means the previous substitute string in a Vim regex.
  syntax match CommentStrike contained "\~\~[^~]*\~\~"
  syntax match CommentStrong contained "\*\*[^*]*\*\*"
  syntax match CommentStrongItalic contained "\*\*\*[^*]*\*\*\*"
  syntax cluster cCommentGroup add=CommentTodo,CommentNote,CommentWarning,CommentError,CommentCode,CommentOverflow,CommentItalic,CommentStrike,CommentStrong,CommentStrongItalic
]])

-- Explicit foregrounds: Normal is transparent, and bold alone only brightens.
for name, value in pairs({
  CommentOverflow = { link = "DiagnosticError" },
  CommentError = { link = "DiagnosticError" },
  CommentWarning = { fg = "#ff9e64" },
  CommentTodo = { link = "DiagnosticWarn" },
  CommentNote = { link = "DiagnosticOk" },
  CommentCode = { fg = "#7aa2f7" },
  CommentCodeDelimiter = { link = "Comment" },
  CommentItalic = { fg = "#6e78a4", italic = true },
  CommentStrong = { fg = "#6e78a4", bold = true },
  CommentStrongItalic = { fg = "#6e78a4", bold = true, italic = true },
  CommentStrike = { fg = "#42496a", strikethrough = true },
}) do
  value.default = true
  vim.api.nvim_set_hl(0, name, value)
end
