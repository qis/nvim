;; extends

([(line_comment)
  (bracket_comment_content)
] @comment.todo
  (#comment_tag? @comment.todo "TODO" "PERF" "OPTIMIZE")
  (#comment_tag! @comment.todo "TODO" "PERF" "OPTIMIZE")
  (#set! priority 110))

([(line_comment)
  (bracket_comment_content)
] @comment.note
  (#comment_tag? @comment.note "NOTE")
  (#comment_tag! @comment.note "NOTE")
  (#set! priority 110))

([(line_comment)
  (bracket_comment_content)
] @comment.warning
  (#comment_tag? @comment.warning "HACK" "WARN" "WARNING")
  (#comment_tag! @comment.warning "HACK" "WARN" "WARNING")
  (#set! priority 110))

([(line_comment)
  (bracket_comment_content)
] @comment.error
  (#comment_tag? @comment.error "BUG" "XXX" "FIXME")
  (#comment_tag! @comment.error "BUG" "XXX" "FIXME")
  (#set! priority 110))
