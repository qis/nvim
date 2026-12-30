-- The cheat sheet, maintained by hand. An entry is shown only while its key is mapped (real = true),
-- so features map their keys when they become available and need not touch this file at run time.
vim.cmd.packadd("which-key.nvim")
local wk = require("which-key")

-- Built-in bracket motions are always mapped; show them only when they can do something.
local useful = {
  a = function() return vim.fn.argc() > 1 end,
  b = function() return #require("editor").buffers() > 1 end,
  d = function() return package.loaded["vim.diagnostic"] ~= nil and #vim.diagnostic.get(0) > 0 end,
  q = function() return vim.fn.getqflist({ size = 0 }).size > 0 end,
  t = function() return #vim.fn.tagfiles() > 0 end,
}

wk.setup({
  preset = "modern",
  show_help = false,
  sort = { "manual" },
  delay = 0,
  icons = { group = "", rules = {} },
  filter = function(mapping)
    local motion = mapping.lhs:match("^[%[%]](%a)$")
    local test = motion and useful[motion:lower()]
    return not test or test()
  end,
  plugins = {
    marks = false,
    registers = false,
    spelling = { enabled = false },
    presets = { motions = false, text_objects = false, windows = false, nav = false, z = false, g = false },
  },
  triggers = {
    { "<Leader>", mode = "n" },
    { "c", mode = { "n", "x" } },
    { "[", mode = { "n", "x" } },
    { "]", mode = { "n", "x" } },
  },
  -- Bottom-right corner, small enough to read but not cover the buffer.
  win = { width = 28, height = { min = 4, max = 25 }, col = math.huge, row = -1, border = "rounded" },
})

local sheet = {
  { "]", group = "Next" },
  { "[", group = "Previous" },
  { "c", group = "Choose", mode = { "n", "x" } },
  { "<Leader>", icon = { icon = "", color = "blue" }, group = "Commands" },
}

local function add(lhs, icon, color, desc, mode)
  sheet[#sheet + 1] = { lhs, icon = { icon = icon, color = color }, desc = desc, mode = mode, real = true }
end

local function hide(...)
  for _, lhs in ipairs({ ... }) do
    sheet[#sheet + 1] = { lhs, hidden = true }
  end
end

local function group(lhs, icon, color, name)
  sheet[#sheet + 1] = { lhs, icon = { icon = icon, color = color }, group = name .. " 󰅂" }
end

for _, side in ipairs({ "[", "]" }) do
  add(side .. "%", "", "blue",   "Match", { "n", "x" })
  add(side .. "x", "", "red",    "Merge")
  add(side .. "b", "󰉢", "green",  "Buffer 󰘶")
  add(side .. "a", "", "yellow", "Argument 󰘶")
  add(side .. "d", "", "orange", "Diagnostic 󰘶")
  add(side .. "q", "󰙵", "blue",   "Quickfix 󰘶")
  add(side .. "t", "󰅴", "red",    "Tag 󰘶")
  add(side .. "n", "", "green",  "Node", "x")
  add(side .. "N", "", "green",  "Sibling", "x")
  for _, key in ipairs({ "B", "A", "D", "Q", "T", "l", "L", "<C-T>", "<C-Q>", "<C-L>", "<Space>" }) do
    hide(side .. key)
  end
end

add("co",          "", "blue",   "Ours",   { "n", "x" })
add("ct",          "", "green",  "Theirs", { "n", "x" })
add("cb",          "", "purple", "Both",   { "n", "x" })
add("c0",          "󰈆", "red",    "None",   { "n", "x" })

add("<Leader>/",   "", "blue",   "Find")
add("<Leader>e",   "", "blue",   "Files")
add("<Leader>f",   "󰉢", "yellow", "Format 󰘶")
add("<Leader>r",   "", "orange", "Rename Symbol")
add("<Leader>b",   "", "orange", "Toggle Breakpoint")
add("<Leader>w",   "", "orange", "Toggle Watcher")

hide("<Leader>F",  "<Leader><Leader>")

group("<Leader>d", "", "orange", "Diagnostics")
add("<Leader>dd",  "󰦨", "green",  "Line")
add("<Leader>da",  "󰉢", "green",  "Buffer")
add("<Leader>dw",  "", "green",  "Workspace")

group("<Leader>g", "󰊢", "yellow", "Status")
add("<Leader>gd",  "", "blue",   "Diff 󰘶")
add("<Leader>gf",  "", "green",  "Commits 󰘶")
add("<Leader>gc",  "", "yellow", "Compare")
add("<Leader>gv",  "󰊢", "yellow", "Status")
add("<Leader>gs",  "󱖫", "yellow", "Stash")
add("<Leader>gb",  "", "orange", "Blame")
add("<Leader>gx",  "", "red",    "Merge")
add("<Leader>gt",  "󰅴", "red",    "Tags")

hide("<Leader>gD", "<Leader>gF")

group("<Leader>s", "", "yellow", "Search")
add("<Leader>ss",  "󰉢", "green",  "Find 󰘶")
add("<Leader>sf",  "", "blue",   "Files 󰘶")
add("<Leader>sv",  "", "orange", "Symbols 󰘶")
add("<Leader>sb",  "", "orange", "Breakpoints 󰘶")

hide("<Leader>sS", "<Leader>sF", "<Leader>sV", "<Leader>sB")

group("<Leader>v", "", "green",  "Debug")
add("<Leader>vv",  "", "green",  "View")
add("<Leader>vs",  "", "yellow", "Scopes")
add("<Leader>vt",  "", "yellow", "Threads")
add("<Leader>vb",  "", "orange", "Breakpoints")
add("<Leader>vw",  "", "orange", "Watches")

group("<Leader>c", "", "green",  "CMake")
add("<Leader>cc",  "", "green",  "Configure 󰘶")
add("<Leader>cs",  "󱌢", "yellow", "Select 󰘶")
add("<Leader>cb",  "󱌢", "yellow", "Build 󰘶")
add("<Leader>cr",  "", "orange", "Clean 󰘶")
add("<Leader>ct",  "", "blue",   "Target")
add("<Leader>cd",  "", "red",    "Debug")
add("<Leader>cl",  "", "red",    "Start")
add("<Leader>cx",  "", "red",    "LSP")

hide("<Leader>cC", "<Leader>cS", "<Leader>cB", "<Leader>cR")

add("<Leader>t",   "󰆍", "orange", "Output")
add("<Leader>x",   "", "red",    "Stop")
add("<Leader>q",   "󰈆", "red",    "Exit")

wk.add(sheet)

-- Load which-key synchronously (suppressing its popup) and own the leader
-- trigger, so the first press finds the mappings.
local show = wk.show
wk.show = function() end
pcall(vim.cmd, "WhichKey n")
wk.show = show

vim.keymap.set("n", "<Leader>", function()
  require("which-key.state").start({ keys = "<Leader>" })
end, { nowait = true, desc = "which-key-trigger" })


-- Which-key caches its tree; rebuild it when availability may have changed.
vim.api.nvim_create_autocmd({ "BufEnter", "CursorHold", "DiagnosticChanged" }, {
  callback = function()
    vim.schedule(function()
      if require("which-key.config").loaded and vim.api.nvim_get_mode().mode == "n" then
        require("which-key.buf").clear()
        require("which-key.buf").get()
      end
    end)
  end,
})
