-- Files
vim.cmd.packadd("nui.nvim")
vim.cmd.packadd("plenary.nvim")
vim.cmd.packadd("neo-tree.nvim")
vim.cmd.packadd("nvim-web-devicons")

vim.g.neo_tree_remove_legacy_commands = 1

local nt_ok, neo_tree = pcall(require, "neo-tree")
if not nt_ok then
  vim.notify("neo-tree.nvim not available!", vim.log.levels.ERROR)
  return
end

neo_tree.setup({
  close_if_last_window = true,
  popup_border_style = "rounded",
  enable_git_status = true,
  enable_diagnostics = false,
  hide_root_node = true,
  retain_hidden_root_indent = false,
  log_to_file = false,
  event_handlers = {
    {
      event = "file_opened",
      handler = function()
        for _, buf in ipairs(vim.api.nvim_list_bufs()) do
          if vim.bo[buf].buftype == ""
            and vim.api.nvim_buf_get_name(buf) == ""
            and vim.api.nvim_buf_line_count(buf) <= 1
            and vim.api.nvim_buf_get_lines(buf, 0, -1, false)[1] == "" then
            pcall(vim.api.nvim_buf_delete, buf, {})
          end
        end
      end,
    },
  },
  source_selector = {
    winbar = false,
    statusline = false,
  },
  default_component_configs = {
    indent = {
      with_markers = true,
      with_expanders = true,
    },
    icon = {
      folder_closed = "󰉋",
      folder_open = "󰝰",
      folder_empty = "󰉌",
    },
    git_status = {
      symbols = {
        added     = "",
        modified  = "",
        deleted   = "",
        renamed   = "",
        untracked = "",
        ignored   = "",
        unstaged  = "",
        staged    = "",
        conflict  = "",
      },
    },
  },
  filesystem = {
    follow_current_file = { enabled = false, leave_dirs_open = false },
    bind_to_cwd = false,
    group_empty_dirs = true,
    filtered_items = {
      visible = true,
      hide_dotfiles = false,
      hide_gitignored = false,
      hide_by_name = {},
    },
    window = {
      mappings = {
        ["<Left>"]  = "close_node",
        ["<Right>"] = "open",
        ["<Esc>"]   = "close_window",
      },
    },
  },
  hijack_netrw_behavior = "disabled",
  window = {
    width = 35,
    popup = {
      title = "Files",
    },
  },
})

-- Transparent popup background
for _, name in ipairs({ "NeoTreeFloatNormal", "NeoTreeFloatBorder", "NeoTreeNormal", "NeoTreeNormalNC" }) do
  vim.api.nvim_set_hl(0, name, { bg = "none" })
end
-- Brighter selected line, hide cursor block
vim.api.nvim_set_hl(0, "NeoTreeCursorLine", { bg = "#3b4261" })

-- Hide cursor in neo-tree windows
local default_guicursor = vim.go.guicursor
vim.api.nvim_create_autocmd("WinEnter", {
  callback = function()
    if vim.bo.filetype == "neo-tree" then
      vim.go.guicursor = "a:ver25-NeoTreeCursor"
      vim.wo.cursorlineopt = "line"
    else
      vim.go.guicursor = default_guicursor
    end
  end,
})
vim.api.nvim_set_hl(0, "NeoTreeCursor", { fg = "#3b4261", bg = "#3b4261" })

local M = {}

function M.open(path, root)
  path = vim.fn.fnamemodify(path, ":p"):gsub("/$", "")
  root = root or vim.uv.cwd()

  local is_dir = vim.fn.isdirectory(path) == 1
  local inside = path == root or vim.startswith(path, root .. "/")
  local dir = inside and root or (is_dir and path or vim.fn.fnamemodify(path, ":h"))
  vim.cmd("Neotree float dir=" .. vim.fn.fnameescape(dir)
    .. (is_dir and "" or " reveal_file=" .. vim.fn.fnameescape(path)))

  if inside and is_dir and path ~= root then
    vim.schedule(function()
      vim.schedule(function()
        local state = require("neo-tree.sources.manager").get_state("filesystem")
        if state and state.tree then
          local node = state.tree:get_node(path)
          if node then
            pcall(require("neo-tree.sources.filesystem").toggle_directory, state, node)
            vim.schedule(function()
              pcall(require("neo-tree.ui.renderer").focus_node, state, path, true)
            end)
          end
        end
      end)
    end)
  end
end

return M
