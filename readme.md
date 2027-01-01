# NeoVim
Requirements:

```sh
# Debian/Ubuntu
sudo apt install neovim git curl gcc fzf ripgrep tree-sitter-cli jq

# FreeBSD
doas pkg install neovim git curl fzf ripgrep tree-sitter-cli jq
```

Add `alias vim=nvim` to the shell profile. Missing plugins and parsers are installed
on first start; `:Sync` repeats that, `:Sync!` also updates.

## Edit
Select block with `C-V` and press `:` to:
* search with `s/foo/bar/g` (or `/gc` to confirm each replacement)
* sort lines with `sort` (or `sort n` for natural sort, or `sort!` to reverse)

## Leader
The `<Leader>` key `\` opens a cheat sheet popup. It lists only what is available:
git entries inside a repository, LSP entries with a language server, CMake entries
in a directory with `CMakeLists.txt`.

## General
| Mode | Key            | Action
|------|----------------|-----------------------------
| n    | `u / U       ` | Undo/Redo
| ni   | `S-PgUp/Down ` | Scroll half-page
| niv  | `S-Up/Down   ` | Move line up/down
| nivt | `C-Up/Down   ` | Scroll one line up/down
| ni   | `A-Left/Right` | Previous/next buffer tab
| ni   | `A-Up/Down   ` | Move buffer tab left/right
| ni   | `C-l         ` | Clear search and refresh git signs
| n    | `Esc         ` | Close popups, quickfix and debug view
| n    | `Ins         ` | Paste (also in insert mode)
| n    | `Tab         ` | Next window
| n    | `\sf         ` | Find files
| n    | `\e          ` | File tree

## Closing
The editor window stays open until nvim exits. `:q`, `:wq`, `:x`, `:close`, `:bd`,
`ZZ`, `ZQ`, `C-w q`, `C-w c` and `\q` close the current tab; closing the last tab
exits. In tool windows, popups and extra splits they close that window.

## Navigation
| Mode | Key            | Action
|------|----------------|-----------------------------
| n    | `  ]d / [d   ` | Next/previous diagnostic
| n    | `  ]x / [x   ` | Next/previous merge conflict
| n    | `  ]b / [b   ` | Next/previous buffer
| n    | `  ]] / [[   ` | Next/previous section
| n    | `  ]q / [q   ` | Next/previous quickfix entry
| n    | `  ]t / [t   ` | Next/previous tag

## Build & Debug
| Mode | Key            | Action
|------|----------------|-----------------------------
| nt   | `  F1        ` | Previous quickfix entry
| nt   | `  F2        ` | Next quickfix entry
| nt   | `  F3        ` | Toggle quickfix window
| nt   | `  F4        ` | Toggle terminal window
| n    | `  F5        ` | Debug / Continue
| n    | `S-F5        ` | Stop debugging
| n    | `  F6        ` | Launch without debugging
| n    | `  F7        ` | Build current target
| n    | `S-F7        ` | Build all
| n    | `  F8        ` | Run to cursor
| n    | `  F9        ` | Step out
| n    | `  F10       ` | Step over
| n    | `  F11       ` | Step into
| n    | `  F12       ` | Go to definition
| n    | `S-F12       ` | Find all references

## Ace
This project supports the [ace](https://hub.mos.ru/qis/ace) toolchain.
* See [cpp](cpp) for a basic project layout and configuration.

## Node & NPM
<https://nodejs.org/en/download>

```sh
# Debian/Ubuntu
sudo rm -rf /opt/node; sudo mkdir -p /opt/node
wget -O node.tar.xz https://nodejs.org/dist/v26.14.0/node-v26.14.0-linux-x64.tar.xz
sudo tar xf node.tar.xz -C /opt/node --strip-components=1 && rm -f node.tar.xz

sudo tee /etc/profile.d/node.sh >/dev/null <<'EOF'
export PATH="~/.local/npm/bin:/opt/node/bin:${PATH}"
EOF

sudo chmod 0755 /etc/profile.d/node.sh
. /etc/profile.d/node.sh

# FreeBSD
doas pkg install node npm

# Common
npm config set prefix '~/.local/npm'
mkdir -p ~/.local/npm/bin
npm install -g npm@latest

# LSP Defaults
mkdir -p ~/.config/clangd
tee ~/.config/clangd/config.yaml >/dev/null <<'EOF'
If:
  PathMatch: .*\.c$
CompileFlags:
  Add: [-std=c23, -fdefer-ts]
---
If:
  PathExclude: .*\.c$
CompileFlags:
  Add: [-std=c++26]
EOF
```

## Crush
<https://github.com/charmbracelet/crush>

```sh
# Debian/Ubuntu
npm install -g @charmland/crush

# FreeBSD
doas pkg install crush

# Common
crush --version
mkdir -p ~/.config/crush

install -m 600 /dev/null ~/.config/crush/aitunnel.key
printf 'sk-aitunnel-...\n' > ~/.config/crush/aitunnel.key

vim ~/.config/crush/crush.json
```

<!--
```sh
# Update
npm install -g @charmland/crush@latest  # or: npm update -g @charmland/crush
npm ls -g --depth=0 | rg crush          # verify the version changed
```
-->

<details>
<summary><b>crush.json</b></summary>

```json
{
  "$schema": "https://charm.land",
  "options": {
    "tui": {
      "compact_mode": true
    }
  },
  "models": {
    "small": {
      "model": "deepseek-v4-flash-0731",
      "provider": "aitunnel"
    },
    "large": {
      "model": "deepseek-v4.1-flash-1214",
      "provider": "aitunnel"
    }
  },
  "providers": {
    "aitunnel": {
      "api_key": "$(cat ~/.config/crush/aitunnel.key)",
      "base_url": "https://api.aitunnel.ru/v1",
      "models": [
        {
          "id": "deepseek-v4-flash-0731",
          "name": "DeepSeek V4 Flash 0731",
          "default_max_tokens": 8192,
          "context_window": 1048576,
          "reasoning": {
            "thinking": "never"
          }
        },
        {
          "id": "deepseek-v4.1-flash-1214",
          "name": "DeepSeek V4.1 Flash 1214 (Medium)",
          "default_max_tokens": 32768,
          "context_window": 1048576,
          "reasoning": {
            "thinking": "toggleable"
          },
          "reasoning_effort": "medium"
        },
        {
          "id": "deepseek-v4.1-flash-1214",
          "name": "DeepSeek V4.1 Flash 1214 (High)",
          "default_max_tokens": 32768,
          "context_window": 1048576,
          "reasoning": {
            "thinking": "toggleable"
          },
          "reasoning_effort": "high"
        }
      ],
      "name": "AITUNNEL",
      "type": "openai-compat"
    }
  }
}
```

</details>

## Windows Terminal
<https://learn.microsoft.com/windows/terminal/>


<details>
<summary><b>settings.json</b></summary>

```json
{
  "keybindings": [
    {
      "id": "Terminal.ToggleFullscreen",
      "keys": "shift+f11"
    },
    {
      "id": "Terminal.ToggleFocusMode",
      "keys": "shift+f12"
    },
    {
      "id": "Terminal.OpenSettingsFile",
      "keys": "ctrl+comma"
    },
    {
      "id": "unbound",
      "keys": "shift+up"
    },
    {
      "id": "unbound",
      "keys": "shift+down"
    },
    {
      "id": "unbound",
      "keys": "shift+pgup"
    },
    {
      "id": "unbound",
      "keys": "shift+pgdn"
    },
    {
      "id": "unbound",
      "keys": "f1"
    },
    {
      "id": "unbound",
      "keys": "f2"
    },
    {
      "id": "unbound",
      "keys": "f3"
    },
    {
      "id": "unbound",
      "keys": "f4"
    },
    {
      "id": "unbound",
      "keys": "f5"
    },
    {
      "id": "unbound",
      "keys": "f6"
    },
    {
      "id": "unbound",
      "keys": "f9"
    },
    {
      "id": "unbound",
      "keys": "f7"
    },
    {
      "id": "unbound",
      "keys": "f8"
    },
    {
      "id": "unbound",
      "keys": "f10"
    },
    {
      "id": "unbound",
      "keys": "f11"
    },
    {
      "id": "unbound",
      "keys": "f12"
    }
  ]
}
```

</details>
