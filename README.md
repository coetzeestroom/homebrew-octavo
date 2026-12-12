# homebrew-octavo

A Homebrew tap — a small cellar of formulae and casks, brewed in octavo (eight leaves to the sheet, perfectly pocket-sized).

## Usage

```bash
brew tap coetzeestroom/homebrew-octavo
brew trust coetzeestroom/octavo   # brew 6+ refuses untrusted taps; do this once
brew install oh-my-bash
```

## Layout

- `Formula/` — Ruby formulae for command-line tools and desktop apps
- `Casks/` — casks for GUI apps (when needed)

## Formulae

Every formula in `Formula/` is listed below with an example install command. Run
`brew info coetzeestroom/octavo/<formula>` for caveats, version and paths.

### Shell frameworks and services

| Formula | Description | Upstream | Versioning | Install |
|---|---|---|---|---|
| `oh-my-bash` | Bash framework: themes, plugins, aliases, completions | [ohmybash/oh-my-bash](https://github.com/ohmybash/oh-my-bash) | Untagged — pinned commit, date version, `livecheck` skipped | `brew install coetzeestroom/octavo/oh-my-bash` |
| `oh-my-zsh` | Zsh framework: themes, plugins, completions | [ohmyzsh/ohmyzsh](https://github.com/ohmyzsh/ohmyzsh) | Untagged — pinned commit, date version, `livecheck` skipped | `brew install coetzeestroom/octavo/oh-my-zsh` |
| `oh-my-fish` | Fish framework: packages, themes, `omf` CLI | [oh-my-fish/oh-my-fish](https://github.com/oh-my-fish/oh-my-fish) | Tagged — tracks upstream releases (v8) | `brew install coetzeestroom/octavo/oh-my-fish` |
| `hermes-dashboard` | `brew services` wrapper for the Hermes Agent web dashboard | [NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent) | Tagged — tracks upstream releases | `brew install coetzeestroom/octavo/hermes-dashboard` |
| `ccr-service` | `brew services` wrapper for claude-code-router (`ccr`) — installs CCR and runs its gateway + web UI as a background service | [musistudio/claude-code-router](https://github.com/musistudio/claude-code-router) | Tagged — tracks upstream releases | `brew install coetzeestroom/octavo/ccr-service` |
| `aoe-dashboard` | `brew services` wrapper for the Agent of Empires web dashboard | [agent-of-empires/agent-of-empires](https://github.com/agent-of-empires/agent-of-empires) | Tagged — tracks upstream releases | `brew install coetzeestroom/octavo/aoe-dashboard` |

After installing a shell framework, follow its caveats (`brew info coetzeestroom/octavo/<formula>`) to wire it into your shell config. Service wrappers (`hermes-dashboard`, `ccr-service`, `aoe-dashboard`) are started with `brew services start <formula>`.

### Desktop apps (Pake/WebKitGTK windows)

These formulae compile a standalone Pake (Tauri/WebKitGTK) window around a local web UI. They require the host's WebKitGTK/GTK dev packages and a Rust toolchain (see `AGENTS.md`).

| Formula | Web UI | Port | Backend | Install |
|---|---|---|---|---|
| `ccr-desktop` | Claude Code Router | 64720 | `ccr serve --no-open` (via `claude-code-router`) | `brew install coetzeestroom/octavo/ccr-desktop` |
| `omnirouter-desktop` | OmniRouter | 64730 | `omnirouter` binary | `brew install coetzeestroom/octavo/omnirouter-desktop` |
| `hermes-webui-desktop` | Hermes WebUI | 64740 | `server.py` from [nesquena/hermes-webui](https://github.com/nesquena/hermes-webui) (Python venv) | `brew install coetzeestroom/octavo/hermes-webui-desktop` |
| `herdr-desktop` | Herdr WebUI | 64750 | `herdr-webui --https off --backend-mode builtin` | `brew install coetzeestroom/octavo/herdr-desktop` |
| `hermes-workspace-desktop` | Hermes Workspace | 64770 | `server-entry.js` from [outsourc-e/hermes-workspace](https://github.com/outsourc-e/hermes-workspace) (bundled SSR server) | `brew install coetzeestroom/octavo/hermes-workspace-desktop` |
| `deepseek-harness-desktop` | DeepSeek Harness | 64710/64711 | `dsh web` (npm) | `brew install coetzeestroom/octavo/deepseek-harness-desktop` |

### Desktop apps (prebuilt packages)

These formulae repackage an upstream installer or release archive instead of compiling a window.

| Formula | Description | Upstream | Notes | Install |
|---|---|---|---|---|
| `kilo-desktop` | Kilo AI coding agent and data science desktop app | [Kilo-Org/kilo-desktop](https://github.com/Kilo-Org/kilo-desktop) | Official amd64 `.deb`, repackaged; Electron with host GTK libraries; tracks stable releases only | `brew install coetzeestroom/octavo/kilo-desktop` |
| `freebuff-desktop` | Free AI coding agent desktop app | [CodebuffAI/codebuff-community](https://github.com/CodebuffAI/codebuff-community) | Official amd64 `.deb`, repackaged; Electron with host GTK libraries; tracks `freebuff-desktop-v*` prereleases via the freebuff.com download redirect | `brew install coetzeestroom/octavo/freebuff-desktop` |

## Install and run examples

```bash
# One-time tap setup
brew tap coetzeestroom/homebrew-octavo
brew trust coetzeestroom/octavo

# Shell frameworks — then follow the caveats to hook into your shell
brew install coetzeestroom/octavo/oh-my-bash      # add OSH + source to ~/.bashrc
brew install coetzeestroom/octavo/oh-my-zsh       # add ZSH + source to ~/.zshrc
brew install coetzeestroom/octavo/oh-my-fish      # add OMF_PATH + source to config.fish

# Service wrappers — start/stop with brew services
brew install coetzeestroom/octavo/hermes-dashboard
brew services start hermes-dashboard              # http://127.0.0.1:9119
brew install coetzeestroom/octavo/ccr-service
brew services start ccr-service                   # UI :3458, gateway :3456
brew install coetzeestroom/octavo/aoe-dashboard
brew services start aoe-dashboard                 # http://127.0.0.1:8080

# Desktop apps (Pake) — build from source, then launch the window
brew install coetzeestroom/octavo/ccr-desktop               && ccr-desktop
brew install coetzeestroom/octavo/omnirouter-desktop        && omnirouter-desktop
brew install coetzeestroom/octavo/hermes-webui-desktop      && hermes-webui-desktop
brew install coetzeestroom/octavo/herdr-desktop             && herdr-desktop
brew install coetzeestroom/octavo/hermes-workspace-desktop  && hermes-workspace-desktop
brew install coetzeestroom/octavo/deepseek-harness-desktop  && deepseek-harness-desktop

# Prebuilt desktop apps — unpack the upstream .deb, then launch
brew install coetzeestroom/octavo/kilo-desktop    && kilo-desktop
brew install coetzeestroom/octavo/freebuff-desktop && freebuff-desktop
```

### Installing and running Kilo Desktop

```bash
brew tap coetzeestroom/homebrew-octavo
brew trust coetzeestroom/octavo                 # brew 6+, once per tap

brew install kilo-desktop
kilo-desktop                               # or choose "Kilo" in the app menu

brew info kilo-desktop                     # caveats, version and paths
brew upgrade kilo-desktop                  # pick up new stable releases
brew uninstall kilo-desktop
```

- The first install downloads roughly 314 MB and uses about 1.5 GB in the keg; there is no bottle, so `brew upgrade` downloads the new `.deb` again.
- The launcher adds `--no-sandbox` because Homebrew cannot install Electron's SUID sandbox helper with root ownership.
- The menu entry is installed into `$(brew --prefix)/share/applications`. KDE/GNOME only show it if that directory is in `$XDG_DATA_DIRS` for the graphical session (on KDE/Plasma, export it from `~/.config/plasma-workspace/env/homebrew-xdg.sh` — a graphical session may not source a shell profile; fish users can `set -gx XDG_DATA_DIRS (brew --prefix)/share $XDG_DATA_DIRS` in `config.fish`) and the session is restarted, or if you link it into `"${XDG_DATA_HOME:-$HOME/.local/share}/applications"` by hand — `brew info kilo-desktop` shows both. Remove a hand-made link after uninstalling with `rm -f "${XDG_DATA_HOME:-$HOME/.local/share}/applications/kilo-desktop.desktop"`.

### Testing a formula locally

```bash
# Make sure the tap is up to date first:
brew update

# Install from the tap (builds from source). Note: a local file path like
# ./Formula/<formula>.rb does NOT work — Homebrew treats the argument as a
# tap name, not a file path.
HOMEBREW_NO_AUTO_UPDATE=1 brew install --build-from-source coetzeestroom/octavo/<formula>

# Run the formula's test block:
brew test coetzeestroom/octavo/<formula>

# Lint:
brew style Formula/<formula>.rb

# Uninstall when done:
brew uninstall coetzeestroom/octavo/<formula>
```

Notes:
- Pake formulae need the host WebKitGTK/GTK and Rust toolchain installed first (see `AGENTS.md` → "deepseek-harness-desktop").
- `kilo-desktop` needs no build toolchain: it unpacks the upstream `.deb` and installs the Electron app, using the host GTK/NSS/libsecret libraries. Expect a ~314 MB download and a ~1.5 GB keg.
- `freebuff-desktop` is the same shape: no build toolchain, upstream amd64 `.deb` unpacked into the keg, Electron on the host GTK/NSS/libsecret libraries. Expect a ~171 MB download and a ~586 MB keg.
- Ports are fixed; avoid running two desktop apps that share a port.