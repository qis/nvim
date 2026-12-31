-- Debugging with nvim-dap and dap-view. Loaded by "cmake".
return function(tools)
  local api, fn, uv = vim.api, vim.fn, vim.uv
  local dap = require("dap")
  local view = require("dap-view")
  local state = require("dap-view.state")
  require("ansi")

  for name, sign in pairs({
    Breakpoint         = { "", "#f7768e" },
    Stopped            = { "", "#7dcfff" },
    BreakpointRejected = { "", "#565f89" },
  }) do
    api.nvim_set_hl(0, "Dap" .. name .. "Sign", { fg = sign[2] })
    fn.sign_define("Dap" .. name, { text = sign[1], texthl = "Dap" .. name .. "Sign" })
  end

  view.setup({
    winbar = {
      sections = { "repl", "scopes", "threads", "breakpoints", "watches" },
      default_section = "repl",
      base_sections = { repl = { label = "View", keymap = "V" } },
    },
    windows = { size = 0.28, position = "below" },
    hover = { border = "rounded" },
    -- Only our keys and the session start open the debug window.
    follow_tab = false,
    auto_toggle = false,
  })
  local hover = require("dap-view.hover")
  local hover_win_options = hover.set_win_options
  hover.set_win_options = function(winnr)
    hover_win_options(winnr)
    vim.wo[winnr].wrap = false
  end
  -- Collapse a fresh hover when its only child is "(anonymous)".
  local hover_view = require("dap-view.hover.view")
  local show_hover = hover_view.show
  hover_view.show = function(bufnr)
    local fresh = not (state.hover_winnr and api.nvim_win_is_valid(state.hover_winnr))
    local result = show_hover(bufnr)
    local hovered = state.hovered_expression
    if fresh and hovered and hovered.expanded and hovered.response and hovered.response.variablesReference > 0 then
      local real = false
      for path, name in pairs(state.hover_path_to_name) do
        if vim.startswith(path, state.hover .. ".") and name ~= "(anonymous)" then
          real = true
          break
        end
      end
      if not real then
        hovered.expanded = false
        result = show_hover(bufnr)
      end
    end
    return result
  end
  -- Watches fetch children for the icon, then start collapsed; Enter expands them.
  local watches = require("dap-view.watches.eval")
  local evaluate_watch = watches.evaluate_expression
  watches.evaluate_expression = function(expression, default_expanded, id)
    local previous = state.watched_expressions[expression]
    local first = not previous or previous.pending
    evaluate_watch(expression, default_expanded, id)
    if first then
      local entry = state.watched_expressions[expression]
      if entry then entry.expanded = false end
    end
  end
  -- Fake tabs: keep the tab foregrounds, never a background block.
  for name, source in pairs({ Tab = "TabLine", TabSelected = "TabLineSel", TabFill = "TabLineFill" }) do
    local hl = api.nvim_get_hl(0, { name = source, link = false })
    api.nvim_set_hl(0, "NvimDapViewTab" .. name:sub(4), { fg = hl.fg, bold = name == "TabSelected" or nil })
  end

  -- The last view is remembered, so closing and opening keeps the selected section.
  local function show()
    if not (state.winnr and api.nvim_win_is_valid(state.winnr)) then
      require("editor").focus()
      view.open()
    end
  end

  local function map(lhs, rhs, desc)
    vim.keymap.set("n", lhs, rhs, { desc = desc })
  end

  for key, section in pairs({ v = "repl", s = "scopes", t = "threads", b = "breakpoints", w = "watches" }) do
    map("<Leader>v" .. key, function()
      view.close()
      state.current_section = section
      show()
    end, section)
  end

  map("<Leader>w", function()
    local expr = fn.expand("<cexpr>")
    if expr == "" then return vim.notify("No expression under the cursor") end
    show()
    vim.schedule(function()
      if state.watched_expressions[expr] then
        state.watched_expressions[expr] = nil
        require("dap-view.views").switch_to_view("watches")
      else
        view.add_expr(expr, true)
      end
    end)
  end, "Toggle Watcher")

  map("<Leader>b", dap.toggle_breakpoint, "Toggle Breakpoint")
  map("<Leader>sb", function() require("find").buffer_breakpoints() end, "Breakpoints")
  map("<Leader>sB", function() require("find").breakpoints() end, "All breakpoints")

  -- Breakpoints persist across sessions, keyed by absolute path.
  local breakpoints = require("dap.breakpoints")
  local store = fn.stdpath("state") .. "/dap-breakpoints.json"

  local function read_store()
    local ok, saved = pcall(function() return vim.json.decode(fn.readfile(store)[1]) end)
    return ok and saved or {}
  end

  local function restore(buf)
    for _, bp in ipairs(read_store()[api.nvim_buf_get_name(buf)] or {}) do
      breakpoints.set({
        condition = bp.condition,
        hit_condition = bp.hitCondition,
        log_message = bp.logMessage,
      }, buf, bp.line)
    end
  end

  api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, { callback = function(args) restore(args.buf) end })
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then restore(buf) end
  end

  -- Update the given files only; entries of files not loaded stay as they are.
  local function save(buffers)
    local saved, current = read_store(), breakpoints.get()
    for _, buf in ipairs(buffers) do
      local name = api.nvim_buf_get_name(buf)
      if name ~= "" and vim.bo[buf].buftype == "" and api.nvim_buf_is_loaded(buf) then
        saved[name] = current[buf] and vim.tbl_map(function(bp)
          return {
            line = bp.line,
            condition = bp.condition,
            hitCondition = bp.hitCondition,
            logMessage = bp.logMessage,
          }
        end, current[buf])
      end
    end
    fn.writefile({ next(saved) and vim.json.encode(saved) or "{}" }, store)
  end

  api.nvim_create_autocmd("VimLeavePre", {
    callback = function()
      save(api.nvim_list_bufs())
    end,
  })

  -- Closing a tab drops its breakpoints, so save them first.
  api.nvim_create_autocmd("BufUnload", {
    callback = function(args)
      if vim.v.exiting == vim.NIL then save({ args.buf }) end
    end,
  })

  -- Pausing. A pause arrives as an exception stop at an arbitrary address, often inside a system
  -- library (Windows: ntdll's DebugBreakPoint), so track it and look for a frame worth showing.
  local id = "cmake"
  local paused, last_thread, requested, pausing, remote

  local function readable(frame)
    local path = frame.source and frame.source.path
    return path and fn.filereadable(path) == 1 and path or nil
  end

  local function own(path)
    return vim.startswith(vim.fs.normalize(path), vim.fs.normalize(uv.cwd()) .. "/")
  end

  local function continue(session, thread)
    session:request("continue", { threadId = thread }, function() end)
  end

  dap.listeners.before.event_stopped[id] = function(session, body)
    -- stopOnEntry is false, so resume entry stops.
    if body.reason == "entry" then
      body.preserveFocusHint = true
      vim.schedule(function() continue(session, body.threadId) end)
    elseif requested then
      requested, pausing = false, body
      body.reason = "pause" -- not a crash
    end
  end

  -- Hide sources that do not exist here, and prefer the project's own files.
  -- Filtered here, before dap picks the frame to jump to.
  dap.listeners.before.stackTrace[id] = function(_, err, response)
    if err or not response then return end
    local frames = response.stackFrames or {}
    local any, ours = false, false
    for _, frame in ipairs(frames) do
      local path = readable(frame)
      any = any or path ~= nil
      ours = ours or (path ~= nil and own(path))
    end
    if pausing then
      -- No frame of ours: do not jump, search the other threads instead.
      if not ours then pausing.preserveFocusHint, remote = true, true end
      pausing = nil
    end
    if any then
      for _, frame in ipairs(frames) do
        local path = readable(frame)
        if not path or (ours and not own(path)) then frame.source = nil end
      end
    end
  end

  -- A pause with no project frame: ask the other threads, a few attempts.
  dap.listeners.after.stackTrace[id] = function(session, err)
    if err or not remote then return end
    remote = false
    local attempts, found = 0, false
    local function scan()
      attempts = attempts + 1
      require("dap.async").run(function()
        local failed, response = session:request("threads")
        if failed or not response then return end
        for _, thread in ipairs(response.threads or {}) do
          local e, stack = session:request("stackTrace", { threadId = thread.id, startFrame = 0, levels = 20 })
          local best
          for _, frame in ipairs(not e and stack and stack.stackFrames or {}) do
            local path = readable(frame)
            if path and own(path) then
              best = frame
              break
            end
            best = best or (path and frame)
          end
          if best then
            found = true
            thread.stopped, thread.frames = true, stack.stackFrames
            session.threads[thread.id] = thread
            session.stopped_thread_id = thread.id
            session:_frame_set(best)
            return
          end
        end
      end)
      if not found and attempts < 3 then vim.defer_fn(scan, 300) end
    end
    scan()
  end

  dap.listeners.after.event_stopped[id] = function(session, body)
    paused, last_thread = true, body.threadId
    local frame = session.current_frame
    local name = frame and frame.name and frame.name:lower() or ""
    -- A remote loader parks on a stub without source; resume it like an entry stop.
    if not pausing and (name:match("^dbg.*point$") or name:find("dbguiremotebreakin", 1, true)) then
      return continue(session, body.threadId)
    end
    -- A step can land in a frame without source: follow the stack instead.
    local file = api.nvim_buf_get_name(0)
    if file == "" or fn.filereadable(file) == 1 then return end
    session:request("stackTrace", { threadId = body.threadId, startFrame = 0, levels = 20 }, function(err, response)
      for _, candidate in ipairs(not err and response and response.stackFrames or {}) do
        if readable(candidate) then return session:_frame_set(candidate) end
      end
    end)
  end

  dap.listeners.after.event_initialized[id] = function()
    paused, last_thread = false, nil
    state.current_section = "repl"
    show()
  end
  dap.listeners.after.event_continued[id] = function() paused = false end
  dap.listeners.after.event_terminated[id] = function() paused = nil end
  dap.listeners.after.disconnect[id] = function() paused = nil end

  local function pause(session)
    local function request(thread)
      requested = true
      dap.pause(thread)
    end
    local _, any = next(session.threads or {})
    local thread = last_thread or (any and any.id)
    if thread then return request(thread) end
    session:request("threads", nil, function(err, response)
      if err or not response or #response.threads == 0 then
        return vim.notify("The adapter reports no threads to pause", vim.log.levels.WARN)
      end
      request(response.threads[1].id)
    end)
  end

  -- Debug, pause or continue.
  map("<F5>", function()
    local session = dap.session()
    if not session then
      if tools.get_configure_preset() == nil then return tools.select_configure_preset() end
      return tools.debug({})
    end
    show()
    local stopped = paused
    if stopped == nil then stopped = session.stopped_thread_id ~= nil end
    if stopped then dap.continue() else pause(session) end
  end)
  map("<S-F5>", dap.terminate)
  for key, step in pairs({ ["<F8>"] = "run_to_cursor", ["<F9>"] = "step_out", ["<F10>"] = "step_over",
    ["<F11>"] = "step_into" }) do
    map(key, function()
      show()
      dap[step]()
    end)
  end

  -- Projects may replace the adapter setup via res/nvim.lua.
  -- Without an override, use ACE's lldb-dap.
  local overrides = uv.cwd() .. "/res/nvim.lua"
  if uv.fs_stat(overrides) then
    dofile(overrides)
  else
    dap.adapters.lldb = {
      type = "executable",
      command = ace .. "/bin/lldb-dap",
    }
  end
end
