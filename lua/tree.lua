-- File tree popup, loaded on first use. Returns open(path).
for _, plugin in ipairs({ "nui.nvim", "plenary.nvim", "nvim-web-devicons", "neo-tree.nvim" }) do
  vim.cmd.packadd(plugin)
end

require("neo-tree").setup({
  popup_border_style = "rounded",
  enable_diagnostics = false,
  hide_root_node = true,
  default_component_configs = {
    indent = { with_expanders = true },
    icon = { folder_closed = "󰉋", folder_open = "󰝰", folder_empty = "󰉌" },
    git_status = {
      symbols = {
        added = "\u{f457}", modified = "\u{f459}", deleted = "\u{f458}", renamed = "\u{f45a}",
        untracked = "\u{f128}", ignored = "", unstaged = "\u{f459}", staged = "\u{f457}", conflict = "\u{e727}",
      },
    },
  },
  filesystem = {
    bind_to_cwd = false,
    group_empty_dirs = true,
    hijack_netrw_behavior = "disabled",
    filtered_items = { visible = true, hide_dotfiles = false, hide_gitignored = false },
    window = { mappings = { ["<Left>"] = "close_node", ["<Right>"] = "open", ["<Esc>"] = "close_window" } },
  },
  window = { popup = { title = "Files" } },
})

vim.api.nvim_set_hl(0, "NeoTreeCursorLine", { bg = "#3b4261" })
vim.api.nvim_set_hl(0, "NeoTreeCursor", { fg = "#3b4261", bg = "#3b4261" })

-- Hide the cursor block inside the tree.
local guicursor = vim.go.guicursor
vim.api.nvim_create_autocmd({ "WinEnter", "BufEnter", "WinLeave" }, {
  callback = function(args)
    local tree = args.event ~= "WinLeave" and vim.bo.filetype == "neo-tree"
    vim.go.guicursor = tree and "a:ver25-NeoTreeCursor" or guicursor
  end,
})

return function(path)
  local root = vim.uv.cwd()
  local is_dir = vim.fn.isdirectory(path) == 1
  local inside = path == root or vim.startswith(path, root .. "/")
  require("neo-tree.command").execute({
    position = "float",
    dir = inside and root or (is_dir and path or vim.fs.dirname(path)),
    reveal_file = path ~= root and (inside or not is_dir) and path or nil,
    reveal_force_cwd = true,
  })
end
