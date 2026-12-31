-- Colors and statusline.
local api = vim.api

vim.cmd.packadd("tokyonight.nvim")
require("tokyonight").setup({
  style = "storm",
  transparent = true,
  styles = { sidebars = "transparent", floats = "transparent" },
  on_highlights = function(hl)
    -- The terminal supplies both background and default text color.
    hl.Normal = {}
    hl.NormalNC = {}

    -- Todo keeps its yellow background; with it cleared the dark fg disappears.
    for _, name in ipairs({ "StatusLine", "StatusLineNC", "TabLine", "TabLineFill", "NormalFloat", "Pmenu" }) do
      if hl[name] then hl[name].bg = "NONE" end
    end

    -- Markdown rendering stays transparent: headings, code blocks and inline code.
    for name, attrs in pairs(hl) do
      if (name:match("^@markup%.heading") or name:match("^RenderMarkdown")
        or name == "CodeBlock" or name == "@markup.raw.markdown_inline") and type(attrs) == "table" then
        attrs.bg = "NONE"
      end
    end

    -- Italic only for markdown emphasis; everything else is upright.
    for name, attrs in pairs(hl) do
      if type(attrs) == "table" and name ~= "@markup.emphasis" and name ~= "@markup.italic" then
        attrs.italic = nil
      end
    end
    hl["@markup.strong"]    = { fg    = "#f0faf5", bold = true }
    hl["@markup.italic"]    = { fg    = "#f0faf5", italic = true }
    hl["@markup.emphasis"]  = { fg    = "#f0faf5", italic = true }

    -- UI Elements
    hl.TabLine              = { fg    = "#545c7e" }
    hl.TabLineSel           = { fg    = "#c0caf5", bold = true }
    hl.FloatBorder          = { fg    = "#7aa2f7" }
    hl.WhichKeyNormal       = { link  = "NormalFloat" }
    hl.WhichKeyTitle        = { link  = "NormalFloat" }

    -- CMake comment tags reuse the C/C++ comment tag colors.
    hl["@comment.todo.cmake"]    = { link = "DiagnosticWarn" }
    hl["@comment.note.cmake"]    = { link = "DiagnosticOk" }
    hl["@comment.warning.cmake"] = { fg    = "#ff9e64" }
    hl["@comment.error.cmake"]   = { link = "DiagnosticError" }

    -- Statusline segments use these groups; the mode chip reuses them as its background.
    for name, fg in pairs({
      Branch   = "#9ece6a",
      CMake    = "#e0af68",
      Type     = "#bb9af7",
      Encoding = "#7dcfff",
      Format   = "#73daca",
      Position = "#9d7cd8",
      Normal   = "#7eb8da",
      Insert   = "#98be65",
      Visual   = "#e0af68",
      Command  = "#bb9af7",
      Replace  = "#f7768e",
      Terminal = "#2ac3de",
    }) do
      hl["Status" .. name] = { fg = fg }
    end
    for _, name in ipairs({ "Normal", "Insert", "Visual", "Command", "Replace", "Terminal" }) do
      hl["Mode" .. name] = { fg = "black", bg = hl["Status" .. name].fg, bold = true }
    end
  end,
})

vim.cmd.colorscheme("tokyonight")

local modes = {
  n       = { "NOR", "Normal"   },
  i       = { "INS", "Insert"   },
  R       = { "REP", "Replace"  },
  c       = { "CMD", "Command"  },
  t       = { "TRM", "Terminal" },
  v       = { "VIS", "Visual"   },
  V       = { "VLN", "Visual"   },
  ["\22"] = { "VBK", "Visual"   },
  s       = { "SEL", "Visual"   },
  S       = { "SLN", "Visual"   },
  ["\19"] = { "SBK", "Visual"   },
}

local function part(group, text)
  return "%#Status" .. group .. "# " .. text:gsub("%%", "%%%%") .. " "
end

local M = {}

function M.statusline()
  -- The last statusline gets a window id; use that window's buffer, not the current one.
  local win = vim.g.statusline_winid
  local buf = api.nvim_win_get_buf(win)
  local mode = modes[api.nvim_get_mode().mode:sub(1, 1)] or modes.n
  local line = { "%#Mode" .. mode[2] .. "#" .. mode[1] }

  local branch = package.loaded.git and package.loaded.git.branch
  if branch then line[#line + 1] = part("Branch", " " .. branch) end

  local cmake = package.loaded.cmake
  local info = type(cmake) == "table" and cmake.status()
  if info and info ~= "" then line[#line + 1] = part("CMake", info) end

  line[#line + 1] = "%#StatusLine#%="

  if package.loaded["vim.diagnostic"] then
    local count = vim.diagnostic.count(buf)
    if count[1] then line[#line + 1] = "󰅚 " .. count[1] .. " " end
    if count[2] then line[#line + 1] = "󰀪 " .. count[2] .. " " end
  end

  local bo = vim.bo[buf]
  line[#line + 1] = part("Type", bo.filetype)
  line[#line + 1] = part("Encoding", bo.fileencoding ~= "" and bo.fileencoding or "utf-8")
  line[#line + 1] = part("Format", bo.fileformat)
  line[#line + 1] = "%#StatusPosition# %4l/%-4L:%3c "
  return table.concat(line)
end

vim.o.statusline = "%!v:lua.require'ui'.statusline()"

return M
