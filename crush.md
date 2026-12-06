# NeoVim
NeoVim configuration in Lua, checked out at `~/.config/nvim` and loaded by nvim
itself. Binaries come from the ACE install hard-coded at `${ACE:-/opt/ace}`:
`.crushrc` puts `$ACE/bin` first on `PATH` for Crush, `init.lua:2` does the same
inside the editor and exposes it as `_G.ace`. Write `${ACE:-/opt/ace}` in shell
commands and `ace` in Lua, never a literal path.

## Interaction
- A prompt that starts with `Q:` is a question: answer it, do not write code or
  run commands.
- Never pass `timeout` a value above 10 seconds. If the operation should be
  quick, use 3 seconds.
- After a change, prove only that nvim starts without error. The user tests the
  behavior himself; build a reproduction only after he reports a failure.

## Structure
- `init.lua`: ACE setup, `vim.opt` defaults, keymaps, the which-key cheat sheet,
  and dispatch to the plugin modules. Editor options belong here.
- `lua/plugins/` is required as `plugins.*`: `core.lua` (plugin bootstrap,
  colorscheme, bufferline, heirline, treesitter), `files.lua` (neo-tree),
  `search.lua` (fzf-lua), `signs.lua` (gitsigns), `cmake.lua` (cmake-tools and
  nvim-dap for CMake projects, plus the toggleterm popup that hosts program
  output; also sets `_G.cmake`).
- `lua/plugins/code/`: `init.lua` (diagnostics, LSP keymaps, cmp), `lua.lua`
  (lua-language-server), `cpp.lua` (clangd for C and C++ modules).
- Modules load lazily: `code.*` on the first `lua`/`c`/`cpp` buffer, `cmake` on
  `VimEnter` when the cwd has `CMakeLists.txt`, `files` and `search` on use. A
  module must not assume another has run; `ace` is the only global shared by all
  of them.
- `files.lua` and `search.lua` return a table `M` of functions; the other modules
  return nothing and act while being required.
- Root dotfiles: `.luarc.json` (LuaJIT runtime, `$VIMRUNTIME` library, so `vim`
  and `luv` resolve), `.editorconfig`, `.gitattributes`, `.crushrc`, `crush.md`,
  `readme.md`.
- `readme.md` is the user-facing keymap reference: change it in the same edit as
  a keymap.
- `.gitignore` ignores `/*` and whitelists every tracked file, so a new root file
  stays untracked until it gets `!/<name>` there. Ask the user before adding one.

## Tools
- Prefer `rg` over `grep` and `find`: `rg -l <symbol>` lists files, `rg -n` searches.
- Run `git status --porcelain` and `git diff` to see what the user changed.
- Syntax-check Lua without running it: `/opt/ace/bin/luac -p <files>`.
- Read plugin code instead of guessing its API. Installed plugins live in
  `~/.local/share/nvim/site/pack/plugins/opt/<plugin>`; `rg` their `lua/` for the
  option, default, or callback you are about to use. For one that is not
  installed yet, read it on GitHub raw under `lua/<module>.lua` first.
- Check the ground truth before relying on it: `command -v`, `ls` of the pack
  directory, `<tool> --help`, `nvim --headless -c 'lua print(...)' -c q`. Docs
  drift, and a wrong assumption here costs a rewrite later.

## Load
- The whole configuration is exercised by `nvim --headless -u init.lua +q`, which
  must exit 0 with no output. A traceback or an `E5108`/`E5113` is a failure:
  quote the message verbatim, inside the report shape below.
- That command is not read-only: `core.lua` clones missing plugins with `git`,
  `lua.lua` may download lua-language-server, and treesitter installs parsers.
  This is expected on the user's machine, not a defect to fix.
- Use the narrowest check covering the change: `luac -p` for a function, the
  headless load once a module, autocmd, or keymap is wired in.
- To exercise one module, run `nvim --headless -u init.lua -c 'luafile <file>'`
  from a cwd that triggers it, `vim.wait(ms, function() return done end)` on its
  callbacks, and print from inside those callbacks: their errors never reach the
  exit code. Keep the script and any fixture in a scratch directory inside the
  repo, and delete them when done. Do not stand up a throwaway project of another
  language to test a Lua change; say what to try by hand and let the user do it.

## Writes & Version Control
- Prefer read-only commands.
- Writes to `.git/` are not allowed.
- Edit only `init.lua`, `lua/`, and the whitelisted root files `.crushrc`,
  `crush.md`, `.editorconfig`, `.gitattributes`, `.gitignore`, `.luarc.json`.
- Never write plugin or LSP caches (`stdpath("data")`, `~/.local/share/nvim`).
- In the shell: no `sudo`, no package managers, no writes outside the repo.
- Allowed git commands: `status`, `diff`, `log`, `show`, `blame`, `ls-files`,
  `check-ignore`, `rev-parse`, `grep`, `cat-file`. Ask first for anything else.
- Leave the tree uncommitted.

## Format
- No formatter is configured; `<Leader>fa` formats only when the attached LSP can.
  Match the surrounding file and `.editorconfig`: 2 spaces, no tabs, 120 columns,
  LF, no trailing whitespace, one final newline.
- Lua style: double-quoted strings, `-- Section` as a module's first line,
  `local M = {}` with `M.foo` for exported functions, `return M` last.
- Never reformat files you did not touch.

## Diagnostics & Crush
- `.crushrc` registers only `lua_ls`, the server `lua/plugins/code/lua.lua` starts
  for this Lua repository; clangd belongs to the C++ projects the editor supports
  and is not registered here. `lsp_diagnostics` reports per file; that is the
  first choice, it has the buffer and the settings nvim would use.
- lua_ls needs no setup: it reads `.luarc.json`, and nvim and Crush both find it
  on `PATH` or at `~/.local/share/nvim/lua-language-server/bin`.
- Diagnostics without the editor, for a whole-workspace sweep:
  ```sh
  VIMRUNTIME=$(nvim --headless -c 'lua io.write(vim.env.VIMRUNTIME)' -c q 2>/dev/null) \
    ~/.local/share/nvim/lua-language-server/bin/lua-language-server \
    --check="$PWD" --check_format=pretty --logpath=/tmp/luals-check
  ```
  `VIMRUNTIME` is what makes it useful: `.luarc.json` lists `$VIMRUNTIME` as a
  library, and the server expands that from the environment. Without it every
  `vim.*` reads as an undefined global and the real findings are buried.
  `--checklevel=Hint` adds the hint-level rules (unused locals and the like).
- `vim.uv` allocations are typed optional, so lua_ls asks for a nil check on
  handles such as `vim.uv.new_timer()`. `assert()` around the allocation, or a
  guard that errors, silences it; do not ignore these by `---@diagnostic`.
