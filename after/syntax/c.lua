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
  syntax cluster cCommentGroup add=CommentTodo,CommentNote,CommentWarning,CommentError,CommentCode,CommentOverflow
]])

for name, value in pairs({
  CommentTodo = { link = "DiagnosticWarn" },
  CommentNote = { link = "DiagnosticOk" },
  CommentWarning = { fg = "#ff9e64" },
  CommentError = { link = "DiagnosticError" },
  CommentCode = { fg = "#7aa2f7" },
  CommentCodeDelimiter = { link = "Comment" },
  CommentOverflow = { fg = "#f7768e" },
}) do
  value.default = true
  vim.api.nvim_set_hl(0, name, value)
end
