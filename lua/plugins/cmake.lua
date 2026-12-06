-- CMake
require("plugins.code")
require("plugins.code.cpp")

vim.cmd.packadd("plenary.nvim")
vim.cmd.packadd("nvim-nio")
vim.cmd.packadd("nvim-dap")
vim.cmd.packadd("nvim-dap-ui")
vim.cmd.packadd("cmake-tools.nvim")
vim.cmd.packadd("overseer.nvim")

local dap = require("dap")
local dapui = require("dapui")
local cmake = require("cmake-tools")

vim.api.nvim_set_hl(0, "DapBreakpointSign", { fg = "#f7768e" })
vim.api.nvim_set_hl(0, "DapStoppedSign", { fg = "#7dcfff" })
vim.api.nvim_set_hl(0, "DapBreakpointRejectedSign", { fg = "#565f89" })
vim.fn.sign_define("DapBreakpoint", { text = "", texthl = "DapBreakpointSign", linehl = "", numhl = "" })
vim.fn.sign_define("DapStopped", { text = "", texthl = "DapStoppedSign", linehl = "", numhl = "" })
vim.fn.sign_define("DapBreakpointRejected", { text = "", texthl = "DapBreakpointRejectedSign", linehl = "", numhl = "" })

dapui.setup({
  layouts = {
    {
      elements = {
        { id = "scopes",      size = 0.25 },
        { id = "breakpoints", size = 0.25 },
        { id = "stacks",      size = 0.25 },
        { id = "watches",     size = 0.25 },
      },
      size = 40,
      position = "left",
    },
    {
      elements = {
        { id = "console", size = 0.5 },
        { id = "repl",    size = 0.5 },
      },
      size = 10,
      position = "bottom",
    },
  },
  floating = {
    border = "rounded",
  },
})
dap.listeners.after.event_initialized["dapui_config"] = function() dapui.open() end
dap.listeners.before.event_terminated["dapui_config"] = function() dapui.close() end
dap.listeners.before.event_exited["dapui_config"] = function() dapui.close() end

-- Run output
local M = {}
local run = { task = nil, win = nil }
local float = require("plugins.core").float

local function bottom_line(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local bottom = #lines
  while bottom > 1 and lines[bottom] == "" do
    bottom = bottom - 1
  end
  return bottom
end

local function follow(buf, win)
  if not win or not vim.api.nvim_win_is_valid(win) then return end
  if vim.api.nvim_win_get_buf(win) ~= buf then return end
  vim.api.nvim_win_set_cursor(win, { bottom_line(buf), 0 })
end

function M.show_run(task)
  if task and task ~= run.task then
    run.task = task
    task:subscribe("on_output_lines", vim.schedule_wrap(function()
      local buf = task:get_bufnr()
      if buf then follow(buf, run.win) end
    end))
    task:subscribe("on_complete", vim.schedule_wrap(function()
      local buf = task:get_bufnr()
      if not buf or not vim.api.nvim_buf_is_valid(buf) then return end
      vim.schedule(function()
        local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
        for i = #lines, 1, -1 do
          if lines[i]:match("^%[Process exited %d+%]$") then
            vim.api.nvim_buf_set_lines(buf, i - 1, i, false, {})
            break
          end
        end
        follow(buf, run.win)
      end)
    end))
  end

  if not run.task then
    return vim.notify("No run output yet", vim.log.levels.INFO)
  end
  local buf = run.task:get_bufnr()
  if not buf then
    -- Overseer refuses to build its terminal grid while the current window is
    -- a float, so step out before the task starts and come back in on_start.
    if run.win and vim.api.nvim_win_is_valid(run.win) and vim.api.nvim_get_current_win() == run.win then
      vim.cmd("wincmd p")
    end
    return run.task:subscribe("on_start", vim.schedule_wrap(function() M.show_run() end))
  end

  if not (run.win and vim.api.nvim_win_is_valid(run.win)) then
    run.win = float(buf, true)
    for name, value in pairs({
      number = false,
      relativenumber = false,
      signcolumn = "no",
      foldcolumn = "0",
      cursorline = false,
      spell = false,
    }) do
      vim.api.nvim_set_option_value(name, value, { scope = "local", win = run.win })
    end
    vim.keymap.set("t", "<Esc>", "<C-\\><C-n>", { buffer = buf })
    for _, key in ipairs({ "i", "a", "I", "A", "o", "O", "s", "S", "R", "C" }) do
      vim.keymap.set("n", key, "<Nop>", { buffer = buf })
    end
    vim.api.nvim_create_autocmd("CursorMoved", {
      buffer = buf,
      callback = function()
        if not (run.win and vim.api.nvim_win_is_valid(run.win)) then return end
        if vim.api.nvim_get_current_win() ~= run.win then return end
        local bottom = bottom_line(buf)
        if vim.api.nvim_win_get_cursor(run.win)[1] > bottom then
          vim.api.nvim_win_set_cursor(run.win, { bottom, 0 })
        end
      end,
    })
  else
    vim.api.nvim_win_set_buf(run.win, buf)
    vim.api.nvim_set_current_win(run.win)
  end
  follow(buf, run.win)
end

vim.keymap.set("n", "<Leader>t", function()
  if run.win and vim.api.nvim_win_is_valid(run.win) then
    vim.api.nvim_win_close(run.win, true)
    run.win = nil
    return
  end
  M.show_run()
end)

cmake.setup({
  cmake_executable = ace .. "/bin/cmake",
  ctest_executable = ace .. "/bin/ctest",
  cmake_use_presets = "always",
  cmake_compile_commands_options = {
    action = "copy",
    target = "build",
  },
  cmake_executor = {
    opts = {
      auto_close_when_success = false,
      show = "always",
      position = "belowright",
      size = 10,
    },
  },
  cmake_runner = {
    name = "overseer",
    opts = {
      on_new_task = function(task) M.show_run(task) end,
      new_task_opts = {
        strategy = { "jobstart", wrap_opts = { stdin = "null" } },
      },
    },
  },
  cmake_dap_configuration = {
    type = "lldb",
    request = "launch",
    stopOnEntry = false,
    runInTerminal = false,
  },
})

if cmake.get_build_preset() == nil then
  cmake.get_config().build_preset = "None"
end
if cmake.get_build_target() == nil then
  cmake.get_config().build_target = { "all" }
end

local build = cmake.build
cmake.build = function(opts, on_finish)
  build(opts, function(...)
    for _, client in ipairs(vim.lsp.get_clients({ name = "clangd" })) do
      client:stop()
    end
    vim.lsp.enable("clangd")
    if on_finish then on_finish(...) end
  end)
end

vim.keymap.set("t", "<C-Up>", "<C-\\><C-n><C-y>")
vim.keymap.set("t", "<C-Down>", "<C-\\><C-n><C-e>")

-- Quickfix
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

-- Debug/Continue
vim.keymap.set("n", "<F5>", function()
  if dap.session() then
    dap.continue()
  else
    if cmake.get_configure_preset() == nil then
      cmake.select_configure_preset()
    else
      cmake.debug({})
    end
  end
end)

vim.keymap.set("n", "<S-F5>", function() dap.terminate() end)

-- Launch
vim.keymap.set("n", "<F6>", function()
  local target = cmake.get_launch_target()
  if target then
    cmake.run({ target = target })
  else
    cmake.run({})
  end
end)

-- Build
vim.keymap.set("n", "<F7>", function()
  cmake.build()
end)

vim.keymap.set("n", "<S-F7>", function()
  cmake.build({ target = "all" })
end)

-- Debug
vim.keymap.set("n", "<F8>", function() dap.run_to_cursor() end)
vim.keymap.set("n", "<F9>", function() dap.step_out() end)
vim.keymap.set("n", "<F10>", function() dap.step_over() end)
vim.keymap.set("n", "<F11>", function() dap.step_into() end)

-- Navigation
vim.keymap.set("n", "<F12>", function() vim.lsp.buf.definition() end)
vim.keymap.set("n", "<S-F12>", function() require("fzf-lua").lsp_references() end)

-- Configure
vim.keymap.set("n", "<Leader>b", function() dap.toggle_breakpoint() end)
vim.keymap.set("n", "<Leader>cc", function()
  cmake.generate({ bang = false, fargs = {} })
end)
vim.keymap.set("n", "<Leader>cr", function()
  cmake.clean(function()
    cmake.build()
  end)
end)

vim.keymap.set("n", "<Leader>cb", function() cmake.build() end)
vim.keymap.set("n", "<Leader>csc", function() cmake.select_configure_preset() end)
vim.keymap.set("n", "<Leader>csb", function() cmake.select_build_target(false) end)
vim.keymap.set("n", "<Leader>csd", function() cmake.select_launch_target(false) end)
vim.keymap.set("n", "<Leader>x", function()
  if dap.session() then dap.terminate() end
  cmake.stop_executor()
  cmake.stop_runner()
end)

require("which-key").add({
  { "<Leader>c",   group = "CMake 󰅂" },
  { "<Leader>cs",  group = "Select 󰅂" },
  { "<Leader>csc", desc  = "Configuration" },
  { "<Leader>csb", desc  = "Build Target" },
  { "<Leader>csd", desc  = "Debug Target" },
  { "<Leader>cc",  desc  = "Configure" },
  { "<Leader>cr",  desc  = "Clean Build" },
  { "<Leader>cb",  desc  = "Build" },
  { "<Leader>t",   desc  = "Output" },
  { "<Leader>x",   desc  = "Stop" },
})

_G.cmake = cmake

-- Load project-specific overrides.
local project_file = vim.uv.cwd() .. "/res/nvim.lua"
if vim.uv.fs_stat(project_file) then
  dofile(project_file)
else
  dap.adapters.lldb = {
    type = "executable",
    command = os.getenv("ACE") .. "/bin/lldb-dap",
    enrich_config = function(config, on_config)
      on_config(config)
      dapui.open()
    end,
  }
end

return M
