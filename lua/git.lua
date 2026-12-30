-- Active only when the working directory is inside a repository.
local api, uv = vim.api, vim.uv
local M = {}
local watcher, mapped

local pickers = {
  gd = { "diff",           "Diff" },
  gD = { "diff_staged",    "Diff staged" },
  gf = { "buffer_commits", "Commits" },
  gF = { "commits",        "All commits" },
  gc = { "compare",        "Compare" },
  gv = { "status",         "Status" },
  gs = { "stash",          "Stash" },
  gb = { "blame",          "Blame" },
  gx = { "conflicts",      "Merge" },
  gt = { "tags",           "Tags" },
}

-- The pickers only exist while a repository does; map and unmap as the cwd moves.
local function keys(enable)
  if enable == (mapped or false) then return end
  mapped = enable
  for key, picker in pairs(pickers) do
    if enable then
      vim.keymap.set("n", "<Leader>" .. key, function()
        require("editor").focus()
        require("find")[picker[1]]()
      end, { desc = picker[2] })
    else
      vim.keymap.del("n", "<Leader>" .. key)
    end
  end
end

local function first_line(path)
  local file = io.open(path)
  if not file then return end
  local line = file:read("*l")
  file:close()
  return line
end

local function read_branch(dir)
  local head = first_line(dir .. "/HEAD")
  M.branch = head and (head:match("^ref: refs/heads/(.+)") or head:sub(1, 7))
  vim.cmd.redrawstatus({ bang = true })
end

function M.detect()
  local root = vim.fs.root(uv.cwd(), ".git")
  if root == M.root then return end
  M.root, M.branch = root, nil
  if watcher then watcher:stop() end
  keys(root ~= nil)
  if not root then return end
  local dir = root .. "/.git"
  -- Worktrees and submodules have a file that points at the real directory.
  local link = (first_line(dir) or ""):match("^gitdir: (.+)")
  if link then dir = link:sub(1, 1) == "/" and link or root .. "/" .. link end
  read_branch(dir)
  -- Git changes HEAD outside nvim, so watch the file instead of polling.
  watcher = watcher or uv.new_fs_event()
  watcher:start(dir, {}, vim.schedule_wrap(function(_, name)
    if name == "HEAD" then read_branch(dir) end
  end))
end

api.nvim_create_autocmd({ "DirChanged", "FocusGained", "ShellCmdPost", "TermLeave" }, { callback = M.detect })

-- Signs and conflict markers, once a file is open.
local signs, conflicts

local function attach()
  if not M.root then return end
  if not signs and api.nvim_buf_get_name(0) ~= "" then
    signs = true
    vim.cmd.packadd("gitsigns.nvim")
    require("gitsigns").setup({
      signs = {
        delete       = { text = "" },
        topdelete    = { text = "" },
        changedelete = { text = "" },
      },
      signs_staged_enable = false,
      attach_to_untracked = true,
      sign_priority = 1,
    })
  end
  -- Only buffers containing markers need the conflict UI.
  if not conflicts and vim.fn.search("^<<<<<<< ", "nw") > 0 then
    conflicts = true
    vim.cmd.packadd("git-conflict.nvim")
    require("git-conflict").setup({})
    vim.cmd.GitConflictRefresh()
  end
end

api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
  callback = function() vim.schedule(attach) end,
})

return M
