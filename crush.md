# NeoVim
NeoVim configuration in Lua, checked out at `~/.config/nvim` and loaded by nvim
itself. Binaries come from the ACE install hard-coded at `${ACE:-/opt/ace}`:
`.crushrc` puts `$ACE/bin` first on `PATH` for Crush, and `require("ace").path()`
returns it for editor plugins. Write `${ACE:-/opt/ace}` in shell commands and
`require("ace").path() .. "/bin/"` in Lua, never a literal path.

## Interaction
- A prompt that starts with `Q:` is a question: answer it, do not write code or
  run commands.
- Never pass `timeout` a value above 10 seconds. If the operation should be
  quick, use 3 seconds.
- After a change, prove only that nvim starts without error. The user tests the
  behavior himself; build a reproduction only after he reports a failure.

## Structure
- `init.lua`: options, plugin bootstrap through `sync`, and the lazy loaders. Only
  what the first screen needs runs at startup.
- `lua/editor.lua`: the editor window, tabline, buffer cycling, all closing and
  quitting (`:q`, `:wq`, `ZZ`, `\q`).
- `lua/ui.lua` (colors, hand-written statusline), `lua/edit.lua` (keys that are
  always available), `lua/git.lua` (branch, git keys, gitsigns, conflicts).
- `lua/keys.lua`: the hand-written cheat sheet. It loads which-key synchronously
  and owns the `<Leader>` trigger; entries use `real = true`, so a feature maps
  its keys only when it is available and the sheet follows.
- On demand: `find.lua` (fzf-lua), `tree.lua` (neo-tree), `term.lua` (shell and
  output floats), `lsp.lua`, `sync.lua`.
- CMake projects: `cmake.lua`, `dbg.lua` (nvim-dap and dap-view), `ace.lua`
  (generic lldb-dap and cmake-run hooks), `ansi.lua` (ANSI colours in the REPL),
  `run.lua` (program output float). `dbg.lua` loads the project's `res/nvim.lua`
  to extend the adapter and runner setup.
- C and C++ never use treesitter: they get Vim's regex syntax, plus clangd for
  C++. Treesitter covers lua, markdown, markdown_inline, cmake, make, glsl,
  json/json5, sh/bash and markdown fenced-code injections.
- `after/syntax/{c,cpp}.lua`: TODO-style comment tags, inline `code`, Markdown
  inline markup (`*italic*`, `**bold**`, `***bold italic***`, `~strike~`) and the
  80-column `///` overflow. `after/syntax/gitcommit.lua`: commit message rules.
- `after/queries/`: treesitter additions for GitHub-style Markdown comments,
  the inline-code backticks and CMake comment tags (via `lua/tags.lua`).
- `TabClick` is the custom global.
- `readme.md` is the user-facing keymap reference: change it in the same edit as a keymap.
- `.gitignore` ignores `/*` and whitelists tracked files, so a new root file needs `!/<name>` there.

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
- That command is not read-only: a fresh machine runs `lua/sync.lua`, which
  clones plugins, installs parsers and downloads lua-language-server.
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
- Edit only `init.lua`, `lua/`, `after/`, and the whitelisted root files `.crushrc`,
  `crush.md`, `.editorconfig`, `.gitattributes`, `.gitignore`, `.luarc.json`.
- Never write plugin or LSP caches (`stdpath("data")`, `~/.local/share/nvim`).
- In the shell: no `sudo`, no package managers, no writes outside the repo.
- Allowed git commands: `status`, `diff`, `log`, `show`, `blame`, `ls-files`,
  `check-ignore`, `rev-parse`, `grep`, `cat-file`. Ask first for anything else.
- Leave the tree uncommitted.

## Format
- No formatter is configured; `<Leader>f` (line or selection) and `<Leader>F`
  (buffer) format only when the attached LSP can.
  Match the surrounding file and `.editorconfig`: 2 spaces, no tabs, 120 columns,
  LF, no trailing whitespace, one final newline.
- Lua style: double-quoted strings, `-- Section` as a module's first line,
  `local M = {}` with `M.foo` for exported functions, `return M` last.
- Never reformat files you did not touch.

## Diagnostics & Crush
- `.crushrc` registers only `lua_ls`, the server `lua/lsp.lua` starts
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
