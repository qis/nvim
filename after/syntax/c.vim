" Distinct TODO-style tags for the regex syntax path (C++ without treesitter).
" Colours mirror which-key's icon palette (green/yellow/orange/red).
silent! syntax clear cTodo
syntax keyword CommentTodo contained TODO PERF OPTIMIZE
syntax keyword CommentNote contained NOTE
syntax keyword CommentWarning contained HACK WARN WARNING
syntax keyword CommentError contained BUG XXX FIXME
silent! syntax cluster cCommentGroup add=CommentTodo,CommentNote,CommentWarning,CommentError
highlight default link CommentTodo DiagnosticWarn
highlight default link CommentNote DiagnosticOk
highlight CommentWarning guifg=#ff9e64
highlight default link CommentError DiagnosticError
" Inline `code` inside comments: backticks grey, content like markdown inline code.
syntax match CommentCodeDelimiter contained "`"
syntax match CommentCode contained "`\@<=[^`]*"
silent! syntax cluster cCommentGroup add=CommentCode,CommentCodeDelimiter
highlight CommentCode guifg=#7aa2f7
highlight default link CommentCodeDelimiter Comment
" Doc comments overflow 80 columns after their `///` marker.
syntax match CommentOverflow contained "\/\/\/.\{77}\zs.*"
syntax cluster cCommentGroup add=CommentOverflow
highlight CommentOverflow guifg=#f7768e
