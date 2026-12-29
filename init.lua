-- Ace
_G.ace = os.getenv("ACE") or "/opt/ace"
vim.env.PATH = ace .. "/bin:" .. vim.env.PATH

-- Get rid of the default F1 binding in all modes.
for _, mode in ipairs({ "n", "x", "s", "o", "i", "c", "t" }) do
  vim.keymap.set(mode, "<F1>", "<Nop>")
end

-- Options
vim.opt.autochdir = false
vim.opt.autoread = true
vim.opt.breakindent = true
vim.opt.clipboard = "unnamedplus"
-- Clipboard helpers: WSL bridges into Windows through win32yank, native Linux
-- uses wl-clipboard. Naming them skips the provider's startup search.
if vim.fn.executable("win32yank.exe") == 1 then
  vim.g.clipboard = {
    name = "win32yank-wsl",
    copy = { ["+"] = { "win32yank.exe", "-i", "--crlf" }, ["*"] = { "win32yank.exe", "-i", "--crlf" } },
    paste = { ["+"] = { "win32yank.exe", "-o", "--lf" }, ["*"] = { "win32yank.exe", "-o", "--lf" } },
  }
else
  vim.g.clipboard = {
    name = "wl-clipboard",
    copy = { ["+"] = { "wl-copy" }, ["*"] = { "wl-copy" } },
    paste = { ["+"] = { "wl-paste", "-n" }, ["*"] = { "wl-paste", "-n" } },
  }
end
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
vim.filetype.add({ extension = { ccm = "cpp" } })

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

-- :q in an editor window closes that tab through bufferline, so the utility
-- windows below (dap-view, cmake output) stay exactly as they are. In any
-- other window the command keeps its normal meaning.
function _G.in_editor_window()
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_get_current_buf()
  return vim.bo[buf].buftype == "" and not vim.wo[win].winfixbuf
end

-- :q wants to quit the window; in an editor with more files, close the tab
-- instead and wipe the one-time E173 that Vim prints for the continued quit.
vim.api.nvim_create_autocmd("QuitPre", {
  callback = function()
    if not _G.in_editor_window() then return end
    local bufs = vim.tbl_filter(function(buf)
      return vim.bo[buf].buflisted and vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) ~= ""
    end, vim.api.nvim_list_bufs())
    if #bufs <= 1 then return end
    -- Only the single-window case needs this: Vim refuses to quit with E173.
    -- With utility windows around, :q really closes the editor window and
    -- WinClosed restores the next file in its place.
    if #vim.api.nvim_list_wins() > 1 then return end
    vim.schedule(function()
      _G.quit_editor()
      vim.api.nvim_echo({ { "" } }, false, {})
    end)
  end,
})

-- The editor window must never close while utility windows (dap-view, cmake
-- output) are still around: :q may take it down, so put the last edited buffer
-- back into a fresh editor window instead of leaving an unusable layout.
_G.last_editor_buf = nil

vim.api.nvim_create_autocmd("BufEnter", {
  callback = function(args)
    local win = vim.api.nvim_get_current_win()
    if vim.bo[args.buf].buftype == "" and not vim.wo[win].winfixbuf then
      _G.last_editor_buf = args.buf
    end
  end,
})

vim.api.nvim_create_autocmd("WinClosed", {
  callback = function()
    vim.schedule(function()
      local editors, total = 0, 0
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        total = total + 1
        local buf = vim.api.nvim_win_get_buf(win)
        if vim.bo[buf].buftype == "" and not vim.wo[win].winfixbuf then editors = editors + 1 end
      end
      if total == 0 or editors > 0 then return end
      -- Treat the closed window as "tab closed": show the next file, the way
      -- <Leader>q does, but never leave an empty editor window.
      local bufs = vim.tbl_filter(function(buf)
        return vim.bo[buf].buflisted and vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) ~= ""
      end, vim.api.nvim_list_bufs())
      local closed = _G.last_editor_buf
      local next_buf = bufs[1] == closed and bufs[2] or bufs[1]
      if next_buf then
        local splitbelow = vim.o.splitbelow
        vim.o.splitbelow = false
        vim.cmd("sbuffer " .. next_buf)
        vim.o.splitbelow = splitbelow
        -- The tab really closed: drop the saved buffer Vim left hidden.
        if closed and vim.api.nvim_buf_is_valid(closed) and not vim.bo[closed].modified then
          pcall(vim.api.nvim_buf_delete, closed, {})
        end
      end
    end)
  end,
})

-- Keymaps
-- Cycle only the buffers the bufferline shows: dap buffers are unlisted but
-- BufferLineCycle* still visited them, resurrecting the debug window.
local function cycle_buffer(step)
  local bufs = vim.tbl_filter(function(buf)
    return vim.bo[buf].buflisted and vim.bo[buf].buftype == ""
      and not vim.api.nvim_buf_get_name(buf):find("dap-", 1, true)
  end, vim.api.nvim_list_bufs())
  table.sort(bufs)
  local current = vim.api.nvim_get_current_buf()
  local index = 1
  for i, buf in ipairs(bufs) do
    if buf == current then index = i break end
  end
  local target = bufs[((index - 1 + step) % #bufs) + 1]
  if not target then return end
  -- Same rule as bufferline clicks: cycle in an editor window, never in a
  -- pinned utility window (dap-view, terminal popup, quickfix).
  local win = vim.api.nvim_get_current_win()
  local function editor(win_)
    if not vim.api.nvim_win_is_valid(win_) then return false end
    return vim.bo[vim.api.nvim_win_get_buf(win_)].buftype == "" and not vim.wo[win_].winfixbuf
  end
  if not editor(win) then
    for _, candidate in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if editor(candidate) then
        win = candidate
        break
      end
    end
    if not editor(win) then return end
    vim.api.nvim_set_current_win(win)
  end
  vim.api.nvim_win_set_buf(win, target)
end

for _, map in ipairs({
  { "<A-Left>", function() cycle_buffer(-1) end },
  { "<A-Right>", function() cycle_buffer(1) end },
  { "<A-Up>", "<cmd>BufferLineMovePrev<CR>" },
  { "<A-Down>", "<cmd>BufferLineMoveNext<CR>" },
}) do
  vim.keymap.set("n", map[1], map[2])
  vim.keymap.set("i", map[1], map[2])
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

-- Closing the editor: floats first, then the current tab; the last file asks
-- to save via confirm. Shared by <Leader>q and the :q command.
function _G.quit_editor()
  vim.schedule(function() vim.api.nvim_echo({ { "" } }, false, {}) end)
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
  -- Ask before touching the layout: cancelling must not select another tab.
  if vim.bo[current].modified then
    local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(current), ":t")
    local choice = vim.fn.confirm(("Save changes to \"%s\"?"):format(name), "&Yes\n&No\n&Cancel", 1)
    if choice == 0 or choice == 3 then return end
    if choice == 1 then vim.api.nvim_buf_call(current, function() vim.cmd("silent write") end) end
  end
  local next_buf = bufs[1] == current and bufs[2] or bufs[1]
  if next_buf then
    vim.api.nvim_win_set_buf(0, next_buf)
    pcall(vim.api.nvim_buf_delete, current, { force = true })
  end
end

vim.keymap.set("n", "<Leader>q", _G.quit_editor)

vim.keymap.set({ "n", "t" }, "<F4>", require("plugins.core").toggle_shell)

vim.keymap.set({ "n", "t" }, "<F1>", function() pcall(vim.cmd.colder) end)
vim.keymap.set({ "n", "t" }, "<F2>", function() pcall(vim.cmd.cnewer) end)
vim.keymap.set({ "n", "t" }, "<F3>", function()
  local qf_winid = vim.fn.getqflist({ winid = 1 }).winid
  if qf_winid ~= 0 and vim.api.nvim_win_is_valid(qf_winid) then
    vim.api.nvim_win_close(qf_winid, true)
    return
  end
  vim.cmd("botright 10copen")
end)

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
  if _G.cmake then pcall(_G.dapview_hide) end
end)

-- Search
local function search() return require("plugins.search") end
for _, map in ipairs({
  { "<Leader>sF", "files" },
  { "<Leader>sf", "files_git" },
  { "<Leader>gD", "git_diff_staged" },
  { "<Leader>gc", "git_range_current" },
  { "<Leader>gb", "git_blame" },
  { "<Leader>gx", "git_conflicts" },
  { "<Leader>gd", "git_diff" },
  { "<Leader>gf", "git_bcommits" },
  { "<Leader>gs", "git_stash" },
  { "<Leader>gt", "git_tags" },
  { "<Leader>gv", "git_status" },
  { "<Leader>gF", "git_commits" },
  { "<Leader>ss", "lgrep_curbuf" },
  { "<Leader>sV", "lsp_live_workspace_symbols" },
  { "<Leader>sv", "lsp_document_symbols" },
  { "<Leader>sS", "live_grep" },
  { "<Leader>sb", "dap_breakpoints_buffer" },
  { "<Leader>sB", "dap_breakpoints" },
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
      operators = true,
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
    rules = {},
  },
  triggers = {
    { "<Leader>", mode = "n" },
    { "c", mode = { "n", "v" } },
    { "[", mode = { "n", "x" } },
    { "]", mode = { "n", "x" } },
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
  -- Bracket Motions
  { "]",           group = "Next" },
  { "[",           group = "Previous" },
  { "[%",          icon = { icon = "", color = "blue"   }, desc = "Match", real = true },
  { "[%",          icon = { icon = "", color = "blue"   }, desc = "Match", mode = "x", real = true },
  { "]%",          icon = { icon = "", color = "blue"   }, desc = "Match", real = true },
  { "]%",          icon = { icon = "", color = "blue"   }, desc = "Match", mode = "x", real = true },
  { "[x",          icon = { icon = "", color = "red"    }, desc = "Merge", real = true },
  { "]x",          icon = { icon = "", color = "red"    }, desc = "Merge", real = true },
  { "[b",          icon = { icon = "󰉢", color = "green"  }, desc = "Buffer 󰘶", real = true },
  { "]b",          icon = { icon = "󰉢", color = "green"  }, desc = "Buffer 󰘶", real = true },
  { "[B",          hidden = true, real = true },  -- first buffer
  { "]B",          hidden = true, real = true },  -- last buffer
  { "[a",          icon = { icon = "", color = "yellow" }, desc = "Argument 󰘶", real = true },
  { "]a",          icon = { icon = "", color = "yellow" }, desc = "Argument 󰘶", real = true },
  { "[A",          hidden = true, real = true },  -- first argument
  { "]A",          hidden = true, real = true },  -- last argument
  { "[d",          icon = { icon = "", color = "orange" }, desc = "Diagnostic 󰘶", real = true },
  { "]d",          icon = { icon = "", color = "orange" }, desc = "Diagnostic 󰘶", real = true },
  { "[D",          hidden = true, real = true },  -- first diagnostic
  { "]D",          hidden = true, real = true },  -- last diagnostic
  { "[q",          icon = { icon = "󰙵", color = "blue"   }, desc = "Quickfix 󰘶", real = true },
  { "]q",          icon = { icon = "󰙵", color = "blue"   }, desc = "Quickfix 󰘶", real = true },
  { "[Q",          hidden = true, real = true },  -- first quickfix
  { "]Q",          hidden = true, real = true },  -- last quickfix
  { "[t",          icon = { icon = "󰅴", color = "red"    }, desc = "Tag 󰘶", real = true },
  { "]t",          icon = { icon = "󰅴", color = "red"    }, desc = "Tag 󰘶", real = true },
  { "[T",          hidden = true, real = true },  -- first tag
  { "]T",          hidden = true, real = true },  -- last tag
  { "[n",          icon = { icon = "", color = "green"  }, desc = "Node", mode = "x", real = true },
  { "]n",          icon = { icon = "", color = "green"  }, desc = "Node", mode = "x", real = true },
  { "[N",          icon = { icon = "", color = "green"  }, desc = "Sibling", mode = "x", real = true },
  { "]N",          icon = { icon = "", color = "green"  }, desc = "Sibling", mode = "x", real = true },

  { "]l",          hidden = true, real = true },
  { "[l",          hidden = true, real = true },
  { "]L",          hidden = true, real = true },
  { "[L",          hidden = true, real = true },
  { "]<C-T>",      hidden = true, real = true },
  { "[<C-T>",      hidden = true, real = true },
  { "]<C-Q>",      hidden = true, real = true },
  { "[<C-Q>",      hidden = true, real = true },
  { "]<C-L>",      hidden = true, real = true },
  { "[<C-L>",      hidden = true, real = true },
  { "]<Space>",    hidden = true, real = true },
  { "[<Space>",    hidden = true, real = true },

  -- Commands
  { "\\",          icon = { icon = "", color = "blue"   }, group = "Commands" },
  { "<Leader>\\",  icon = { icon = "", color = "blue"   }, desc = "Info" },
  { "<Leader>/",   icon = { icon = "", color = "blue"   }, desc = "Find" },
  { "<Leader>e",   icon = { icon = "", color = "blue"   }, desc = "Files" },
  { "<Leader>f",   icon = { icon = "󰉢", color = "yellow" }, desc = "Format 󰘶" },
  { "<Leader>F",   hidden = true },  -- format buffer
  { "<Leader>r",   icon = { icon = "", color = "orange" }, desc = "Rename Symbol" },
  { "<Leader>b",   icon = { icon = "", color = "orange" }, desc = "Toggle Breakpoint", hidden = not cmake_project },
  { "<Leader>w",   icon = { icon = "", color = "orange" }, desc = "Toggle Watcher", hidden = not cmake_project },

  { "<Leader>d",   icon = { icon = "", color = "orange" }, group = "Diagnostics 󰅂" },
  { "<Leader>dd",  icon = { icon = "󰦨", color = "green"  }, desc = "Line" },
  { "<Leader>da",  icon = { icon = "󰉢", color = "green"  }, desc = "Buffer" },
  { "<Leader>dw",  icon = { icon = "", color = "green"  }, desc = "Workspace" },

  { "<Leader>g",   icon = { icon = "󰊢", color = "yellow" }, group = "Status 󰅂" },
  { "<Leader>gd",  icon = { icon = "", color = "blue"   }, desc = "Diff 󰘶" },
  { "<Leader>gD",  hidden = true },  -- diff staged
  { "<Leader>gf",  icon = { icon = "", color = "green"  }, desc = "Commits 󰘶" },
  { "<Leader>gF",  hidden = true },  -- whole repository history
  { "<Leader>gc",  icon = { icon = "", color = "yellow" }, desc = "Compare" },
  { "<Leader>gv",  icon = { icon = "󰊢", color = "yellow" }, desc = "Status" },
  { "<Leader>gs",  icon = { icon = "󱖫", color = "yellow" }, desc = "Stash" },
  { "<Leader>gb",  icon = { icon = "", color = "orange" }, desc = "Blame" },
  { "<Leader>gx",  icon = { icon = "", color = "red"    }, desc = "Merge" },
  { "<Leader>gt",  icon = { icon = "󰅴", color = "red"    }, desc = "Tags" },

  { "<Leader>s",   icon = { icon = "", color = "yellow" }, group = "Search 󰅂" },
  { "<Leader>ss",  icon = { icon = "󰉢", color = "green"  }, desc = "Find 󰘶" },
  { "<Leader>sS",  hidden = true },  -- find text in workspace
  { "<Leader>sf",  icon = { icon = "", color = "blue"   }, desc = "Files 󰘶" },
  { "<Leader>sF",  hidden = true },  -- find all files in workspace
  { "<Leader>sv",  icon = { icon = "", color = "orange" }, desc = "Symbols 󰘶" },
  { "<Leader>sV",  hidden = true },  -- find symbol in workspace
  { "<Leader>sb",  icon = { icon = "", color = "orange" }, desc = "Breakpoints 󰘶", hidden = not cmake_project },
  { "<Leader>sB",  hidden = true },  -- find breakpoint in workspace

  { "<Leader>v",   icon = { icon = "", color = "green"  }, group = "Debug 󰅂", hidden = not cmake_project },
  { "<Leader>vv",  icon = { icon = "", color = "green"  }, desc = "View", hidden = not cmake_project },
  { "<Leader>vs",  icon = { icon = "", color = "yellow" }, desc = "Scopes", hidden = not cmake_project },
  { "<Leader>vt",  icon = { icon = "", color = "yellow" }, desc = "Threads", hidden = not cmake_project },
  { "<Leader>vb",  icon = { icon = "", color = "orange" }, desc = "Breakpoints", hidden = not cmake_project },
  { "<Leader>vw",  icon = { icon = "", color = "orange" }, desc = "Watches", hidden = not cmake_project },

  { "<Leader>c",   icon = { icon = "", color = "green"  }, group = "CMake 󰅂", hidden = not cmake_project },
  { "<Leader>cc",  icon = { icon = "", color = "green"  }, desc = "Configure 󰘶", hidden = not cmake_project },
  { "<Leader>cC",  hidden = true },  -- select configuration preset
  { "<Leader>cs",  icon = { icon = "󱌢", color = "yellow" }, desc = "Select 󰘶", hidden = not cmake_project },
  { "<Leader>cS",  hidden = true },  -- select build target
  { "<Leader>cb",  icon = { icon = "󱌢", color = "yellow" }, desc = "Build 󰘶", hidden = not cmake_project },
  { "<Leader>cB",  hidden = true },  -- build all
  { "<Leader>cr",  icon = { icon = "", color = "orange" }, desc = "Clean 󰘶", hidden = not cmake_project },
  { "<Leader>cR",  hidden = true },  -- clean rebuild
  { "<Leader>ct",  icon = { icon = "", color = "blue"   }, desc = "Target", hidden = not cmake_project },
  { "<Leader>cd",  icon = { icon = "", color = "red"    }, desc = "Debug", hidden = not cmake_project },
  { "<Leader>cl",  icon = { icon = "", color = "red"    }, desc = "Start", hidden = not cmake_project },
  { "<Leader>cx",  icon = { icon = "", color = "red"    }, desc = "LSP", hidden = not cmake_project },

  { "<Leader>t",   icon = { icon = "󰆍", color = "orange" }, desc = "Output", hidden = not cmake_project },
  { "<Leader>x",   icon = { icon = "", color = "red"    }, desc = "Stop", hidden = not cmake_project },
  { "<Leader>q",   icon = { icon = "󰈆", color = "red"    }, desc = "Exit" },
})

-- Conflicts
vim.api.nvim_create_autocmd("User", {
  pattern = "GitConflictDetected",
  callback = function()
    local buf = vim.api.nvim_get_current_buf()
    local mode = { "n", "v" }
    require("which-key").add({
      { "c", group = "Choose", buffer = buf, mode = mode },
      { "co",      icon = { icon = "", color = "blue"   }, desc = "Ours", buffer = buf, mode = mode },
      { "ct",      icon = { icon = "", color = "green"  }, desc = "Theirs", buffer = buf, mode = mode },
      { "cb",      icon = { icon = "", color = "purple" }, desc = "Both", buffer = buf, mode = mode },
      { "c0",      icon = { icon = "󰈆", color = "red"    }, desc = "None", buffer = buf, mode = mode },
    })
  end,
})
