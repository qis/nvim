-- Floating windows: the shell, and the base for program output.
local api = vim.api
local M = {}
local shell = {}

function M.float(buf)
  local width, height = math.floor(vim.o.columns * 0.9), math.floor(vim.o.lines * 0.9)
  local win = api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    border = "rounded",
    style = "minimal",
  })
  -- A float must keep its own buffer; otherwise :edit and pickers would replace it.
  vim.wo[win].winfixbuf = true
  return win
end

local function close()
  if shell.win and api.nvim_win_is_valid(shell.win) then
    api.nvim_win_close(shell.win, true)
    shell.win = nil
    return true
  end
end

function M.shell()
  if close() then return end
  local start = not (shell.buf and api.nvim_buf_is_valid(shell.buf))
  if start then
    shell.buf = api.nvim_create_buf(false, false)
    vim.keymap.set("t", "<Esc>", "<C-\\><C-n>", { buffer = shell.buf })
  end
  shell.win = M.float(shell.buf)
  if start then
    local buf = shell.buf
    vim.fn.jobstart(vim.o.shell, {
      term = true,
      on_exit = vim.schedule_wrap(function()
        close()
        if api.nvim_buf_is_valid(buf) then api.nvim_buf_delete(buf, { force = true }) end
      end),
    })
  end
  vim.cmd.startinsert()
end

return M
