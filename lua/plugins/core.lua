-- Core
local function bootstrap(url)
  local name = url:match("[^/]+$")
  local path = vim.fn.stdpath("data") .. "/site/pack/plugins/opt/" .. name
  if vim.fn.isdirectory(path) == 0 then
    vim.notify("Installing " .. name .. " ...", vim.log.levels.INFO)
    vim.fn.system({ "git", "clone", "--depth", "1", url, path })
  end
end

bootstrap("https://github.com/folke/tokyonight.nvim")
bootstrap("https://github.com/xiyaowong/transparent.nvim")
bootstrap("https://github.com/akinsho/git-conflict.nvim")
bootstrap("https://github.com/FabijanZulj/blame.nvim")
bootstrap("https://github.com/lewis6991/gitsigns.nvim")
bootstrap("https://github.com/nvim-tree/nvim-web-devicons")
bootstrap("https://github.com/akinsho/bufferline.nvim")
bootstrap("https://github.com/rebelot/heirline.nvim")

bootstrap("https://github.com/ibhagwan/fzf-lua")
bootstrap("https://github.com/folke/which-key.nvim")

bootstrap("https://github.com/MunifTanjim/nui.nvim")
bootstrap("https://github.com/nvim-lua/plenary.nvim")
bootstrap("https://github.com/nvim-neo-tree/neo-tree.nvim")

bootstrap("https://github.com/nvim-treesitter/nvim-treesitter")
bootstrap("https://github.com/stevearc/overseer.nvim")

bootstrap("https://github.com/hrsh7th/nvim-cmp")
bootstrap("https://github.com/hrsh7th/cmp-nvim-lsp")
bootstrap("https://github.com/Civitasv/cmake-tools.nvim")

bootstrap("https://github.com/mfussenegger/nvim-dap")
bootstrap("https://github.com/igorlfs/nvim-dap-view")

-- Icons
vim.cmd.packadd("nvim-web-devicons")
require("nvim-web-devicons").setup()

-- Colors
vim.cmd.packadd("tokyonight.nvim")
require("tokyonight").setup({ transparent = true })

vim.cmd.colorscheme("tokyonight-storm")

-- The statusline mode chip draws its own inline highlight. Everything else
-- loses its background, except where the background is the only cue, and the
-- text area, LSP popups and markdown rendering always do.
vim.cmd.packadd("transparent.nvim")
local transparent = require("transparent")
vim.g.transparent_enabled = true

transparent.setup({
  extra_groups = { "CodeBlock", "Todo", "NormalFloat" },
  exclude_groups = {
    "Folded", "LspReferenceText", "LspReferenceRead", "LspReferenceWrite",
    "IlluminatedWordText", "IlluminatedWordRead", "IlluminatedWordWrite",
    "illuminatedWord", "illuminatedCurWord", "MiniCursorword", "MiniCursorwordCurrent",
    "TreesitterContext", "DiagnosticVirtualTextInfo", "LspSignatureActiveParameter",
  },
})

transparent.clear_prefix("@markup")
transparent.clear_prefix("RenderMarkdown")
transparent.clear_prefix("LspFloatWin")
transparent.clear_prefix("LspInfo")

-- Default text keeps the terminal's own foreground, like the background.
vim.api.nvim_set_hl(0, "Normal", { bg = "NONE", fg = "NONE" })
vim.api.nvim_set_hl(0, "NormalNC", { bg = "NONE", fg = "NONE" })
vim.api.nvim_set_hl(0, "FloatBorder", { bg = "none", fg = "#7aa2f7" })
vim.api.nvim_set_hl(0, "WhichKeyNormal", { link = "NormalFloat" })
vim.api.nvim_set_hl(0, "WhichKeyTitle", { link = "NormalFloat" })

-- Conflict resolution in the working buffer itself.
vim.cmd.packadd("git-conflict.nvim")
require("git-conflict").setup({})

-- gitcommit: the summary overflows its 50 columns in italics (the syntax file
-- already splits it), body lines are flagged after 72 columns with extmarks
-- because the column anchors in a syntax pattern do not land where expected.
vim.api.nvim_set_hl(0, "gitcommitOverflow", { fg = "#f7768e", italic = true })
vim.api.nvim_set_hl(0, "gitcommitBodyOverflow", { fg = "#f7768e" })

local gitcommit_ns = vim.api.nvim_create_namespace("plugins.core.gitcommit")

local function mark_body_overflow(buf)
  vim.api.nvim_buf_clear_namespace(buf, gitcommit_ns, 0, -1)
  if vim.bo[buf].filetype ~= "gitcommit" then return end
  local lines = vim.api.nvim_buf_get_lines(buf, 1, -1, false)
  for index, text in ipairs(lines) do
    if #text > 72 and not text:match("^#") then
      vim.api.nvim_buf_set_extmark(buf, gitcommit_ns, index, 72, {
        end_col = #text,
        hl_group = "gitcommitBodyOverflow",
      })
    end
  end
end

vim.api.nvim_create_autocmd({ "FileType", "TextChanged", "TextChangedI" }, {
  callback = function(args)
    if vim.bo[args.buf].filetype ~= "gitcommit" then return end
    vim.defer_fn(function()
      if vim.api.nvim_buf_is_valid(args.buf) then mark_body_overflow(args.buf) end
    end, 100)
  end,
})

-- Inline code in comments: parsers capture the whole comment and nothing inside
-- it, so give backtick spans the colour markdown inline code uses.
local comment_code_ns = vim.api.nvim_create_namespace("plugins.core.comment-code")
local comment_code_timer = assert(vim.uv.new_timer())

-- Comment-only query: iterating the full highlighting query to filter for
-- comments made the pass 10x more expensive than it needed to be.
local comment_queries = {}

local function highlight_comment_code(buf)
  vim.api.nvim_buf_clear_namespace(buf, comment_code_ns, 0, -1)
  local filetype = vim.bo[buf].filetype
  if filetype ~= "c" and filetype ~= "cpp" then return end
  local ok, parser = pcall(vim.treesitter.get_parser, buf, nil, { error = false })
  if not ok or not parser then return end
  local lang = parser:lang()
  local query = comment_queries[lang]
  if not query then
    local ok_query, parsed = pcall(vim.treesitter.query.parse, lang, "(comment) @comment")
    if not ok_query or not parsed then return end
    comment_queries[lang] = parsed
    query = parsed
  end
  parser:parse()
  for _, tree in ipairs(parser:trees()) do
    for _, node in query:iter_captures(tree:root(), buf) do
      local row, col = node:range()
      local offset = 0
      for line in (vim.treesitter.get_node_text(node, buf) .. "\n"):gmatch("(.-)\n") do
        local start = 1
        while true do
          local from, to = line:find("`([^`]+)`", start)
          if not from then break end
          local shift = offset == 0 and col or 0
          vim.api.nvim_buf_set_extmark(buf, comment_code_ns, row + offset, shift + from, {
            end_col = shift + to - 1,
            hl_group = "@markup.raw.markdown_inline",
          })
          start = to + 1
        end
        offset = offset + 1
      end
    end
  end
end

-- Markdown HTML comments: GitHub hides them when rendering, the parser keeps
-- the whole block as html_block, so show it as a comment like the raw file.
local markdown_comment_ns = vim.api.nvim_create_namespace("plugins.core.markdown-comment")

local function highlight_markdown_comments(buf)
  vim.api.nvim_buf_clear_namespace(buf, markdown_comment_ns, 0, -1)
  if vim.bo[buf].filetype ~= "markdown" then return end
  local ok, parser = pcall(vim.treesitter.get_parser, buf, nil, { error = false })
  if not ok or not parser then return end
  parser:parse()
  local query = vim.treesitter.query.parse("markdown", "(html_block) @block")
  for _, tree in ipairs(parser:trees()) do
    for _, node in query:iter_captures(tree:root(), buf) do
      if vim.treesitter.get_node_text(node, buf):match("^<!%-%-") then
        local start_row, start_col, end_row, end_col = node:range()
        local last = vim.api.nvim_buf_line_count(buf) - 1
        if end_row > last then
          end_row, end_col = last, #(vim.api.nvim_buf_get_lines(buf, last, last + 1, false)[1] or "")
        end
        vim.api.nvim_buf_set_extmark(buf, markdown_comment_ns, start_row, start_col, {
          end_line = end_row,
          end_col = end_col,
          hl_group = "Comment",
        })
      end
    end
  end
end

-- Grey the backticks that mark inline code, the code text keeps its colour.
local markdown_tick_ns = vim.api.nvim_create_namespace("plugins.core.markdown-ticks")

local function highlight_markdown_ticks(buf)
  vim.api.nvim_buf_clear_namespace(buf, markdown_tick_ns, 0, -1)
  if vim.bo[buf].filetype ~= "markdown" then return end
  local ok, parser = pcall(vim.treesitter.get_parser, buf, nil, { error = false })
  if not ok or not parser then return end
  parser:parse(true)
  for lang, child in pairs(parser:children()) do
    if lang == "markdown_inline" then
      child:parse()
      local query = vim.treesitter.query.parse("markdown_inline", "(code_span_delimiter) @delimiter")
      for _, tree in ipairs(child:trees()) do
        for _, node in query:iter_captures(tree:root(), buf) do
          local start_row, start_col, end_row, end_col = node:range()
          vim.api.nvim_buf_set_extmark(buf, markdown_tick_ns, start_row, start_col, {
            end_line = end_row,
            end_col = end_col,
            hl_group = "Comment",
          })
        end
      end
    end
  end
end

-- Doc comments (`///`) longer than 80 columns from the marker are flagged red,
-- above the inline-code marks so the overflow wins even over `code`.
local comment_overflow_ns = vim.api.nvim_create_namespace("plugins.core.comment-overflow")
vim.api.nvim_set_hl(0, "CommentOverflow", { fg = "#f7768e" })

local function highlight_comment_overflow(buf)
  vim.api.nvim_buf_clear_namespace(buf, comment_overflow_ns, 0, -1)
  local filetype = vim.bo[buf].filetype
  if filetype ~= "c" and filetype ~= "cpp" then return end
  for row, text in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local start = text:find("///", 1, true)
    if start and text:sub(1, start - 1):match("^%s*$") then
      local limit = start - 1 + 80
      if #text > limit then
        vim.api.nvim_buf_set_extmark(buf, comment_overflow_ns, row - 1, limit, {
          end_col = #text,
          hl_group = "CommentOverflow",
          priority = 5000,
        })
      end
    end
  end
end

local function schedule_comment_code(buf)
  comment_code_timer:stop()
  comment_code_timer:start(150, 0, vim.schedule_wrap(function()
    if not vim.api.nvim_buf_is_valid(buf) then return end
    highlight_comment_code(buf)
    highlight_comment_overflow(buf)
    highlight_markdown_comments(buf)
    highlight_markdown_ticks(buf)
  end))
end

vim.api.nvim_create_autocmd({ "FileType", "TextChanged", "TextChangedI", "InsertLeave" }, {
  callback = function(args)
    if vim.bo[args.buf].buftype == "" then schedule_comment_code(args.buf) end
  end,
})

-- Bufferline
-- Bufferline rows belong to the editor: clicking one must never retarget a
-- special window (shell/run popup, dap-view with winfixbuf, quickfix, ...).
local function open_in_editor(id)
  if not vim.api.nvim_buf_is_valid(id) then return end
  local function is_editor(win)
    if not vim.api.nvim_win_is_valid(win) then return false end
    local buf = vim.api.nvim_win_get_buf(win)
    return vim.bo[buf].buftype == "" and not vim.wo[win].winfixbuf
  end
  local target
  if is_editor(vim.api.nvim_get_current_win()) then
    target = vim.api.nvim_get_current_win()
  end
  if not target then
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if is_editor(win) then
        target = win
        break
      end
    end
  end
  if not target then
    -- Only special windows are visible: leave them alone instead of forcing a
    -- buffer into a terminal popup or a fixed (dap-view/quickfix) window.
    vim.notify("No editor window to open the buffer in", vim.log.levels.WARN)
    return
  end
  vim.api.nvim_set_current_win(target)
  vim.api.nvim_win_set_buf(target, id)
end

vim.cmd.packadd("bufferline.nvim")
require("bufferline").setup({
  options = {
    modified_icon = "+",
    indicator = { style = "none" },
    separator_style = { "", "" },
    show_close_icon = false,
    show_buffer_close_icons = false,
    show_tab_indicators = false,
    left_mouse_command = function(id) open_in_editor(id) end,
    custom_filter = function(bufnr)
      local bt = vim.bo[bufnr].ft
      if bt == "qf" then
        return false
      end
      local name = vim.api.nvim_buf_get_name(bufnr)
      if name:find("dap-terminal", 1, true) or name:find("dap-repl", 1, true) then
        return false
      end
      return true
    end
  },
  highlights = {
    buffer_selected = { italic = false },
    separator = { fg = "NONE", bg = "NONE" },
    separator_selected = { fg = "NONE", bg = "NONE" },
    separator_visible = { fg = "NONE", bg = "NONE" },
    tab_separator = { fg = "NONE", bg = "NONE" },
    tab_separator_selected = { fg = "NONE", bg = "NONE" },
  },
})

-- Statusline
vim.cmd.packadd("heirline.nvim")
local conditions = require("heirline.conditions")

local modes = {
  n = { "NOR", "#7eb8da" },
  i = { "INS", "#98be65" },
  v = { "VIS", "#e0af68" },
  V = { "VLN", "#e0af68" },
  ["\22"] = { "VBK", "#e0af68" },
  c = { "CMD", "#bb9af7" },
  R = { "REP", "#f7768e" },
  t = { "TRM", "#2ac3de" },
  s = { "SEL", "#e0af68" },
  S = { "SLN", "#e0af68" },
  ["\19"] = { "SBK", "#e0af68" },
}

local branch = { time = 0 }

require("heirline").setup({
  statusline = {
    { -- Mode
      init = function(self)
        self.str, self.mode_bg = unpack(modes[vim.fn.mode()] or modes.n)
      end,
      provider = function(self) return self.str end,
      hl = function(self) return { fg = "black", bg = self.mode_bg, bold = true } end
    },
    { -- Branch
      condition = function()
        local now = vim.uv.now()
        if now - branch.time > 1000 then
          branch.time, branch.name = now, nil
          local file = io.open(vim.uv.cwd() .. "/.git/HEAD")
          if file then
            local line = file:read("*l")
            file:close()
            branch.name = line:match("ref: refs/heads/(.+)") or (line:match("%x+") or ""):sub(1, 7)
            if branch.name and not branch.signs then
              branch.signs = require("plugins.signs")
            end
          end
        end
        return branch.name ~= nil
      end,
      provider = function()
        return "  " .. branch.name .. " "
      end,
      hl = { fg = "#9ece6a" }
    },
    { -- CMake
      condition = function() return _G.cmake ~= nil end,
      provider = function()
        local line = ""
        local preset = _G.cmake_preset or _G.cmake.get_configure_preset()
        if preset ~= nil then
          line = line .. "  " .. preset
          if _G.cmake_config ~= nil then
            line = line .. "  " .. _G.cmake_config
          end
          local target = _G.cmake.get_build_target()
          if target ~= nil and #target > 0 then
            line = line .. " 󱌣 " .. table.concat(target, ", ")
          end
          local launch = _G.cmake.get_launch_target()
          if launch ~= nil then
            line = line .. "  " .. launch
          end
        end
        if #line > 0 then
          line = line .. " "
        end
        return line
      end,
      hl = { fg = "#e0af68" },
    },
    { provider = "%=" },
    { -- Diagnostics
      condition = conditions.has_diagnostics,
      init = function(self)
        local e = #vim.diagnostic.get(0, { severity = vim.diagnostic.severity.ERROR })
        local w = #vim.diagnostic.get(0, { severity = vim.diagnostic.severity.WARN })
        self.str = ""
        if e > 0 then self.str = self.str .. " 󰅚 " .. e .. " " end
        if w > 0 then self.str = self.str .. " 󰀪 " .. w .. " " end
      end,
      provider = function(self) return self.str end,
    },
    { -- File Type
      provider = function() return " " .. vim.bo.filetype .. " " end,
      hl = { fg = "#bb9af7" },
    },
    { -- File Encoding
      provider = function()
        local enc = vim.bo.fileencoding
        return " " .. (enc ~= "" and enc or "utf-8") .. " "
      end,
      hl = { fg = "#7dcfff" },
    },
    { -- File Format
      provider = function()
        local ff = vim.bo.fileformat or "unix"
        return " " .. ff .. " "
      end,
      hl = { fg = "#73daca" },
    },
    { -- Position
      provider = function()
        return string.format(" %4d/%-4d:%3d ", vim.fn.line("."), vim.fn.line("$"), vim.fn.col("."))
      end,
      hl = { fg = "#9d7cd8" },
    }
  }
})

-- Treesitter
vim.cmd.packadd("nvim-treesitter")

vim.treesitter.language.register("json5", "json")
vim.treesitter.language.register("bash", "sh")

local parsers = { "lua", "cpp", "glsl", "make", "cmake", "json5", "bash", "markdown", "markdown_inline" }
local installed = require("nvim-treesitter.config").get_installed()
local to_install = vim.tbl_filter(function(p)
  return not vim.tbl_contains(installed, p)
end, parsers)

if #to_install > 0 then
  require("nvim-treesitter").install(to_install)
end

vim.api.nvim_create_autocmd("FileType", {
  pattern = { "lua", "cpp", "glsl", "make", "cmake", "json5", "bash", "markdown" },
  callback = function()
    pcall(vim.treesitter.start)
  end,
})

-- Terminal
local M = {}
local shell_buf, shell_win = nil, nil

function M.float(buf, focus)
  local width, height = math.floor(vim.o.columns * 0.9), math.floor(vim.o.lines * 0.9)
  local win = vim.api.nvim_open_win(buf, focus, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    border = "rounded",
    style = "minimal",
  })
  -- Terminal and output popups own their buffer; bufferline clicks must not
  -- retarget them.
  vim.api.nvim_set_option_value("winfixbuf", true, { win = win })
  return win
end

function M.toggle_shell()
  if shell_win and vim.api.nvim_win_is_valid(shell_win) then
    vim.api.nvim_win_close(shell_win, true)
    shell_win = nil
    return
  end

  if not shell_buf or not vim.api.nvim_buf_is_valid(shell_buf) then
    local buf = vim.api.nvim_create_buf(false, false)
    shell_buf = buf
    vim.bo[buf].bufhidden = "hide"
    vim.bo[buf].buflisted = false
    vim.api.nvim_buf_call(buf, function()
      vim.fn.jobstart(vim.o.shell, {
        term = true,
        on_exit = function()
          vim.schedule(function()
            if shell_win and vim.api.nvim_win_is_valid(shell_win) then
              vim.api.nvim_win_close(shell_win, true)
            end
            shell_win = nil
            if shell_buf == buf then
              pcall(vim.api.nvim_buf_delete, buf, { force = true })
              shell_buf = nil
            end
          end)
        end,
      })
    end)
    vim.keymap.set("t", "<Esc>", "<C-\\><C-n>", { buffer = buf })
  end

  shell_win = M.float(shell_buf, true)
  vim.cmd.startinsert()
end

return M
