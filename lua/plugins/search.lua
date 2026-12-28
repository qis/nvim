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

-- The builtin previewer is a second float, so both windows draw a frame. Remove
-- the shared edge on the picker's side and straighten the corners around it,
-- leaving a single line between the two and no stray ┬/┴ joints.
local rounded = { "╭", "─", "╮", "│", "╯", "─", "╰", "│" }

local function frame_border(_, win)
  local border = vim.deepcopy(rounded)
  if win.name ~= "fzf" and win.name ~= "prev" or not win.nwin or win.nwin == 1 then
    return border
  end
  local layout = win.layout
  if layout == "right" then
    if win.name == "fzf" then
      border[3], border[4], border[5] = "─", "", "─"
    else
      border[1], border[7] = "┬", "┴"
    end
  elseif layout == "left" then
    if win.name == "fzf" then
      border[1], border[8], border[7] = "─", "", "─"
    else
      border[3], border[5] = "┬", "┴"
    end
  elseif layout == "down" then
    if win.name == "fzf" then
      border[5], border[6], border[7] = "─", "", "─"
    else
      border[1], border[3] = "├", "┤"
    end
  elseif layout == "up" then
    if win.name == "fzf" then
      border[1], border[2], border[3] = "─", "", "─"
    else
      border[7], border[5] = "├", "┤"
    end
  end
  return border
end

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
    border = frame_border,
    cursorline = false,
    width = 0.9,
    height = 0.9,
    preview = {
      border = frame_border,
      default = "builtin",
      horizontal = "right:75%",
      layout = "vertical",
      vertical = "down:40%",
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

local preview_right = { winopts = { preview = { layout = "horizontal" } } }
local preview_down_70 = { winopts = { preview = { layout = "vertical", vertical = "down:70%" } } }

-- Pick a commit from the history, then diff it against another commit or the
-- working tree.
local function pick_commit(prompt, on_pick)
  fzf.git_commits({
    prompt = prompt .. " ❯ ",
    actions = {
      ["enter"] = {
        fn = function(selected)
          local line = selected and selected[1]
          if not line then return end
          local hash = require("fzf-lua.utils").strip_ansi_coloring(line):match("^%S+")
          if hash then on_pick(hash) end
        end,
      },
    },
  })
end

local function diff_range(ref1, ref)
  fzf.git_diff(vim.tbl_deep_extend("force", preview_right, { ref1 = ref1, ref = ref }))
end

local M = {
  dap_breakpoints = fzf.dap_breakpoints,
  dap_breakpoints_buffer = function()
    local ok, breakpoints = pcall(require, "dap.breakpoints")
    if not ok then return end
    local buf = vim.api.nvim_get_current_buf()
    local entries = breakpoints.get(buf) or {}
    local items, lookup = {}, {}
    for _, bp in ipairs(entries[buf] or {}) do
      local text = ("%d: %s"):format(bp.line, (vim.api.nvim_buf_get_lines(buf, bp.line - 1, bp.line, false)[1] or ""):gsub("^%s+", ""))
      items[#items + 1] = text
      lookup[text] = bp.line
    end
    if #items == 0 then
      vim.notify("No breakpoints in this buffer", vim.log.levels.INFO)
      return
    end
    vim.ui.select(items, { prompt = "Breakpoints" }, function(choice)
      if choice then vim.api.nvim_win_set_cursor(0, { lookup[choice], 0 }) end
    end)
  end,
  diagnostics_document = fzf.diagnostics_document,
  diagnostics_workspace = fzf.diagnostics_workspace,
  files = function() fzf.files({ no_ignore = true, winopts = { preview = { layout = "horizontal" } } }) end,
  files_git = function() fzf.git_files(preview_right) end,
  git_blame = function()
    if not _G.blame_loaded then
      vim.cmd.packadd("blame.nvim")
      require("blame").setup({})
      _G.blame_loaded = true
    end
    vim.cmd("BlameToggle window")
  end,
  git_conflicts = function()
    fzf.git_diff(vim.tbl_deep_extend("force", preview_down_70, {
      cmd = "git --no-pager diff --color=always --name-only --diff-filter=U",
      prompt = "Merge ❯ ",
    }))
  end,
  git_bcommits = function() fzf.git_bcommits(preview_down_70) end,
  git_commits = function() fzf.git_commits(preview_down_70) end,
  git_diff = function() fzf.git_diff(preview_right) end,
  git_diff_staged = function()
    fzf.git_diff({
      cmd = "git --no-pager diff --color=always --name-only --cached",
      preview = "git diff --color=always --cached {file}",
      winopts = { preview = { layout = "horizontal" } },
    })
  end,
  git_stash = function() fzf.git_stash(preview_down_70) end,
  git_status = function() fzf.git_status(preview_right) end,
  git_range_current = function() pick_commit("Commit", function(ref) diff_range(nil, ref) end) end,
  git_tags = function() fzf.git_tags(preview_down_70) end,
  lgrep_curbuf = fzf.lgrep_curbuf,
  live_grep = fzf.live_grep,
  lsp_document_symbols = fzf.lsp_document_symbols,
  lsp_live_workspace_symbols = fzf.lsp_live_workspace_symbols,
}

return M
