-- Ace
_G.ace = os.getenv("ACE") or "/opt/ace"
vim.env.PATH = ace .. "/bin:" .. vim.env.PATH

-- Options
vim.opt.autochdir = false
vim.opt.autoread = true
vim.opt.breakindent = true
vim.opt.clipboard = "unnamedplus"
vim.opt.fillchars = { eob = " " }
vim.opt.linebreak = true
vim.opt.mouse = "nvi"
vim.opt.number = true
vim.opt.pumblend = 0
vim.opt.scrolloff = 3
vim.opt.showmode = false
vim.opt.signcolumn = "yes:1"
vim.opt.splitbelow = true
vim.opt.splitkeep = "screen"
vim.opt.splitright = true
vim.opt.swapfile = false
vim.opt.undofile = true
vim.opt.updatetime = 300
vim.opt.winblend = 0
vim.opt.wrap = true

vim.lsp.log.set_level("off")

vim.opt.fileencoding = "utf-8"
vim.opt.fileformats = "unix,dos"
vim.opt.ignorecase = true
vim.opt.smartcase = true

vim.opt.expandtab = true
vim.opt.shiftwidth = 2
vim.opt.softtabstop = 2
vim.opt.tabstop = 8

-- Restore View
vim.opt.viewoptions = "cursor,folds,slash,unix"
vim.api.nvim_create_autocmd("BufWinLeave", {
  pattern = "*.*",
  command = "mkview",
})
vim.api.nvim_create_autocmd("BufWinEnter", {
  pattern = "*.*",
  command = "silent! loadview",
})

-- Plugins
require("plugins.core")

-- Startup
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1
vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    if vim.fn.filereadable(vim.uv.cwd() .. "/CMakeLists.txt") == 1 then
      vim.defer_fn(function() require("plugins.cmake") end, 0)
    end
    local tree_dir = nil
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      local name = vim.api.nvim_buf_get_name(buf)
      if name ~= "" and vim.fn.isdirectory(name) == 1 then
        if tree_dir == nil then
          tree_dir = vim.fn.fnamemodify(name, ":p"):gsub("/$", "")
        end
        vim.api.nvim_buf_delete(buf, { force = true })
      end
    end
    for i = vim.fn.argc() - 1, 0, -1 do
      if vim.fn.isdirectory(vim.fn.argv(i)) == 1 then
        pcall(vim.cmd, i .. "argdelete")
      end
    end
    if tree_dir then
      require("plugins.files").open(tree_dir)
    end
  end,
})

vim.keymap.set("n", "<Leader>e", function()
  local buf = vim.fn.expand("%:p")
  local path = (buf ~= "" and vim.fn.filereadable(buf) == 1) and buf or vim.uv.cwd()
  require("plugins.files").open(path)
end)

-- Code
vim.api.nvim_create_autocmd("FileType", {
  once = true,
  pattern = { "lua" },
  callback = function()
    vim.defer_fn(function()
      require("plugins.code")
      require("plugins.code.lua")
    end, 0)
  end,
})

vim.api.nvim_create_autocmd("FileType", {
  once = true,
  pattern = { "c", "cpp" },
  callback = function()
    vim.defer_fn(function()
      require("plugins.code")
      require("plugins.code.cpp")
    end, 0)
  end,
})

-- Keymaps
for _, map in ipairs({
  { "<A-Left>", "BufferLineCyclePrev" },
  { "<A-Right>", "BufferLineCycleNext" },
  { "<A-Up>", "BufferLineMovePrev" },
  { "<A-Down>", "BufferLineMoveNext" },
}) do
  vim.keymap.set("n", map[1], "<cmd>" .. map[2] .. "<CR>")
  vim.keymap.set("i", map[1], "<C-o><cmd>" .. map[2] .. "<CR>")
end

vim.keymap.set("n", "U", "<C-r>")
vim.keymap.set("n", "<Insert>", '"*p')

vim.keymap.set({ "n", "i", "v" }, "<Home>", function()
  local cursor = vim.api.nvim_win_get_cursor(0)
  local indent = vim.fn.indent(cursor[1])
  cursor[2] = cursor[2] <= indent and 0 or indent
  vim.api.nvim_win_set_cursor(0, cursor)
end)

vim.keymap.set("i", "<Insert>", function()
  local content = vim.fn.getreg("*")
  if #content > 0 then
    vim.api.nvim_paste(content, false, -1)
  end
end)

vim.keymap.set("i", "<A-d>", "<C-o>dw")

local function delete_word(forward)
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local text = vim.api.nvim_get_current_line()
  local from, to
  if forward then
    local start = text:find("[%w_]", col + 1)
    if start then
      from, to = col, select(2, text:find("[%w_]+", start))
    elseif col < #text then
      from, to = col, select(2, text:find("[^%w_]+", col + 1))
    else
      return
    end
  else
    if col == 0 then return end
    local head = text:sub(1, col)
    local word = head:gsub("[^%w_]+$", "")
    local start = word:find("[%w_]+$")
    if start then
      from, to = start - 1, col
    else
      local separator = head:find("[^%w_]+$")
      if not separator then return end
      from, to = separator - 1, col
    end
  end
  vim.api.nvim_buf_set_text(0, row - 1, from, row - 1, to, {})
  vim.api.nvim_win_set_cursor(0, { row, from })
end

vim.keymap.set("i", "<C-Del>", function() delete_word(true) end)
vim.keymap.set("i", "<C-Backspace>", function() delete_word(false) end)
vim.keymap.set("n", "<C-l>", "<cmd>nohlsearch<CR>")
vim.keymap.set("i", "<C-l>", "<C-o><cmd>nohlsearch<CR>")
vim.keymap.set({ "n", "v" }, "<C-Up>", "<C-y>")
vim.keymap.set({ "n", "v" }, "<C-Down>", "<C-e>")
vim.keymap.set("i", "<C-Up>", "<C-o><C-y>")
vim.keymap.set("i", "<C-Down>", "<C-o><C-e>")
vim.keymap.set("n", "<S-Up>", "<cmd>move -2<CR>")
vim.keymap.set("n", "<S-Down>", "<cmd>move +1<CR>")
vim.keymap.set("i", "<S-Up>", "<C-o><cmd>move -2<CR>")
vim.keymap.set("i", "<S-Down>", "<C-o><cmd>move +1<CR>")
vim.keymap.set("v", "<S-Up>", ":move '<-2<CR>gv=gv")
vim.keymap.set("v", "<S-Down>", ":move '>+1<CR>gv=gv")

vim.keymap.set({ "n", "i" }, "<S-PageUp>", function()
  local view = vim.fn.winsaveview()
  view.topline = math.max(1, view.topline - math.floor(vim.api.nvim_win_get_height(0) / 2))
  vim.fn.winrestview(view)
end)

vim.keymap.set({ "n", "i" }, "<S-PageDown>", function()
  local view = vim.fn.winsaveview()
  view.topline = math.min(vim.fn.line("$"), view.topline + math.floor(vim.api.nvim_win_get_height(0) / 2))
  view.topline = math.max(1, view.topline)
  if view.lnum < view.topline then
    view.lnum = view.topline
  end
  vim.fn.winrestview(view)
end)

vim.keymap.set("n", "<Leader>q", function()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative ~= "" then
      vim.api.nvim_win_close(win, false)
      return
    end
  end
  if vim.bo.buftype ~= "" then return end
  local current = vim.api.nvim_get_current_buf()
  local bufs = vim.tbl_filter(function(buf)
    return vim.bo[buf].buflisted and vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) ~= ""
  end, vim.api.nvim_list_bufs())
  if #bufs <= 1 then
    vim.cmd("confirm qall")
    return
  end
  local next_buf = bufs[1] == current and bufs[2] or bufs[1]
  if next_buf then
    vim.api.nvim_win_set_buf(0, next_buf)
    pcall(vim.cmd, "confirm bdelete " .. current)
  end
end)

vim.keymap.set({ "n", "t" }, "<F4>", require("plugins.core").toggle_shell)

vim.keymap.set("n", "<Leader>/", "/\\C")
vim.keymap.set("v", "<Leader>s", '"zy/\\V<C-r>z<CR>')
vim.keymap.set("v", "<Leader>S", '"zy/\\C\\V<C-r>z<CR>')

vim.keymap.set("n", "<Esc>", function()
  local closed = false
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative ~= "" then
      vim.api.nvim_win_close(win, false)
      closed = true
    end
  end
  if vim.fn.getqflist({ winid = 1 }).winid ~= 0 then
    vim.cmd("cclose")
    closed = true
  end
  if not closed and _G.cmake then pcall(function() require("dap-view").close() end) end
end)

-- Search
local function search() return require("plugins.search") end
for _, map in ipairs({
  { "<Leader>sa", "files" },
  { "<Leader>sf", "files_git" },
  { "<Leader>ga", "git_diff_staged" },
  { "<Leader>gc", "git_range_current" },
  { "<Leader>gb", "git_blame" },
  { "<Leader>gd", "git_diff" },
  { "<Leader>gf", "git_bcommits" },
  { "<Leader>gs", "git_stash" },
  { "<Leader>gt", "git_tags" },
  { "<Leader>gv", "git_status" },
  { "<Leader>gw", "git_commits" },
  { "<Leader>ss", "lgrep_curbuf" },
  { "<Leader>sg", "lsp_live_workspace_symbols" },
  { "<Leader>sv", "lsp_document_symbols" },
  { "<Leader>sw", "live_grep" },
  { "<Leader>sb", "dap_breakpoints" },
  { "<Leader>da", "diagnostics_document" },
  { "<Leader>dw", "diagnostics_workspace" },
}) do
  vim.keymap.set("n", map[1], function() search()[map[2]]() end)
end
vim.keymap.set("n", "<Leader>dd", vim.diagnostic.open_float)

-- Cheat Sheet
vim.cmd.packadd("which-key.nvim")
require("which-key").setup({
  preset = "modern",
  show_help = false,
  sort = { "manual" },
  plugins = {
    marks = false,
    registers = false,
    spelling = { enabled = false },
    presets = {
      operators = false,
      motions = false,
      text_objects = false,
      windows = false,
      nav = false,
      z = false,
      g = false,
    },
  },
  delay = 0,
  icons = {
    group = "",
    rules = {
      { pattern = "info", icon = " ", color = "blue" },
      { pattern = "diff", icon = " ", color = "blue" },
      { pattern = "compare", icon = " ", color = "yellow" },
      { pattern = "staged", icon = " ", color = "yellow" },
      { pattern = "status", icon = "󰊢 ", color = "yellow" },
      { pattern = "stash", icon = "󱖫 ", color = "yellow" },
      { pattern = "blame", icon = " ", color = "orange" },
      { pattern = "tags", icon = "󰅴 ", color = "red" },
      { pattern = "diagnostics", icon = " ", color = "orange" },
      { pattern = "symbols", icon = " ", color = "orange" },
      { pattern = "rename", icon = " ", color = "orange" },
      { pattern = "grep", icon = " ", color = "blue" },
      { pattern = "find", icon = " ", color = "blue" },
      { pattern = "search", icon = " ", color = "yellow" },
      { pattern = "format", icon = "󰉢 ", color = "yellow" },
      { pattern = "files", icon = " ", color = "blue" },
      { pattern = "file", icon = " ", color = "green" },
      { pattern = "debug", icon = " ", color = "green" },
      { pattern = "line", icon = "󰦨 ", color = "green" },
      { pattern = "buffer", icon = "󰉢 ", color = "green" },
      { pattern = "workspace", icon = " ", color = "green" },
      { pattern = "close", icon = "󰈆 ", color = "red" },
      { pattern = "cmake", icon = " ", color = "green" },
      { pattern = "output", icon = " ", color = "green" },
      { pattern = "stop", icon = " ", color = "green" },
      { pattern = "breakpoint", icon = " ", color = "orange" },
      { pattern = "watch", icon = " ", color = "orange" },
    },
  },
  triggers = {
    { "<Leader>", mode = "n" }
  },
  win = {
    width = 28,
    height = { min = 4, max = 25 },
    col = math.huge,
    row = -1,
    border = "rounded",
    wo = {},
  },
})

local cmake_project = vim.fn.filereadable(vim.uv.cwd() .. "/CMakeLists.txt") == 1

require("which-key").add({
  { "<Leader>\\",  desc  = "Info" },
  { "<Leader>e",   desc  = "Files" },
  { "<Leader>/",   desc  = "Find (Case)" },
  { "<Leader>r",   desc  = "Rename Symbol" },
  { "<Leader>b",   desc  = "Toggle Breakpoint", hidden = not cmake_project },
  { "<Leader>w",   desc  = "Toggle Watcher", hidden = not cmake_project },
  { "<Leader>d",   group = "Diagnostics 󰅂" },
  { "<Leader>dd",  desc  = "Line" },
  { "<Leader>da",  desc  = "Buffer" },
  { "<Leader>dw",  desc  = "Workspace" },
  { "<Leader>g",   group = "Status 󰅂" },
  { "<Leader>gd",  desc  = "Diff" },
  { "<Leader>gf",  desc  = "File" },
  { "<Leader>gw",  desc  = "Workspace" },
  { "<Leader>gc",  desc  = "Compare" },
  { "<Leader>ga",  desc  = "Staged" },
  { "<Leader>gv",  desc  = "Status" },
  { "<Leader>gs",  desc  = "Stash" },
  { "<Leader>gb",  desc  = "Blame" },
  { "<Leader>gt",  desc  = "Tags" },
  { "<Leader>s",   group = "Search 󰅂" },
  { "<Leader>ss",  desc  = "Buffer" },
  { "<Leader>sw",  desc  = "Workspace" },
  { "<Leader>sf",  desc  = "Files (Git)" },
  { "<Leader>sa",  desc  = "Files (All)" },
  { "<Leader>sv",  desc  = "Symbols (Buffer)" },
  { "<Leader>sg",  desc  = "Symbols (Global)" },
  { "<Leader>sb",  desc  = "Breakpoints", hidden = not cmake_project },
  { "<Leader>f",   group = "Format 󰅂" },
  { "<Leader>ff",  desc  = "Selection", mode = "v" },
  { "<Leader>ff",  desc  = "Line" },
  { "<Leader>fa",  desc  = "Buffer" },
  { "<Leader>v",   group = "Debug 󰅂", hidden = not cmake_project },
  { "<Leader>vv",  desc  = "View", hidden = not cmake_project },
  { "<Leader>vs",  desc  = "Scopes", hidden = not cmake_project },
  { "<Leader>vt",  desc  = "Threads", hidden = not cmake_project },
  { "<Leader>vb",  desc  = "Breakpoints", hidden = not cmake_project },
  { "<Leader>vw",  desc  = "Watches", hidden = not cmake_project },
  { "<Leader>c",   group = "CMake 󰅂", hidden = not cmake_project },
  { "<Leader>cs",  group = "Select 󰅂", hidden = not cmake_project },
  { "<Leader>csc", desc  = "Configuration", hidden = not cmake_project },
  { "<Leader>css", desc  = "Build Config", hidden = not cmake_project },
  { "<Leader>csb", desc  = "Build Target", hidden = not cmake_project },
  { "<Leader>csd", desc  = "Debug Target", hidden = not cmake_project },
  { "<Leader>cc",  desc  = "Configure Project", hidden = not cmake_project },
  { "<Leader>cr",  desc  = "Rebuild Project", hidden = not cmake_project },
  { "<Leader>cb",  desc  = "Build Project", hidden = not cmake_project },
  { "<Leader>cl",  desc  = "LSP Restart", hidden = not cmake_project },
  { "<Leader>t",   desc  = "Output", hidden = not cmake_project },
  { "<Leader>x",   desc  = "Stop", hidden = not cmake_project },
  { "<Leader>q",   desc  = "Exit" }
})
