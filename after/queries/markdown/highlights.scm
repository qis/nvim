;; extends

; GitHub hides HTML comments; show them as comments.
((html_block) @comment
  (#lua-match? @comment "^<!%-%-")
  (#set! priority 110))
