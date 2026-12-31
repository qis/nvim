-- NVim Config
vim.loader.enable()

_G.ace = vim.env.ACE or "/opt/ace"
vim.env.PATH = ace .. "/bin:" .. vim.env.PATH

-- Options
vim.opt.autochdir = false
vim.opt.autoread = true
vim.opt.breakindent = true
vim.opt.clipboard = "unnamedplus"
vim.opt.expandtab = true
vim.opt.fileencoding = "utf-8"
vim.opt.fileformats = "unix,dos"
vim.opt.fillchars = { eob = " " }
vim.opt.ignorecase = true
vim.opt.linebreak = true
vim.opt.mouse = "nvi"
vim.opt.number = true
vim.opt.pumblend = 0
vim.opt.scrolloff = 3
vim.opt.shiftwidth = 2
vim.opt.showmode = false
vim.opt.showtabline = 2
vim.opt.signcolumn = "yes:1"
vim.opt.smartcase = true
vim.opt.softtabstop = 2
vim.opt.splitbelow = true
vim.opt.splitkeep = "screen"
vim.opt.splitright = true
vim.opt.swapfile = false
vim.opt.tabstop = 8
vim.opt.undofile = true
vim.opt.updatetime = 300
vim.opt.viewoptions = "cursor,folds,slash,unix"
vim.opt.winblend = 0
vim.opt.wrap = true
vim.lsp.log.set_level("error")

-- Disable built-in file explorer.
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1

-- Keep the providers from inspecting the system on every start.
for _, provider in ipairs({ "node", "perl", "python3", "ruby" }) do
  vim.g["loaded_" .. provider .. "_provider"] = 0
end

vim.filetype.add({ extension = { ccm = "cpp" } })

-- A missing plugin bootstrap means this is a fresh machine.
if not vim.uv.fs_stat(vim.fn.stdpath("data") .. "/site/pack/plugins/opt/which-key.nvim") then
  require("sync")()
end

-- Create command for manual sync.
vim.api.nvim_create_user_command("Sync", function(a)
  require("sync")(a.bang)
end, { bang = true })

-- Load plugins.
require("ui")
require("editor")
require("edit")
require("keys")
require("git").detect()

-- Create lazy plugin loaders.
local autocmd = vim.api.nvim_create_autocmd

-- Run after the screen has been painted.
local function later(fn)
  vim.schedule(function()
    vim.cmd.redraw()
    fn()
  end)
end

local cmake_project = vim.uv.fs_stat("CMakeLists.txt") ~= nil

autocmd("VimEnter", {
  once = true,
  callback = function()
    later(function()
      -- WSL uses win32yank, Wayland uses wl-clipboard, otherwise nvim decides.
      local copy, paste
      if vim.env.WSL_DISTRO_NAME then
        copy, paste = { "win32yank.exe", "-i", "--crlf" }, { "win32yank.exe", "-o", "--lf" }
      elseif vim.env.WAYLAND_DISPLAY then
        copy, paste = { "wl-copy" }, { "wl-paste", "-n" }
      end
      if copy then
        vim.g.clipboard = { name = copy[1], copy = { ["+"] = copy, ["*"] = copy }, paste = { ["+"] = paste, ["*"] = paste } }
      end
      -- Loading cmake-tools and its plugins costs >1s: let the first keys through before doing it.
      if cmake_project then vim.defer_fn(function() require("cmake") end, 100) end
    end)
  end,
})

-- Treesitter needs no plugin at run time: parsers and queries live in stdpath("data")/site.
autocmd("FileType", {
  pattern = { "c", "cpp", "lua", "markdown", "cmake", "make", "glsl", "json", "json5", "sh", "bash" },
  callback = function(args)
    vim.treesitter.language.register("bash", "sh")
    vim.treesitter.language.register("json5", "json")
    -- C and C++ never use treesitter: regex syntax (plus clangd) is enough.
    if args.match == "c" or args.match == "cpp" then
      vim.bo[args.buf].syntax = args.match
      return
    end
    if args.match == "cmake" then require("tags").register() end
    pcall(vim.treesitter.start, args.buf)
  end,
})


autocmd("FileType", {
  once = true,
  pattern = { "c", "cpp" },
  callback = function()
    -- In a CMake project "cmake" starts clangd, once the build configuration is known.
    if not cmake_project then later(function() require("lsp").enable("clangd") end) end
  end,
})

autocmd("FileType", {
  once = true,
  pattern = "lua",
  callback = function()
    later(function() require("lsp").enable("lua_ls") end)
  end,
})

-- `vim dir` and `:edit dir` open the file tree.
autocmd("BufEnter", {
  nested = true,
  callback = function(args)
    if args.file == "" or vim.fn.isdirectory(args.file) == 0 then return end
    local dir = vim.fn.fnamemodify(args.file, ":p"):gsub("(.)/$", "%1")
    vim.schedule(function()
      -- Swap the directory buffer for an empty one.
      if vim.api.nvim_get_current_buf() == args.buf then
        vim.cmd.enew()
        pcall(vim.api.nvim_buf_delete, args.buf, { force = true })
      end
      require("tree")(dir)
    end)
  end,
})

-- Restore the cursor from ShaDa; no view files are written.
autocmd("BufReadPost", {
  callback = function(args)
    autocmd("BufWinEnter", {
      buffer = args.buf,
      once = true,
      callback = function()
        local line = vim.api.nvim_buf_get_mark(args.buf, '"')[1]
        if vim.bo[args.buf].filetype ~= "gitcommit" and line > 1 and line <= vim.api.nvim_buf_line_count(args.buf) then
          vim.cmd('silent! normal! g`"')
        end
      end,
    })
  end,
})
