-- Render the ANSI colors lldb prints into the DAP REPL, which is a plain prompt buffer.
local api = vim.api
local ns = api.nvim_create_namespace("ansi")

local base = {
  [0] = "#565f89",  -- black
        "#f7768e",  -- red
        "#9ece6a",  -- green
        "#e0af68",  -- yellow
        "#7aa2f7",  -- blue
        "#bb9af7",  -- magenta
        "#7dcfff",  -- cyan
        "#c0caf5",  -- white
        "#414868",  -- bright black
        "#ff7a93",  -- bright red
        "#b9f27c",  -- bright green
        "#ff9e64",  -- bright yellow
        "#7da6ff",  -- bright blue
        "#bb9af7",  -- bright magenta
        "#0db9d7",  -- bright cyan
        "#c0caf5",  -- bright white
}

local function rgb(r, g, b)
  return ("#%02x%02x%02x"):format(r or 0, g or 0, b or 0)
end

local function indexed(n)
  if n < 16 then return base[n] end
  if n >= 232 then
    local grey = 8 + (n - 232) * 10
    return rgb(grey, grey, grey)
  end
  local steps = { [0] = 0, 95, 135, 175, 215, 255 }
  n = n - 16
  return rgb(steps[math.floor(n / 36)], steps[math.floor(n / 6) % 6], steps[n % 6])
end

local flags = {
  [1] = { "bold", true }, [3] = { "italic", true }, [4] = { "underline", true },
  [22] = { "bold" }, [23] = { "italic" }, [24] = { "underline" }, [39] = { "fg" }, [49] = { "bg" },
}

local function apply(style, codes)
  local i = 1
  while i <= #codes do
    local c = codes[i]
    if c == 0 then
      for key in pairs(style) do style[key] = nil end
    elseif flags[c] then
      style[flags[c][1]] = flags[c][2]
    elseif c == 38 or c == 48 then
      local color
      if codes[i + 1] == 5 then
        color, i = indexed(codes[i + 2] or 0), i + 2
      elseif codes[i + 1] == 2 then
        color, i = rgb(codes[i + 2], codes[i + 3], codes[i + 4]), i + 4
      end
      style[c == 38 and "fg" or "bg"] = color
    elseif c >= 30 and c <= 37 then style.fg = base[c - 30]
    elseif c >= 40 and c <= 47 then style.bg = base[c - 40]
    elseif c >= 90 and c <= 97 then style.fg = base[c - 82]
    elseif c >= 100 and c <= 107 then style.bg = base[c - 92]
    end
    i = i + 1
  end
end

local groups, count = {}, 0
local function group(style)
  if not next(style) then return end
  local key = table.concat({ style.fg or "", style.bg or "", tostring(style.bold), tostring(style.italic),
    tostring(style.underline) }, "|")
  if not groups[key] then
    count = count + 1
    groups[key] = "Ansi" .. count
    api.nvim_set_hl(0, groups[key], style)
  end
  return groups[key]
end

-- Returns the plain text and the highlighted byte ranges.
local function parse(line)
  local text, spans, style, pos = "", {}, {}, 1
  while true do
    local start, stop, params = line:find("\27%[([0-9;]*)m", pos)
    local chunk = line:sub(pos, start and start - 1)
    local hl = chunk ~= "" and group(style)
    if hl then spans[#spans + 1] = { #text, #text + #chunk, hl } end
    text = text .. chunk
    if not start then return text, spans end
    apply(style, params == "" and { 0 } or vim.tbl_map(tonumber, vim.split(params, ";", { trimempty = true })))
    pos = stop + 1
  end
end

-- One entry per appended line, consumed by the on_lines callback in order.
local queue = {}

local function highlight(_, buf, _, first, _, last)
  local spans = table.remove(queue, 1)
  if not spans then return end
  local text = table.concat(api.nvim_buf_get_lines(buf, first, last, false), "\n")
  local function position(offset)
    local head = text:sub(1, offset)
    local _, lines = head:gsub("\n", "")
    return first + lines, #head:match("[^\n]*$")
  end
  vim.schedule(function()
    for _, span in ipairs(spans) do
      local row, col = position(span[1])
      local end_row, end_col = position(span[2])
      pcall(api.nvim_buf_set_extmark, buf, ns, row, col, { end_row = end_row, end_col = end_col, hl_group = span[3] })
    end
  end)
end

local function repl_buffers()
  return vim.tbl_filter(function(buf) return vim.bo[buf].filetype == "dap-repl" end, api.nvim_list_bufs())
end

-- Keep the input line visible.
local function show_prompt(buf)
  local win = vim.fn.bufwinid(buf)
  if win ~= -1 then api.nvim_win_set_cursor(win, { api.nvim_buf_line_count(buf), 0 }) end
end

api.nvim_create_autocmd("FileType", {
  pattern = "dap-repl",
  callback = function(args) api.nvim_buf_attach(args.buf, false, { on_lines = highlight }) end,
})

api.nvim_create_autocmd("BufWinEnter", { pattern = "dap-repl", callback = function(a) show_prompt(a.buf) end })

local repl = require("dap.repl")
local append = repl.append

-- Replace append to parse colours and keep the prompt visible while output arrives.
repl.append = function(line, lnum, opts)
  local buffers = repl_buffers()
  for _, buf in ipairs(buffers) do
    vim.schedule(function() show_prompt(buf) end)
  end
  if line:find("\27%[") then
    local spans
    line, spans = parse((line:gsub("\r\n", "\n"):gsub("\r", "")))
    if #buffers > 0 then queue[#queue + 1] = spans end
  end
  return append(line, lnum, opts)
end
