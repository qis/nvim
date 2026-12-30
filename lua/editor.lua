-- The editor window: it lives as long as nvim does. Owns the tabline, buffer cycling and quitting.
local api, fn = vim.api, vim.fn
local M = {}

-- These buffers are tools, not the documents the tabline and quitting work on.
local tool_buftypes = { quickfix = true, help = true, nofile = true, prompt = true }

local function is_float(win)
  return api.nvim_win_get_config(win).relative ~= ""
end

local function is_editor(win)
  return not is_float(win) and not vim.wo[win].winfixbuf
    and not tool_buftypes[vim.bo[api.nvim_win_get_buf(win)].buftype]
end

local function editors(tab)
  return vim.tbl_filter(is_editor, api.nvim_tabpage_list_wins(tab or 0))
end

-- Make an editor window current, so files never land in a tool window.
function M.focus()
  if is_editor(api.nvim_get_current_win()) then return true end
  local win = editors()[1]
  if win then api.nvim_set_current_win(win) end
  return win ~= nil
end

local function editor_buf()
  local win = api.nvim_get_current_win()
  win = is_editor(win) and win or editors()[1]
  return win and api.nvim_win_get_buf(win)
end

-- Buffers shown as tabs, in tab order. The order is ours, not the buffer number order.
local order = {}

function M.buffers()
  local shown, live = editor_buf(), {}
  for _, buf in ipairs(api.nvim_list_bufs()) do
    -- Unlisted scratch buffers and untouched unnamed ones would only clutter the tabs.
    if vim.bo[buf].buflisted and vim.bo[buf].buftype == ""
      and (buf == shown or vim.bo[buf].modified or api.nvim_buf_get_name(buf) ~= "") then
      live[buf] = true
    end
  end
  local result = {}
  for _, buf in ipairs(order) do
    if live[buf] then
      result[#result + 1], live[buf] = buf, nil
    end
  end
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if live[buf] then result[#result + 1] = buf end
  end
  order = result
  return result, shown
end

local function index_of(list, value)
  for i, v in ipairs(list) do
    if v == value then return i end
  end
end

local function cycle(step)
  if not M.focus() then return end
  local bufs = M.buffers()
  local i = index_of(bufs, api.nvim_get_current_buf()) or 1
  if #bufs > 0 then api.nvim_win_set_buf(0, bufs[(i - 1 + step) % #bufs + 1]) end
end

local function move(step)
  local bufs, shown = M.buffers()
  local i = index_of(bufs, shown)
  if i and bufs[i + step] then
    bufs[i], bufs[i + step] = bufs[i + step], bufs[i]
    vim.cmd.redrawtabline()
  end
end

-- Tabline
local function label(buf, names)
  local path = api.nvim_buf_get_name(buf)
  if path == "" then return "[No Name]" end
  local name = fn.fnamemodify(path, ":t")
  return names[name] > 1 and fn.fnamemodify(path, ":h:t") .. "/" .. name or name
end

function M.tabline()
  local bufs, shown = M.buffers()
  if #bufs == 0 then return "%#TabLineFill#" end
  local names = {}
  for _, buf in ipairs(bufs) do
    local name = fn.fnamemodify(api.nvim_buf_get_name(buf), ":t")
    names[name] = (names[name] or 0) + 1
  end
  local devicons = package.loaded["nvim-web-devicons"]
  local tabs, widths, current = {}, {}, 1
  for i, buf in ipairs(bufs) do
    local name, active = label(buf, names), buf == shown
    local group = active and "%#TabLineSel#" or "%#TabLine#"
    local icon, color = "", nil
    if devicons then icon, color = devicons.get_icon(name, nil, { default = true }) end
    local modified = vim.bo[buf].modified and " +" or ""
    tabs[i] = ("%%%d@v:lua.TabClick@%s %s%s%s%s %%X"):format(
      buf, group, color and ("%#" .. color .. "#" .. icon .. " ") or "", group, name:gsub("%%", "%%%%"), modified)
    widths[i] = fn.strdisplaywidth(name .. modified) + (color and 4 or 2)
    if active then current = i end
  end
  -- Drop tabs from the left until the current one fits.
  local first, used = current, 0
  while first > 0 and used + widths[first] <= vim.o.columns do
    used, first = used + widths[first], first - 1
  end
  return "%<" .. table.concat(tabs, "", math.min(first + 1, current)) .. "%#TabLineFill#"
end

function _G.TabClick(buf, _, button)
  if button == "l" and api.nvim_buf_is_valid(buf) and M.focus() then api.nvim_win_set_buf(0, buf) end
end

vim.o.tabline = "%!v:lua.require'editor'.tabline()"

-- Quitting
local function sole_editor()
  local wins = editors()
  return #wins == 1 and wins[1] == api.nvim_get_current_win()
end

local function write(command, args, bang)
  local ok, err = pcall(vim.cmd[command], { args = args, bang = bang })
  if not ok then vim.notify((err:gsub("^.-(E%d+:)", "%1")), vim.log.levels.ERROR) end
  return ok
end

-- Close the current tab. Closing the last one exits.
local function close_tab(discard)
  local buf = api.nvim_get_current_buf()
  if vim.bo[buf].modified and not discard then
    local name = fn.fnamemodify(api.nvim_buf_get_name(buf), ":t")
    local choice = fn.confirm(('Save changes to "%s"?'):format(name ~= "" and name or "[No Name]"),
      "&Yes\n&No\n&Cancel")
    if choice ~= 1 and choice ~= 2 then return end
    if choice == 1 and not write("write") then return end
    discard = choice == 2
  end
  local bufs = M.buffers()
  local i = index_of(bufs, buf)
  local next_buf = i and (bufs[i + 1] or bufs[i - 1]) or bufs[1]
  if next_buf and next_buf ~= buf then
    api.nvim_win_set_buf(0, next_buf)
    pcall(api.nvim_buf_delete, buf, { force = true })
  else
    vim.cmd(discard and "qall!" or "confirm qall")
  end
end

local function close_floats()
  local closed = false
  for _, win in ipairs(api.nvim_list_wins()) do
    -- Closing one float can close another, and unfocusable ones are notifications.
    if api.nvim_win_is_valid(win) and is_float(win) and api.nvim_win_get_config(win).focusable then
      closed = pcall(api.nvim_win_close, win, false) or closed
    end
  end
  return closed
end

-- Typed commands that would close the editor window are cancelled before they run,
-- so nothing is printed, and replaced by "close tab".
local closing = {
  quit = {}, close = {},
  wq = { save = "write" }, xit = { save = "update" }, exit = { save = "update" },
  bdelete = { any_split = true }, bwipeout = { any_split = true },
}

api.nvim_create_autocmd("CmdlineLeave", {
  pattern = ":",
  callback = function()
    if vim.v.event.abort or vim.v.event.cmdlevel ~= 1 then return end
    local ok, cmd = pcall(api.nvim_parse_cmd, fn.getcmdline(), {})
    local spec = ok and closing[cmd.cmd]
    if not spec or cmd.nextcmd ~= "" or (cmd.range and #cmd.range > 0) then return end
    if spec.any_split then
      if #cmd.args > 0 or not is_editor(api.nvim_get_current_win()) then return end
    elseif not sole_editor() then
      return
    end
    -- Aborting discards the typed command, so its error message never appears.
    vim.cmd("let v:event.abort = v:true")
    vim.schedule(function()
      if spec.save and not write(spec.save, cmd.args, cmd.bang) then return end
      close_tab(cmd.bang and not spec.save)
    end)
  end,
})

-- Normal mode equivalents of the commands above.
for _, map in ipairs({
  { "ZZ", save = "update", other = "xit" },
  { "ZQ", discard = true, other = "quit!" },
  { "<C-w>q", other = "confirm quit" },
  { "<C-w><C-q>", other = "confirm quit" },
  { "<C-w>c", other = "confirm close" },
}) do
  vim.keymap.set("n", map[1], function()
    if not sole_editor() then return vim.cmd(map.other) end
    if map.save and not write(map.save) then return end
    close_tab(map.discard)
  end)
end

vim.keymap.set("n", "<Leader>q", function()
  if close_floats() then return end
  if sole_editor() then
    close_tab()
  elseif is_editor(api.nvim_get_current_win()) then
    vim.cmd("confirm quit")
  end
end, { desc = "Exit" })

-- Safety net for everything else (:only in a tool window, plugins): restore the editor window.
local last_buf
api.nvim_create_autocmd("BufEnter", {
  callback = function()
    if is_editor(api.nvim_get_current_win()) then last_buf = api.nvim_get_current_buf() end
  end,
})

api.nvim_create_autocmd("WinClosed", {
  callback = function()
    vim.schedule(function()
      for _, tab in ipairs(api.nvim_list_tabpages()) do
        if #editors(tab) > 0 then return end
      end
      local buf = last_buf and api.nvim_buf_is_valid(last_buf) and last_buf
        or M.buffers()[1] or api.nvim_create_buf(true, false)
      api.nvim_open_win(buf, true, { split = "above", win = -1, height = math.floor(vim.o.lines * 0.7) })
    end)
  end,
})

-- Keys
-- Tab cycles through windows.
vim.keymap.set("n", "<Tab>", "<C-w>w", { desc = "Next window" })

-- Esc peels one layer: floats, quickfix, then the debugger.
vim.keymap.set("n", "<Esc>", function()
  close_floats()
  vim.cmd.cclose()
  if package.loaded["dap-view"] then require("dap-view").close() end
end)

for key, action in pairs({
  ["<A-Left>"] = function() cycle(-1) end,
  ["<A-Right>"] = function() cycle(1) end,
  ["<A-Up>"] = function() move(-1) end,
  ["<A-Down>"] = function() move(1) end,
}) do
  vim.keymap.set({ "n", "i" }, key, action)
end

-- File icons are only needed once a named file exists.
api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
  once = true,
  callback = function()
    vim.schedule(function()
      vim.cmd.packadd("nvim-web-devicons")
      require("nvim-web-devicons")
      vim.cmd.redrawtabline()
    end)
  end,
})

return M
