-- Fuzzy Search
vim.cmd.packadd("fzf-lua")

local fzf = require("fzf-lua")

-- Open the picker with the cursor on the current entry of the two prompts
-- whose entries are states (cmake preset, build configuration), keeping the
-- list order untouched.
fzf.register_ui_select(function(ui_opts, items)
  local current = ui_opts.prompt == "Select cmake configure presets" and _G.cmake_preset_name
    or ui_opts.prompt == "Select build configuration" and _G.cmake_config
  local index = current and vim.fn.index(items, current) + 1
  if index and index > 1 then
    return { keymap = { fzf = { load = "pos(" .. index .. ")" } } }
  end
  return {}
end)

fzf.setup({
  "fzf-native",
  fzf_colors = {
    ["bg"]         = "-1",
    ["bg+"]        = "#3b4261",
    ["fg+"]        = "#c0caf5",
    ["gutter"]     = "-1",
    ["preview-bg"] = "-1",
    ["hl"]         = "#7aa2f7",
    ["hl+"]        = "#7aa2f7",
  },
  fzf_opts = {
    ["--no-unicode"] = false,
  },
  winopts = {
    winblend = 100,
    border = "rounded",
    cursorline = false,
    width = 0.9,
    height = 0.9,
    preview = {
      default = "builtin",
    },
  },
  hls = {
    normal = "NormalFloat",
    border = "FloatBorder",
    preview_normal = "NormalFloat",
    preview_border = "FloatBorder",
  },
  files = {
    previewer = "builtin",
  },
  grep = {
    previewer = "builtin",
  },
  git = {
    files = {
      previewer = "builtin",
    },
  },
})

for _, name in ipairs({
  "FzfLuaNormal", "FzfLuaBorder", "FzfLuaTitle", "FzfLuaBackdrop", "FzfLuaPreviewNormal",
  "FzfLuaPreviewBorder", "FzfLuaPreviewTitle", "FzfLuaCursorLine", "FzfLuaCursorLineNr",
}) do
  vim.api.nvim_set_hl(0, name, { bg = "none" })
end
vim.api.nvim_set_hl(0, "FzfLuaCursor", { bg = "none", fg = "none" })

local M = {
  buffers = fzf.buffers,
  dap_breakpoints = fzf.dap_breakpoints,
  diagnostics_document = fzf.diagnostics_document,
  diagnostics_workspace = fzf.diagnostics_workspace,
  files = fzf.files,
  git_bcommits = fzf.git_bcommits,
  git_commits = fzf.git_commits,
  lgrep_curbuf = fzf.lgrep_curbuf,
  live_grep = fzf.live_grep,
  lsp_document_symbols = fzf.lsp_document_symbols,
  files_git = function() fzf.git_files({ cmd = "git ls-files --exclude-standard --others --cached" }) end,
  lsp_live_workspace_symbols = function()
    fzf.lsp_live_workspace_symbols({ winopts = { preview = { layout = "vertical" } } })
  end,
}

return M
