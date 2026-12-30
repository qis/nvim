-- Output of the launched program, in a float that follows new lines.
local api = vim.api
local M = {}
local task, win, bottom_line

local function is_open()
  return win ~= nil and api.nvim_win_is_valid(win)
end

local function last_line(buf)
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  local last = #lines
  while last > 1 and lines[last] == "" do
    last = last - 1
  end
  return last
end

local function follow()
  local buf = task and task:get_bufnr()
  if buf and is_open() and api.nvim_win_get_buf(win) == buf then
    -- Only follow while the cursor sits at the bottom; leave a scrolled view alone.
    if not bottom_line or api.nvim_win_get_cursor(win)[1] >= bottom_line then
      bottom_line = last_line(buf)
      api.nvim_win_set_cursor(win, { bottom_line, 0 })
    end
  end
end

local function close()
  if is_open() then api.nvim_win_close(win, true) end
  win = nil
end

local function open(buf)
  close()
  win = require("term").float(buf)
  bottom_line = nil
  for name, value in pairs({ number = false, signcolumn = "no" }) do
    api.nvim_set_option_value(name, value, { scope = "local", win = win })
  end
  -- Esc leaves terminal mode; the program is still running in this buffer.
  vim.keymap.set("t", "<Esc>", "<C-\\><C-n>", { buffer = buf })
  -- The output is read-only; refuse keys that would start inserting into it.
  for _, key in ipairs({ "i", "a", "I", "A", "o", "O", "s", "S", "R", "C" }) do
    vim.keymap.set("n", key, "<Nop>", { buffer = buf })
  end
  follow()
end

function M.show(new)
  if new and new ~= task then
    task = new
    task:subscribe("on_output_lines", vim.schedule_wrap(follow))
    task:subscribe("on_complete", vim.schedule_wrap(function() vim.schedule(follow) end))
  end
  if not task then return vim.notify("No run output yet") end
  local buf = task:get_bufnr()
  if buf then return open(buf) end
  -- Overseer cannot create its terminal while a float is current.
  if is_open() and api.nvim_get_current_win() == win then vim.cmd.wincmd("p") end
  task:subscribe("on_start", vim.schedule_wrap(function() M.show() end))
end

function M.toggle()
  if is_open() then close() else M.show() end
end

return M
