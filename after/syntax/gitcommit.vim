" Summary overflow is italic red; body line overflow after 72 columns is not italic.
highlight gitcommitOverflow guifg=#f7768e gui=italic
syntax match gitcommitBodyOverflow "\%>1l^[^#].\{71}\zs.\+" containedin=gitcommitBlank
highlight gitcommitBodyOverflow guifg=#f7768e
