-- CMake
require("plugins.code")
require("plugins.code.cpp")

vim.cmd.packadd("plenary.nvim")
vim.cmd.packadd("nvim-dap")
vim.cmd.packadd("nvim-dap-view")
vim.cmd.packadd("cmake-tools.nvim")
vim.cmd.packadd("overseer.nvim")

local dap = require("dap")
local dapview = require("dap-view")
local cmake = require("cmake-tools")

vim.api.nvim_set_hl(0, "DapBreakpointSign", { fg = "#f7768e" })
vim.api.nvim_set_hl(0, "DapStoppedSign", { fg = "#7dcfff" })
vim.api.nvim_set_hl(0, "DapBreakpointRejectedSign", { fg = "#565f89" })
vim.fn.sign_define("DapBreakpoint", { text = "", texthl = "DapBreakpointSign", linehl = "", numhl = "" })
vim.fn.sign_define("DapStopped", { text = "", texthl = "DapStoppedSign", linehl = "", numhl = "" })
vim.fn.sign_define("DapBreakpointRejected", { text = "", texthl = "DapBreakpointRejectedSign", linehl = "", numhl = "" })

dapview.setup({
  winbar = {
    sections = { "repl", "scopes", "threads", "breakpoints", "watches" },
    default_section = "repl",
    base_sections = {
      repl = { label = "View", keymap = "V" },
    },
  },
  windows = { size = 0.28, position = "below" },
  -- Only our keys (F5/F8-F11, \vv/\vs/...) and the session lifecycle open the
  -- debug window; tabs and buffers never do.
  follow_tab = false,
  auto_toggle = false,
})

-- The winbar sections are tabs of their own: take the buffer tab colours but
-- never their backgrounds, which would paint a block over the window bar.
local function tab_fg(name)
  return vim.api.nvim_get_hl(0, { name = name, link = false }).fg
end

vim.api.nvim_set_hl(0, "NvimDapViewTab", { fg = tab_fg("BufferInactive") })
vim.api.nvim_set_hl(0, "NvimDapViewTabSelected", { fg = tab_fg("BufferCurrent"), bold = true })
vim.api.nvim_set_hl(0, "NvimDapViewTabFill", {})
vim.api.nvim_set_hl(0, "NvimDapViewTabSeparator", { fg = tab_fg("BufferInactive") })
vim.api.nvim_set_hl(0, "NvimDapViewTabSelectedSeparator", { fg = tab_fg("BufferCurrent") })

-- The debug window stays hidden once Esc closed it, even if some plugin
-- re-opens the window on a buffer switch; explicit opens clear the flag.
_G.dapview_hidden = false
_G.dapview_hidden_win = nil

-- Hiding keeps the existing window/buffer: reopening shows the same window
-- instead of building a fresh one on every buffer switch.
_G.dapview_show = function()
  local state = require("dap-view.state")
  local win = _G.dapview_hidden_win
  if win and vim.api.nvim_win_is_valid(win) then
    state.winnr = win
    _G.dapview_hidden_win = nil
    _G.dapview_hidden = false
    return true
  end
  return false
end

_G.dapview_hide = function()
  local state = require("dap-view.state")
  if state.winnr and vim.api.nvim_win_is_valid(state.winnr) then
    _G.dapview_hidden_win = state.winnr
    vim.api.nvim_win_hide(state.winnr)
    state.winnr = nil
  end
  _G.dapview_hidden = true
end

-- dap-view restores its window on SessionLoadPost unconditionally; once Esc
-- hid it, copying the view back would resurrect it (and can crash the REPL).
local vim_sessions = require("dap-view.vim-sessions")
local load_session_hook = vim_sessions.load_session_hook
vim_sessions.load_session_hook = function()
  -- Only restore on a real session load: when the view is hidden, restoring
  -- would resurrect it; when it is open, restoring would reset the section.
  local state = require("dap-view.state")
  if _G.dapview_hidden or (state.winnr and vim.api.nvim_win_is_valid(state.winnr)) then return end
  load_session_hook()
end

-- Open the debug window on a given view, and leave it with Esc.
for _, entry in ipairs({
  { "v", "repl" },
  { "s", "scopes" },
  { "t", "threads" },
  { "b", "breakpoints" },
  { "w", "watches" },
}) do
  vim.keymap.set("n", "<Leader>v" .. entry[1], function()
    require("dap-view.state").current_section = entry[2]
    if not _G.dapview_show() then
      _G.dapview_hidden = false
      dapview.open()
    end
  end)
end

-- Watch (or unwatch) the expression under the cursor.
vim.keymap.set("n", "<Leader>w", function()
  local expr = vim.fn.expand("<cexpr>")
  if expr == "" then
    vim.notify("No expression under the cursor", vim.log.levels.INFO)
    return
  end
  if not _G.dapview_show() then
    _G.dapview_hidden = false
    dapview.open()
  end
  vim.schedule(function()
    local state = require("dap-view.state")
    if state.watched_expressions[expr] then
      state.watched_expressions[expr] = nil
      require("dap-view.views").switch_to_view("watches")
    else
      dapview.add_expr(expr)
    end
  end)
end)


-- The REPL is a plain prompt buffer, so render lldb's ANSI codes in place:
-- strip them from the text being written and add highlights for the lines the
-- buffer reports as changed.
local sgr_ns = vim.api.nvim_create_namespace("plugins.cmake.dap-sgr")
local sgr_groups = {}
local sgr_queue = {}

local function sgr_colour(index)
  local normal = { "#565f89", "#f7768e", "#9ece6a", "#e0af68", "#7aa2f7", "#bb9af7", "#7dcfff", "#c0caf5" }
  local bright = { "#414868", "#ff7a93", "#b9f27c", "#ff9e64", "#7da6ff", "#bb9af7", "#0db9d7", "#c0caf5" }
  if index < 8 then
    return normal[index + 1]
  elseif index < 16 then
    return bright[index - 7]
  elseif index < 232 then
    local steps = { 0, 95, 135, 175, 215, 255 }
    local n = index - 16
    local r, g, b = math.floor(n / 36), math.floor(n % 36 / 6), n % 6
    return ("#%02x%02x%02x"):format(steps[r + 1], steps[g + 1], steps[b + 1])
  end
  local grey = 8 + (index - 232) * 10
  return ("#%02x%02x%02x"):format(grey, grey, grey)
end

local function sgr_apply(state, codes)
  local i = 1
  while i <= #codes do
    local code = codes[i]
    if code == 0 then
      state.fg, state.bg, state.bold, state.italic, state.underline = nil, nil, nil, nil, nil
    elseif code == 1 then
      state.bold = true
    elseif code == 3 then
      state.italic = true
    elseif code == 4 then
      state.underline = true
    elseif code == 22 then
      state.bold = nil
    elseif code == 23 then
      state.italic = nil
    elseif code == 24 then
      state.underline = nil
    elseif code >= 30 and code <= 37 then
      state.fg = sgr_colour(code - 30)
    elseif code == 39 then
      state.fg = nil
    elseif code >= 40 and code <= 47 then
      state.bg = sgr_colour(code - 40)
    elseif code == 49 then
      state.bg = nil
    elseif code >= 90 and code <= 97 then
      state.fg = sgr_colour(code - 90 + 8)
    elseif code >= 100 and code <= 107 then
      state.bg = sgr_colour(code - 100 + 8)
    elseif code == 38 or code == 48 then
      local value
      if codes[i + 1] == 5 then
        value, i = sgr_colour(codes[i + 2] or 0), i + 2
      elseif codes[i + 1] == 2 then
        value, i = ("#%02x%02x%02x"):format(codes[i + 2] or 0, codes[i + 3] or 0, codes[i + 4] or 0), i + 4
      end
      if code == 38 then
        state.fg = value
      else
        state.bg = value
      end
    end
    i = i + 1
  end
end

local function sgr_group(state)
  if not (state.fg or state.bg or state.bold or state.italic or state.underline) then
    return nil
  end
  local key = table.concat({
    state.fg or "", state.bg or "", state.bold or "", state.italic or "", state.underline or "",
  }, "|")
  if not sgr_groups[key] then
    sgr_groups[key] = "Sgr" .. #sgr_groups
    vim.api.nvim_set_hl(0, sgr_groups[key], {
      fg = state.fg,
      bg = state.bg,
      bold = state.bold,
      italic = state.italic,
      underline = state.underline,
    })
  end
  return sgr_groups[key]
end

local function sgr_parse(line)
  local text, spans, state, pos, done = "", {}, {}, 1, 0
  while true do
    local start, stop, params = line:find("\27%[([0-9;]*)m", pos)
    local chunk = line:sub(pos, start and start - 1 or nil)
    if chunk ~= "" then
      text = text .. chunk
      local group = sgr_group(state)
      if group then spans[#spans + 1] = { from = done, to = #text, group = group } end
      done = #text
    end
    if not start then break end
    sgr_apply(state, vim.tbl_map(tonumber, vim.split(params, ";", { trimempty = true })))
    pos = stop + 1
  end
  return text, spans
end

local repl = require("dap.repl")
local append = repl.append

local function attach(buffer)
  vim.api.nvim_buf_attach(buffer, false, {
    on_lines = function(_, buf, _, first, _, last)
      local spans = table.remove(sgr_queue, 1)
      if not spans then return end
      local text = table.concat(vim.api.nvim_buf_get_lines(buf, first, last, false), "\n")
      local breaks = {}
      for i = 1, #text do
        if text:sub(i, i) == "\n" then breaks[#breaks + 1] = i end
      end
      local function place(offset)
        local lines = 0
        for i, brk in ipairs(breaks) do
          if offset < brk then break end
          lines = i
        end
        if lines == 0 then return first, offset end
        return first + lines, offset - breaks[lines]
      end
      for _, span in ipairs(spans) do
        local start_row, start_col = place(span.from)
        local end_row, end_col = place(span.to)
        vim.api.nvim_buf_set_extmark(buf, sgr_ns, start_row, start_col, {
          end_line = end_row,
          end_col = end_col,
          hl_group = span.group,
        })
      end
    end,
  })
end

vim.api.nvim_create_autocmd("FileType", {
  pattern = "dap-repl",
  callback = function(args) attach(args.buf) end,
})

-- Keep the prompt line (the REPL's input) visible.
local function show_prompt(buf)
  local win = vim.fn.bufwinid(buf)
  if win == -1 then return end
  vim.api.nvim_win_set_cursor(win, { vim.api.nvim_buf_line_count(buf), 0 })
end

vim.api.nvim_create_autocmd("BufWinEnter", {
  pattern = "dap-repl",
  callback = function(args) show_prompt(args.buf) end,
})

repl.append = function(line, lnum, opts)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].filetype == "dap-repl" then
      vim.schedule(function() show_prompt(buf) end)
    end
  end
  if not line:find("\27%[") then return append(line, lnum, opts) end
  local text, spans = sgr_parse((line:gsub("\r\n", "\n"):gsub("\r", "")))
  sgr_queue[#sgr_queue + 1] = spans
  append(text, lnum, opts)
end


-- Breakpoints live per session, so remember them by absolute path and restore
-- them when the file is read.
local dap_breakpoints = require("dap.breakpoints")
local breakpoints_path = vim.fn.stdpath("state") .. "/dap-breakpoints.json"

local function save_breakpoints()
  local saved = {}
  for bufnr, breakpoints in pairs(dap_breakpoints.get()) do
    local name = vim.api.nvim_buf_get_name(bufnr)
    if name ~= "" then
      saved[name] = vim.tbl_map(function(bp)
        return {
          line = bp.line,
          condition = bp.condition,
          hitCondition = bp.hitCondition,
          logMessage = bp.logMessage,
        }
      end, breakpoints)
    end
  end
  vim.fn.writefile({ vim.json.encode(saved) }, breakpoints_path)
end

local function load_breakpoints(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" or vim.fn.filereadable(breakpoints_path) == 0 then return end
  local saved = vim.json.decode(table.concat(vim.fn.readfile(breakpoints_path), "\n"))
  for _, bp in ipairs(saved[name] or {}) do
    dap_breakpoints.set({
      condition = bp.condition,
      hit_condition = bp.hitCondition,
      log_message = bp.logMessage,
    }, bufnr, bp.line)
  end
end

vim.api.nvim_create_autocmd("VimLeavePre", { callback = save_breakpoints })
vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
  callback = function(args) load_breakpoints(args.buf) end,
})
-- The file given on the command line was read before this module loaded.
for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
  if vim.api.nvim_buf_is_loaded(bufnr) then load_breakpoints(bufnr) end
end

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
      vim.schedule(function() follow(buf, run.win) end)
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
    console = "internalConsole",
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

-- Build configuration. Multi-config generators need one picked explicitly
-- (Debug, Release, ...), single-config presets bake it into CMAKE_BUILD_TYPE.
local presets = require("cmake-tools.presets")

local function configure_preset()
  local cfg = cmake.get_config()
  if not cfg.configure_preset or not presets.exists(cfg.cwd) then return end
  return presets:parse(cfg.cwd):get_configure_preset(cfg.configure_preset)
end

local function build_configurations(preset)
  if not preset then return end
  -- cmake-tools reads the generator from the preset itself, so presets that
  -- inherit it are missed; CMake's own marker is the cache variable below.
  local declared = preset.cacheVariables and preset.cacheVariables.CMAKE_CONFIGURATION_TYPES
  local types = preset:get_build_configuration_types()
    or (declared and vim.split(declared, ";", { trimempty = true }))
  return types and #types > 0 and types or nil
end

local function refresh_configuration()
  local preset = configure_preset()
  _G.cmake_preset = preset and (preset.displayName or preset.name) or nil
  _G.cmake_preset_name = preset and preset.name or nil
  local types = build_configurations(preset)
  _G.cmake_config = nil
  if types and vim.tbl_contains(types, cmake.get_config().build_type or "") then
    _G.cmake_config = cmake.get_config().build_type
  end
end

local function select_build_configuration(types, after)
  vim.ui.select(types, { prompt = "Select build configuration" }, vim.schedule_wrap(function(choice)
    if choice then cmake.get_config().build_type = choice end
    refresh_configuration()
    if after then after(choice) end
  end))
end

-- forward declarations: the preset overrides below use these at runtime
local refresh_compile_commands
local restart_lsp

-- cmake-tools' own build type list comes from cmake-variants files, so for
-- multi-config presets use the preset's configurations and accept them as
-- debuggable.
local variants = require("cmake-tools.variants")
local debuggable = variants.debuggable
variants.debuggable = function(variant, cwd)
  local types = build_configurations(configure_preset())
  if types and vim.tbl_contains(types, variant) then return true end
  return debuggable(variant, cwd)
end

local Result = require("cmake-tools.result")
local Types = require("cmake-tools.types")
local select_build_type = cmake.select_build_type
cmake.select_build_type = function(callback)
  local types = build_configurations(configure_preset())
  if not types then return select_build_type(callback) end
  callback = callback or function(result)
    if result:is_ok() then cmake.generate({ bang = false, fargs = {} }, nil) end
  end
  select_build_configuration(types, function(choice)
    if choice then callback(Result:new(Types.SUCCESS, nil, nil)) end
  end)
end

local select_configure_preset = cmake.select_configure_preset
cmake.select_configure_preset = function(callback)
  local before = cmake.get_config().build_type
  select_configure_preset(function(result)
    local types = build_configurations(configure_preset())
    if callback then
      callback(result)
    elseif result:is_ok() then
      cmake.generate({ bang = false, fargs = {} }, nil)
    end
    -- generate() re-derives the build type from the preset, so restore after it
    if types and before and vim.tbl_contains(types, before) then
      cmake.get_config().build_type = before
    end
    refresh_configuration()
    refresh_compile_commands()
    if types and not (before and vim.tbl_contains(types, before)) then
      select_build_configuration(types)
    end
    restart_lsp({ "clangd" })
  end)
end

refresh_configuration()

-- clangd only needs a restart when the build tree it reads changed: another
-- build directory or config, or build artifacts newer than the last restart.
local function build_directory()
  local dir = cmake.get_config().build_directory
  if not dir then return end
  return type(dir) == "string" and dir or dir.filename
end

-- Point clangd at the filtered database once: the path is fixed, so the client
-- command line stays valid for the whole session.
local function apply_compile_commands_dir()
  local current = vim.lsp.config and vim.lsp.config["clangd"]
  if type(current) ~= "table" or type(current.cmd) ~= "table" then return end
  local cmd = {}
  for _, arg in ipairs(current.cmd) do
    if not arg:match("^--compile-commands-dir=") then cmd[#cmd + 1] = arg end
  end
  if _G.cmake_compile_commands then
    cmd[#cmd + 1] = "--compile-commands-dir=" .. _G.cmake_compile_commands
  end
  -- Reassign the whole config: writing into the cached table does not
  -- invalidate nvim's resolved LSP config, so the restarted client would keep
  -- the old command line (and therefore the old compile_commands.json).
  local cfg = vim.deepcopy(current)
  cfg.cmd = cmd
  vim.lsp.config["clangd"] = cfg
end

local function filter_compile_commands()
  -- cmake keeps the multi-config database in the build tree; find it because
  -- build_directory may still hold an unexpanded preset variable.
  local options = require("cmake-tools.const").cmake_compile_commands_options
  local target = options.target
  if type(target) == "function" then target = target() end
  if not vim.startswith(target, "/") then target = vim.fs.joinpath(vim.uv.cwd(), target) end
  local destination = target .. "/compile_commands.json"

  -- The raw database lives in the build tree; the target may already hold a
  -- filtered copy from a previous session, which must not become the source.
  local candidates = vim.fs.find("compile_commands.json", {
    path = vim.uv.cwd(),
    type = "file",
    limit = math.huge,
  })
  candidates = vim.tbl_filter(function(path)
    return vim.fs.normalize(path) ~= vim.fs.normalize(destination)
  end, candidates)
  local dir = build_directory()
  if dir and vim.fn.filereadable(dir .. "/compile_commands.json") == 1 then
    table.insert(candidates, 1, dir .. "/compile_commands.json")
  end
  local source, best = nil, 0
  for _, path in ipairs(candidates) do
    local ok, entries = pcall(function()
      return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
    end)
    if ok and type(entries) == "table" and #entries > best then
      source, best = path, #entries
    end
  end
  if not source then return end
  vim.fn.mkdir(target, "p")
  local ok, entries = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(source), "\n"))
  end)
  if not ok or type(entries) ~= "table" then return end
  local config = cmake.get_config().build_type
  local filtered = {}
  for _, entry in ipairs(entries) do
    local cmd = entry.command or table.concat(entry.arguments or {}, " ")
    if not cmd:find("-DCMAKE_INTDIR=", 1, true)
      or (config and cmd:find('-DCMAKE_INTDIR=\\"' .. config .. '\\"', 1, true)) then
      filtered[#filtered + 1] = entry
    end
  end
  -- Same destination cmake-tools copies to, so .clangd's CompilationDatabase
  -- and clangd's own discovery both see the filtered entries.
  local staging = destination .. ".new"
  local file = io.open(staging, "w")
  if not file then return end
  file:write(vim.json.encode(filtered))
  file:close()
  assert(vim.uv.fs_rename(staging, destination))
  _G.cmake_compile_commands = target
end

refresh_compile_commands = function()
  _G.cmake_compile_commands = nil
  filter_compile_commands()
end

-- cmake-tools would copy the raw database where clangd can find it; write the
-- filtered one instead, so the file clangd reads is never the multi-config one.
cmake.copy_compile_commands = function()
  filter_compile_commands()
end

refresh_compile_commands()

-- clangd waits for this module in CMake projects: the session (configure
-- preset, build configuration) is restored by cmake.setup above and the
-- filtered database is on disk, so attach it now.
if vim.lsp.config and vim.lsp.config["clangd"] then
  apply_compile_commands_dir()
  vim.lsp.enable("clangd")
end

restart_lsp = function(names)
  for _, client in ipairs(vim.lsp.get_clients()) do
    if vim.tbl_contains(names, client.name) then client:stop() end
  end
  vim.lsp.enable(names)
end

local build = cmake.build
cmake.build = function(opts, on_finish)
  build(opts, function(...)
    refresh_configuration()
    refresh_compile_commands()
    restart_lsp({ "clangd" })
    if on_finish then on_finish(...) end
  end)
end

vim.keymap.set("t", "<C-Up>", "<C-\\><C-n><C-y>")
vim.keymap.set("t", "<C-Down>", "<C-\\><C-n><C-e>")

-- Pause. A pause arrives as an exception stop at an arbitrary PC, usually in
-- libc, so remember the thread and whether the debuggee is currently stopped.
local paused = nil
local pause_requested = false
local pause_body = nil
local pause_remote = false

dap.listeners.before.event_stopped["plugins.cmake"] = function(session, body)
  -- Entry stops (lldb's DebugBreakPoint) have no source to jump to; resume them,
  -- the session is configured with stopOnEntry = false.
  if body.reason == "entry" then
    body.preserveFocusHint = true
    vim.schedule(function()
      session:request("continue", { threadId = body.threadId }, function() end)
    end)
    return
  end
  if not pause_requested then return end
  pause_requested = false
  pause_body = body
  -- A pause is reported as an exception stop; do not treat it as a crash.
  body.reason = "pause"
end

local function own_path(path)
  return vim.startswith(vim.fs.normalize(path), vim.fs.normalize(vim.uv.cwd()) .. "/")
end

local function readable_path(frame)
  local path = frame.source and frame.source.path
  if path and vim.fn.filereadable(path) == 1 then return path end
end

-- Stubs such as ntdll's DebugBreakPoint report paths that do not exist here, so
-- hide unreadable sources and let nvim-dap jump to the first frame it can open.
dap.listeners.before.stackTrace["plugins.cmake"] = function(_, err, response)
  if err or not response then return end
  local frames = response.stackFrames or {}
  local readable, own = false, false
  for _, frame in ipairs(frames) do
    local path = readable_path(frame)
    if path then
      readable = true
      own = own or own_path(path)
    end
  end
  if pause_body then
    -- Windows pauses stop inside ntdll's DebugBreakPoint with no frame of ours
    -- on the stack: keep the sources, nvim-dap warns about nil ones even when
    -- it does not jump, and just suppress the jump.
    if not own then
      pause_body.preserveFocusHint = true
      pause_remote = true
    end
    pause_body = nil
  end
  if readable then
    for _, frame in ipairs(frames) do
      local path = readable_path(frame)
      -- Prefer this project's own files over headers and libraries.
      if not path or (own and not own_path(path)) then frame.source = nil end
    end
  end
end

-- A pause whose stopped thread has no frame of ours: the interrupt came from
-- an injected thread, so look through the other threads one at a time.
dap.listeners.after.stackTrace["plugins.cmake"] = function(session, err)
  if err or not pause_remote then return end
  pause_remote = false

  local attempt = 0
  local function scan()
    local picked = false
    attempt = attempt + 1
    require("dap.async").run(function()
      local threads_err, threads = session:request("threads")
      if threads_err or not threads then return end
      for _, thread in ipairs(threads.threads or {}) do
        local stack_err, resp =
          session:request("stackTrace", { threadId = thread.id, startFrame = 0, levels = 20 })
        if not stack_err and resp then
          local candidate
          for _, frame in ipairs(resp.stackFrames or {}) do
            local path = readable_path(frame)
            if path and own_path(path) then
              candidate = frame
              break
            end
            if path and not candidate then candidate = frame end
          end
          if candidate then
            picked = true
            thread.stopped, thread.frames = true, resp.stackFrames
            session.threads[thread.id] = thread
            session.stopped_thread_id = thread.id
            session:_frame_set(candidate)
            return
          end
        end
      end
    end)
    if not picked and attempt < 3 then vim.defer_fn(scan, 300) end
  end
  scan()
end

dap.listeners.after.event_initialized["plugins.cmake"] = function()
  paused = false
  require("dap-view.state").current_section = "repl"
end
dap.listeners.after.event_continued["plugins.cmake"] = function() paused = false end
dap.listeners.after.event_terminated["plugins.cmake"] = function() paused = nil end
dap.listeners.after.disconnect["plugins.cmake"] = function() paused = nil end

local last_thread = nil

dap.listeners.after.event_stopped["plugins.cmake"] = function(session, body)
  paused = true
  last_thread = body.threadId
  local was_pause = pause_body ~= nil
  -- The remote loader parks on a stub that has no source at all; resume it like
  -- an entry stop instead of jumping nowhere.
  local frame = session.current_frame
  local name = frame and frame.name and frame.name:lower() or ""
  local stub = name:match("^dbg.*point$") or name:find("dbguiremotebreakin", 1, true)
  if stub and not was_pause then
    session:request("continue", { threadId = body.threadId }, function() end)
    return
  end
  -- A step can land in a frame without a source: follow the stack instead.
  local file = vim.api.nvim_buf_get_name(0)
  if file == "" or vim.fn.filereadable(file) == 1 then return end
  session:request("stackTrace", { threadId = body.threadId, startFrame = 0, levels = 20 }, function(err, resp)
    if err or not resp or not resp.stackFrames then return end
    for _, frame in ipairs(resp.stackFrames) do
      local path = frame.source and frame.source.path
      if path and vim.fn.filereadable(path) == 1 then
        session:_frame_set(frame)
        return
      end
    end
  end)
end

-- Re-open the debug window (keeping its remembered view) when stepping.
local function debug_window()
  local state = require("dap-view.state")
  if not (state.winnr and vim.api.nvim_win_is_valid(state.winnr)) then
    if not _G.dapview_show() then
      _G.dapview_hidden = false
      dapview.open()
    end
  end
end

-- Debug/Continue
vim.keymap.set("n", "<F5>", function()
  local session = dap.session()
  if session then
    debug_window()
    local stopped = paused
    if stopped == nil then stopped = session.stopped_thread_id ~= nil end
    if stopped then
      dap.continue()
    else
      local thread = last_thread
      if not thread then
        for _, t in pairs(session.threads or {}) do
          thread = t.id
          break
        end
      end
      if thread then
        pause_requested = true
        dap.pause(thread)
      else
        session:request("threads", nil, function(err, resp)
          if err or not resp or #resp.threads == 0 then
            vim.notify("The adapter reports no threads to pause", vim.log.levels.WARN)
            return
          end
          pause_requested = true
          dap.pause(resp.threads[1].id)
        end)
      end
    end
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
vim.keymap.set("n", "<F8>", function() debug_window(); dap.run_to_cursor() end)
vim.keymap.set("n", "<F9>", function() debug_window(); dap.step_out() end)
vim.keymap.set("n", "<F10>", function() debug_window(); dap.step_over() end)
vim.keymap.set("n", "<F11>", function() debug_window(); dap.step_into() end)

-- Navigation
vim.keymap.set("n", "<F12>", function() vim.lsp.buf.definition() end)
vim.keymap.set("n", "<S-F12>", function() require("fzf-lua").lsp_references() end)

-- Configure
vim.keymap.set("n", "<Leader>b", function() dap.toggle_breakpoint() end)
vim.keymap.set("n", "<Leader>cc", function()
  cmake.generate({ bang = false, fargs = {} })
end)
vim.keymap.set("n", "<Leader>cr", function()
  cmake.clean()
end)
vim.keymap.set("n", "<Leader>cR", function()
  cmake.build({ bang = true })
end)
vim.keymap.set("n", "<Leader>cd", function() cmake.debug({}) end)

vim.keymap.set("n", "<Leader>cb", function() cmake.build() end)
vim.keymap.set("n", "<Leader>cB", function() cmake.build({ fargs = { "all" } }) end)
vim.keymap.set("n", "<Leader>cC", function() cmake.select_configure_preset() end)
vim.keymap.set("n", "<Leader>cs", function()
  local types = build_configurations(configure_preset())
  if not types then
    vim.notify("Build configuration needs a multi-config preset", vim.log.levels.INFO)
    return
  end
  select_build_configuration(types, function(choice)
    -- Regenerate so compile_commands.json describes the chosen configuration.
    if choice then
      cmake.generate({ bang = false, fargs = {} }, function(result)
        -- generate() re-derives the build type from the preset, which would
        -- silently switch back to the preset default (Debug).
        cmake.get_config().build_type = choice
        refresh_configuration()
        refresh_compile_commands()
        if result:is_ok() then restart_lsp({ "clangd" }) end
      end)
    end
  end)
end)
vim.keymap.set("n", "<Leader>cS", function() cmake.select_build_target(false) end)
vim.keymap.set("n", "<Leader>ct", function() cmake.select_launch_target(false) end)
vim.keymap.set("n", "<Leader>cl", function()
  local target = cmake.get_launch_target()
  cmake.run(target and { target = target } or {})
end)
vim.keymap.set("n", "<Leader>cx", function()
  restart_lsp({ "clangd" })
  vim.notify("clangd restarted", vim.log.levels.INFO)
end)
vim.keymap.set("n", "<Leader>x", function()
  if dap.session() then dap.terminate() end
  cmake.stop_executor()
  cmake.stop_runner()
end)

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
      dapview.open()
    end,
  }
end

return M
