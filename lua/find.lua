-- Fuzzy pickers, loaded on first use.
vim.cmd.packadd("fzf-lua")
local api, fn = vim.api, vim.fn
local fzf = require("fzf-lua")

-- Picker and preview are two floats; join their borders into a single line.
local joints = {
  right = { fzf = { [3] = "─", [4] = "", [5] = "─" }, prev = { [1] = "┬", [7] = "┴" } },
  left  = { fzf = { [1] = "─", [8] = "", [7] = "─" }, prev = { [3] = "┬", [5] = "┴" } },
  down  = { fzf = { [5] = "─", [6] = "", [7] = "─" }, prev = { [1] = "├", [3] = "┤" } },
  up    = { fzf = { [1] = "─", [2] = "", [3] = "─" }, prev = { [7] = "├", [5] = "┤" } },
}

local function border(_, win)
  local chars = { "╭", "─", "╮", "│", "╯", "─", "╰", "│" }
  local edges = (win.nwin or 1) > 1 and joints[win.layout]
  for i, char in pairs(edges and edges[win.name] or {}) do
    chars[i] = char
  end
  return chars
end

-- Register before setup(), which would otherwise register its own.
-- Put the cursor on the active entry when choosing a CMake preset or configuration.
fzf.register_ui_select(function(opts, items)
  local cmake = package.loaded.cmake
  if type(cmake) ~= "table" then return {} end
  local result = {}
  -- cmake-tools' selectors: a small popup, not the full picker.
  if opts.prompt and opts.prompt:match("^Select ") then
    result.winopts = { width = 0.45, height = 0.35 }
  end
  local current = opts.prompt == "Select cmake configure presets" and cmake.preset
    or opts.prompt == "Select build configuration" and cmake.config
  local index = current and fn.index(items, current) + 1
  if index and index > 1 then result.keymap = { fzf = { load = "pos(" .. index .. ")" } } end
  return result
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
  winopts = {
    border = border,
    cursorline = false,
    width = 0.9,
    height = 0.9,
    backdrop = 100,
    preview = {
      border = border,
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
  files = { previewer = "builtin" },
  grep = { previewer = "builtin" },
  git = { files = { previewer = "builtin" } },
})

-- Files preview beside the list; diffs and history below it.
local right = { winopts = { preview = { layout = "horizontal" } } }
local down = { winopts = { preview = { layout = "vertical", vertical = "down:70%" } } }

local function with(picker, opts, extra)
  return function() fzf[picker](vim.tbl_deep_extend("force", {}, opts, extra or {})) end
end

local M = {}

function M.files()
  if package.loaded.git.root then fzf.git_files(right) else fzf.files(right) end
end

M.all_files = with("files", right, { no_ignore = true })
M.lines = with("lgrep_curbuf", {})
M.grep = with("live_grep", {})
M.symbols = with("lsp_document_symbols", {})
M.workspace_symbols = with("lsp_live_workspace_symbols", {})
M.references = with("lsp_references", {})
M.diagnostics = with("diagnostics_document", {})
M.workspace_diagnostics = with("diagnostics_workspace", {})
M.breakpoints = with("dap_breakpoints", {})

function M.buffer_breakpoints()
  local buf = api.nvim_get_current_buf()
  local lines = vim.tbl_map(function(bp) return bp.line end, require("dap.breakpoints").get(buf)[buf] or {})
  if #lines == 0 then return vim.notify("No breakpoints in this buffer") end
  vim.ui.select(lines, {
    prompt = "Breakpoints",
    format_item = function(line) return line .. ": " .. vim.trim(fn.getline(line)) end,
  }, function(line)
    if line then api.nvim_win_set_cursor(0, { line, 0 }) end
  end)
end

M.diff = with("git_diff", right)
M.diff_staged = with("git_diff", right, {
  cmd = "git --no-pager diff --color=always --name-only --cached",
  preview = "git diff --color=always --cached {file}",
})

M.conflicts = with("git_diff", down, {
  cmd = "git --no-pager diff --color=always --name-only --diff-filter=U",
  prompt = "Merge ❯ ",
})

M.buffer_commits = with("git_bcommits", down)
M.commits = with("git_commits", down)
M.status = with("git_status", right)
M.stash = with("git_stash", down)
M.tags = with("git_tags", down)

-- Pick a commit, then diff it against the working tree.
function M.compare()
  fzf.git_commits({
    prompt = "Commit ❯ ",
    actions = {
      enter = function(selected)
        local hash = selected[1] and require("fzf-lua.utils").strip_ansi_coloring(selected[1]):match("^%S+")
        if hash then fzf.git_diff(vim.tbl_extend("force", { ref = hash }, right)) end
      end,
    },
  })
end

-- blame.nvim is only wanted for this command, so it is loaded on first use.
local blame
function M.blame()
  if not blame then
    vim.cmd.packadd("blame.nvim")
    blame = require("blame")
    blame.setup({})
  end
  vim.cmd("BlameToggle window")
end

return M
