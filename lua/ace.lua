-- ACE tooling: shared lldb-dap adapter setup and cmake runner hooks.
local path = vim.env.ACE or "/opt/ace"
local M = {}

function M.path()
  return path
end

M.command_keys = {
  "initCommands",
  "preRunCommands",
  "launchCommands",
  "attachCommands",
  "postRunCommands",
  "stopCommands",
  "exitCommands",
  "terminateCommands",
}

-- Prefix commands with "?"; a leading "!" keeps the command unquiet.
local function quiet(command)
  local prefix = "?"
  local first = command:sub(1, 1)
  if first == "?" then
    prefix, command = "?", command:sub(2)
  elseif first == "!" then
    prefix, command = "", command:sub(2)
  end
  if not command:find("^command source %-s ") then
    command = command:gsub("^command source ", "command source -s false ", 1)
  end
  return prefix .. command
end

function M.quiet_commands(commands, prepend)
  if type(commands) == "function" then
    return function() return M.quiet_commands(commands(), prepend) end
  end
  local result = {}
  if prepend then result[#result + 1] = quiet(prepend) end
  for _, command in ipairs(type(commands) == "table" and commands or {}) do
    if type(command) == "string" then result[#result + 1] = quiet(command) end
  end
  if #result == 0 and not prepend then return commands end
  return result
end

function M.remote_root(cwd)
  local remote = vim.env.REMOTE
  if remote and remote ~= "" then return remote end
  cwd = cwd or vim.uv.cwd()
  if vim.fn.executable("wslpath") == 1 then
    local result = vim.fn.system({ "wslpath", "-w", cwd })
    if vim.v.shell_error == 0 then return (result:gsub("%s+$", "")) end
  end
  return cwd
end

local enrich_hooks, run_hooks = {}, {}

function M.on_enrich(hook)
  enrich_hooks[#enrich_hooks + 1] = hook
end

function M.on_run(hook)
  run_hooks[#run_hooks + 1] = hook
end

function M.setup_adapter()
  local dap = require("dap")
  dap.listeners.before.event_output["ace"] = function(_, body)
    if
      body.output
      and (
        body.output:find("^Executable binary set to '.*' %([^)]+%)%.")
        or body.output:find("^Executing commands in '.*'%.")
      )
    then
      body.category = "telemetry"
    end
  end
  dap.adapters.lldb = {
    type = "executable",
    command = path .. "/bin/lldb-dap",
    enrich_config = function(config, on_config)
      for _, hook in ipairs(enrich_hooks) do hook(config) end
      for _, key in ipairs(M.command_keys) do
        config[key] = M.quiet_commands(
          config[key],
          key == "initCommands" and "settings set interpreter.echo-commands false" or nil
        )
      end
      on_config(config)
    end,
  }
end

function M.wrap_run(tools)
  local run = tools.run
  local const = require("cmake-tools.const")
  local project = vim.fn.fnamemodify(vim.uv.cwd(), ":t")
  tools.run = function(opts, callback)
    opts = opts or {}
    local preset = tools.get_configure_preset() or ""
    const.cmake_runner.opts.new_task_opts = const.cmake_runner.opts.new_task_opts or {}
    const.cmake_runner.opts.new_task_opts.name =
      preset ~= "" and (project .. " (" .. preset .. ")") or nil
    local next_run = run
    for i = #run_hooks, 1, -1 do
      local hook, downstream = run_hooks[i], next_run
      next_run = function(o, cb) return hook(downstream, o, cb) end
    end
    return next_run(opts, callback)
  end
end

return M
