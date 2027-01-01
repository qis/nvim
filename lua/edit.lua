-- Editing keys that are always available.
local api, fn = vim.api, vim.fn
local map = vim.keymap.set

-- F1 would otherwise open help from any mode, including the terminal.
map({ "n", "x", "s", "o", "i", "c", "t" }, "<F1>", "<Nop>")
map("n", "U", "<C-r>")
map("n", "y", "yl", { desc = "Yank character" })
map("n", "<Insert>", '"*p')
map("i", "<Insert>", function() api.nvim_paste(fn.getreg("*"), false, -1) end)
map("i", "<A-d>", "<C-o>dw")
local function clear()
  vim.cmd.nohlsearch()
  if not package.loaded["gitsigns"] then return end
  local buf = api.nvim_get_current_buf()
  if vim.bo[buf].buftype ~= "" or api.nvim_buf_get_name(buf) == "" then return end
  -- Reattach to reread the git index; refresh() keeps the stale index object.
  local gitsigns = require("gitsigns")
  gitsigns.detach(buf)
  gitsigns.attach({ bufnr = buf, trigger = "manual" })
end

map({ "n", "i" }, "<C-l>", clear)
map({ "n", "x" }, "<C-Up>", "<C-y>")
map({ "n", "x" }, "<C-Down>", "<C-e>")
map("i", "<C-Up>", "<C-o><C-y>")
map("i", "<C-Down>", "<C-o><C-e>")
map("t", "<C-Up>", "<C-\\><C-n><C-y>")
map("t", "<C-Down>", "<C-\\><C-n><C-e>")
map("n", "<S-Up>", "<Cmd>move -2<CR>")
map("n", "<S-Down>", "<Cmd>move +1<CR>")
map("i", "<S-Up>", "<C-o><Cmd>move -2<CR>")
map("i", "<S-Down>", "<C-o><Cmd>move +1<CR>")
map("x", "<S-Up>", ":move '<-2<CR>gv=gv", { silent = true })
map("x", "<S-Down>", ":move '>+1<CR>gv=gv", { silent = true })

-- Toggle between the first non-blank column and column 0.
map({ "n", "i", "x" }, "<Home>", function()
  local row, col = unpack(api.nvim_win_get_cursor(0))
  local indent = #api.nvim_get_current_line():match("^%s*")
  api.nvim_win_set_cursor(0, { row, col <= indent and 0 or indent })
end)

-- Word-wise deletion, matching the terminal's C-Del/C-BS.
local function delete(from, to)
  local row = api.nvim_win_get_cursor(0)[1]
  api.nvim_buf_set_text(0, row - 1, from, row - 1, to, {})
  api.nvim_win_set_cursor(0, { row, from })
end

map("i", "<C-Del>", function()
  local col, text = api.nvim_win_get_cursor(0)[2], api.nvim_get_current_line()
  local start = text:find("[%w_]", col + 1)
  local _, stop = text:find(start and "[%w_]+" or "[^%w_]+", start or col + 1)
  if stop then delete(col, stop) end
end)

map("i", "<C-BS>", function()
  local col = api.nvim_win_get_cursor(0)[2]
  local head = api.nvim_get_current_line():sub(1, col)
  local start = head:gsub("[^%w_]+$", ""):find("[%w_]+$") or head:find("[^%w_]+$")
  if start then delete(start - 1, col) end
end)

-- Scroll half a page, moving the cursor only when it would leave the screen.
for key, direction in pairs({ ["<S-PageUp>"] = -1, ["<S-PageDown>"] = 1 }) do
  map({ "n", "i" }, key, function()
    local view = fn.winsaveview()
    local half = math.floor(api.nvim_win_get_height(0) / 2)
    view.topline = math.max(1, math.min(fn.line("$"), view.topline + direction * half))
    view.lnum = math.max(view.lnum, view.topline)
    fn.winrestview(view)
  end)
end

-- Search keeps the typed case; the visual variants search the selection literally.
map("n", "<Leader>/", "/\\C", { desc = "Find" })
map("x", "<Leader>s", '"zy/\\V<C-r>z<CR>')
map("x", "<Leader>S", '"zy/\\C\\V<C-r>z<CR>')

-- Quickfix and shell
map({ "n", "t" }, "<F1>", "<Cmd>silent! colder<CR>")
map({ "n", "t" }, "<F2>", "<Cmd>silent! cnewer<CR>")
map({ "n", "t" }, "<F3>", function()
  if fn.getqflist({ winid = 0 }).winid ~= 0 then
    vim.cmd.cclose()
  else
    vim.cmd("botright 10copen")
  end
end)
map({ "n", "t" }, "<F4>", function() require("term").shell() end)

-- Files and search
map("n", "<Leader>e", function()
  require("editor").focus()
  local path = api.nvim_buf_get_name(0)
  require("tree")(fn.filereadable(path) == 1 and path or vim.uv.cwd())
end, { desc = "Files" })

local function search(lhs, picker, desc)
  map("n", lhs, function()
    require("editor").focus()
    require("find")[picker]()
  end, { desc = desc })
end

search("<Leader>sf", "files", "Files")
search("<Leader>sF", "all_files", "All files")
search("<Leader>ss", "lines", "Find")
search("<Leader>sS", "grep", "Find in workspace")
