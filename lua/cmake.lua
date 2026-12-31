-- CMake projects: configure, build, run, and keep clangd in step with the build configuration.
for _, plugin in ipairs({ "plenary.nvim", "nvim-dap", "nvim-dap-view", "overseer.nvim", "cmake-tools.nvim" }) do
  vim.cmd.packadd(plugin)
end

local uv = vim.uv
local ace = require("ace")
local lsp = require("lsp")
local tools = require("cmake-tools")
local presets = require("cmake-tools.presets")
local variants = require("cmake-tools.variants")
local output = require("run")
local Result = require("cmake-tools.result")
local Types = require("cmake-tools.types")

local M = {} -- M.preset, M.preset_label, M.config

tools.setup({
  cmake_command = ace.path() .. "/bin/cmake",
  ctest_command = ace.path() .. "/bin/ctest",
  cmake_use_preset = true,
  cmake_compile_commands_options = { action = "copy", target = "build" },
  cmake_executor = {
    name = "quickfix",
    opts = { auto_close_when_success = false, show = "always", position = "belowright", size = 10 },
  },
  cmake_runner = {
    name = "overseer",
    opts = {
      on_new_task = output.show,
      new_task_opts = { strategy = { "jobstart", wrap_opts = { stdin = "null" } } },
    },
  },
  cmake_dap_configuration = {
    type = "lldb",
    request = "launch",
    console = "internalConsole",
    stopOnEntry = false,
    runInTerminal = false,
  },
})

-- cmake-tools' selectors go through vim.ui.select; load the fzf popup for them.
require("find")
local settings = tools.get_config
local database = (settings().cwd or uv.cwd()) .. "/build"

-- Interface libraries are compile-feature wrappers, not buildable targets.
local config = tools.get_config()
local build_targets = config.build_targets
config.build_targets = function(self)
  local result = build_targets(self)
  if result.code == Types.SUCCESS then
    local data = result.data
    for i = #data.targets, 1, -1 do
      if (data.display_targets[i] or ""):match("%(interface library%)$") then
        for _, key in ipairs({ "targets", "display_targets", "paths", "abs_paths" }) do
          if data[key] then table.remove(data[key], i) end
        end
      end
    end
  end
  return result
end
-- cmake-tools wants a preset and a target before the first configure.
if tools.get_build_preset() == nil then settings().build_preset = "None" end
if tools.get_build_target() == nil then settings().build_target = { "all" } end

-- Build configuration: multi-config presets need one picked, single-config presets bake it in.
local function configure_preset()
  local cfg = settings()
  if cfg.configure_preset and presets.exists(cfg.cwd) then
    return presets:parse(cfg.cwd):get_configure_preset(cfg.configure_preset)
  end
end

local function configurations()
  local preset = configure_preset()
  if not preset then return end
  -- cmake-tools misses presets that inherit the generator, so read the cache variable too.
  local declared = preset.cacheVariables and preset.cacheVariables.CMAKE_CONFIGURATION_TYPES
  local types = preset:get_build_configuration_types()
    or (declared and vim.split(declared, ";", { trimempty = true }))
  return types and #types > 0 and types or nil
end

local function refresh()
  local preset, types = configure_preset(), configurations()
  M.preset = preset and preset.name
  M.preset_label = preset and (preset.displayName or preset.name)
  M.config = types and vim.tbl_contains(types, settings().build_type) and settings().build_type or nil
  vim.cmd.redrawstatus({ bang = true })
end

local function read_json(path)
  local ok, value = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
  end)
  return ok and type(value) == "table" and value or nil
end

-- Write a compilation database for the active configuration only, where clangd looks for it.
local function filter_database()
  local destination = database .. "/compile_commands.json"
  local dir = settings().build_directory
  dir = dir and (type(dir) == "string" and dir or dir.filename)
  local entries = dir and read_json(dir .. "/compile_commands.json")
  if not entries then
    -- The build directory may hold an unexpanded preset variable; cmake-tools
    -- derives it from the preset name, e.g. build/<preset>/compile_commands.json.
    local candidates = { database .. "/" .. tostring(settings().configure_preset or "") .. "/compile_commands.json" }
    local data = uv.fs_stat(database)
    if data and data.type == "directory" then
      for name in vim.fs.dir(database) do
        candidates[#candidates + 1] = database .. "/" .. name .. "/compile_commands.json"
      end
    end
    for _, path in ipairs(candidates) do
      if vim.fs.normalize(path) ~= vim.fs.normalize(destination) then
        local found = read_json(path)
        if found and #found > #(entries or {}) then entries = found end
      end
    end
  end
  if not entries then return end
  local config = settings().build_type
  local wanted = config and ('-DCMAKE_INTDIR=\\"%s\\"'):format(config)
  entries = vim.tbl_filter(function(entry)
    local command = entry.command or table.concat(entry.arguments or {}, " ")
    return not command:find("-DCMAKE_INTDIR=", 1, true) or (wanted ~= nil and command:find(wanted, 1, true) ~= nil)
  end, entries)
  vim.fn.mkdir(database, "p")
  local file = io.open(destination .. ".new", "w")
  if not file then return end
  file:write(#entries > 0 and vim.json.encode(entries) or "[]")
  file:close()
  -- Rename, so clangd never reads a half-written database.
  uv.fs_rename(destination .. ".new", destination)
end

-- cmake-tools would copy the unfiltered database.
tools.copy_compile_commands = filter_database

-- clangd rereads the filtered database only on restart.
local function sync_clangd()
  refresh()
  filter_database()
  lsp.restart("clangd")
end

local function generate(after)
  tools.generate({ bang = false, fargs = {} }, after)
end

local function select_configuration(types, after)
  vim.ui.select(types, { prompt = "Select build configuration" }, vim.schedule_wrap(function(choice)
    if choice then settings().build_type = choice end
    refresh()
    if after then after(choice) end
  end))
end

local function change_configuration()
  local types = configurations()
  if not types then return vim.notify("Build configuration needs a multi-config preset") end
  select_configuration(types, function(choice)
    if not choice then return end
    generate(function(result)
      -- generate() resets the build type to the preset default.
      settings().build_type = choice
      if result:is_ok() then sync_clangd() else refresh() end
    end)
  end)
end

-- Teach cmake-tools about the configurations of multi-config presets.
local debuggable = variants.debuggable
variants.debuggable = function(variant, cwd)
  local preset, types = configure_preset(), configurations()
  if preset and not types then return preset:get_build_type() == variant end
  return vim.tbl_contains(types or {}, variant) or debuggable(variant, cwd)
end

local select_build_type = tools.select_build_type
tools.select_build_type = function(callback)
  local types = configurations()
  if not types then return select_build_type(callback) end
  select_configuration(types, function(choice)
    if not choice then return end
    if callback then callback(Result:new(Types.SUCCESS, nil, nil)) else generate() end
  end)
end

local select_configure_preset = tools.select_configure_preset
tools.select_configure_preset = function(callback)
  local before = settings().build_type
  select_configure_preset(function(result)
    if callback then callback(result) elseif result:is_ok() then generate() end
    -- generate() resets the build type; put back the one the user chose.
    local types = configurations()
    local keep = types and vim.tbl_contains(types, before)
    if keep then settings().build_type = before end
    sync_clangd()
    if types and not keep then select_configuration(types) end
  end)
end

-- Every build writes a new database, which clangd must pick up.
local build = tools.build
tools.build = function(opts, done)
  build(opts or {}, function(...)
    sync_clangd()
    if done then done(...) end
  end)
end

function M.status()
  if not M.preset_label then return "" end
  local parts = { " " .. M.preset_label:lower() }
  if M.config then parts[#parts + 1] = " " .. M.config:lower() end
  local target = tools.get_build_target()
  if target and #target > 0 then parts[#parts + 1] = "󱌣 " .. table.concat(target, ", ") end
  local launch = tools.get_launch_target()
  if launch then parts[#parts + 1] = " " .. launch end
  return table.concat(parts, " ")
end

local function launch()
  local target = tools.get_launch_target()
  tools.run(target and { target = target } or {})
end

for lhs, map in pairs({
  ["<F6>"] = { launch },
  ["<F7>"] = { function() tools.build() end },
  ["<S-F7>"] = { function() tools.build({ target = "all" }) end },
  ["<Leader>cc"] = { function() generate() end, "Configure" },
  ["<Leader>cC"] = { function() tools.select_configure_preset() end, "Select preset" },
  ["<Leader>cs"] = { change_configuration, "Select configuration" },
  ["<Leader>cS"] = { function() tools.select_build_target(false) end, "Select build target" },
  ["<Leader>cb"] = { function() tools.build() end, "Build" },
  ["<Leader>cB"] = { function() tools.build({ fargs = { "all" } }) end, "Build all" },
  ["<Leader>cr"] = { function() tools.clean() end, "Clean" },
  ["<Leader>cR"] = { function() tools.build({ bang = true }) end, "Clean rebuild" },
  ["<Leader>ct"] = { function() tools.select_launch_target(false) end, "Target" },
  ["<Leader>cd"] = { function() tools.debug({}) end, "Debug" },
  ["<Leader>cl"] = { launch, "Start" },
  ["<Leader>cx"] = { function() lsp.restart("clangd"); vim.notify("clangd restarted") end, "LSP" },
  ["<Leader>t"] = { output.toggle, "Output" },
  ["<Leader>x"] = { function()
    if require("dap").session() then require("dap").terminate() end
    tools.stop_executor()
    tools.stop_runner()
  end, "Stop" },
}) do
  vim.keymap.set("n", lhs, map[1], { desc = map[2] })
end

ace.wrap_run(tools)
require("dbg")(tools)

refresh()
filter_database()

-- clangd is enabled here, not by init.lua, so it can see the filtered database.
lsp.arg("clangd", "--compile-commands-dir=" .. database)
lsp.enable("clangd")

return M
