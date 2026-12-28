# homebrew-octavo

A Homebrew tap — a small cellar of formulae and casks, brewed in octavo (eight leaves to the sheet, perfectly pocket-sized).

## Usage

```bash
brew tap coetzeestroom/homebrew-octavo
brew trust coetzeestroom/octavo   # brew 6+ refuses untrusted taps; do this once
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
| `oh-my-fish` | Fish framework: packages, themes, `omf` CLI | [oh-my-fish/oh-my-fish](https://github.com/oh-my-fish/oh-my-fish) | Tagged — tracks upstream releases (v8) | `brew install coetzeestroom/octavo/oh-my-fish` |
| `octavo-deck` | Landing page (`brew services`): every webapp below as a card, with live status, start/stop and log viewing | this tap | Manual — version bumped in the formula | `brew install coetzeestroom/octavo/octavo-deck` |
| `hermes-dashboard` | `brew services` wrapper for the Hermes Agent web dashboard | [NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent) | Tagged — tracks upstream releases | `brew install coetzeestroom/octavo/hermes-dashboard` |
| `ccr-service` | `brew services` wrapper for claude-code-router (`ccr`) — gateway + web UI as a background service | [musistudio/claude-code-router](https://github.com/musistudio/claude-code-router) | Tagged — tracks upstream releases | `brew install coetzeestroom/octavo/ccr-service` |
| `aoe-dashboard` | `brew services` wrapper for the Agent of Empires web dashboard | [agent-of-empires/agent-of-empires](https://github.com/agent-of-empires/agent-of-empires) | Tagged — tracks upstream releases | `brew install coetzeestroom/octavo/aoe-dashboard` |
| `herdr-service` | `brew services` wrapper for Herdr WebUI (binary from `alecuba16/tap/herdr-webui`) | [alecuba16/herdr-webui](https://github.com/alecuba16/herdr-webui) | Release assets — dedicated bump workflow | `brew install coetzeestroom/octavo/herdr-service` |
| `hermes-webui` | Hermes WebUI server (Python) as a background service | [nesquena/hermes-webui](https://github.com/nesquena/hermes-webui) | Tagged — tracks upstream releases | `brew install coetzeestroom/octavo/hermes-webui` |
| `hermes-workspace` | Hermes Workspace SSR server as a background service | [outsourc-e/hermes-workspace](https://github.com/outsourc-e/hermes-workspace) | Tagged — tracks upstream releases | `brew install coetzeestroom/octavo/hermes-workspace` |
| `deepseek-harness` | DeepSeek Harness `dsh web` UI as a background service | [@deepseek-ai/dsh](https://www.npmjs.com/package/@deepseek-ai/dsh) | npm `latest` tag — dedicated bump workflow | `brew install coetzeestroom/octavo/deepseek-harness` |
| `omnirouter` | OmniRouter gateway binary as a background service | [Godde3s/omnirouter](https://github.com/Godde3s/omnirouter) | Release assets — dedicated bump workflow | `brew install coetzeestroom/octavo/omnirouter` |
| `orca-server` | Headless Orca runtime for paired clients, Linux x86-64 and ARM64 | [stablyai/orca](https://github.com/stablyai/orca) | Server release assets — dedicated bump workflow | `brew install coetzeestroom/octavo/orca-server` |

After installing a shell framework, follow its caveats (`brew info coetzeestroom/octavo/<formula>`) to wire it into your shell config. Webapps are started with `brew services start <formula>`; each runs on its upstream default port (overridable via `~/.homebrew/services/<formula>.env` — see the caveats) and registers itself on Octavo Deck.

### Octavo Deck (landing page)

There are no more Pake desktop windows in this tap. Install and start `octavo-deck`, then open http://127.0.0.1:64700 (or run `octavo-deck`, or pick it in your app menu): every installed webapp appears as a card showing its effective port, whether it responds, its brew-service state, plus Start/Stop/Restart buttons and a log viewer. DeepSeek Harness cards go through the Deck's token redirect, because `dsh web` requires a per-launch `?token=` URL (plain `/` returns 401). Design and registry convention: [`octavo-deck.md`](octavo-deck.md).

The Deck also shows `orca-server` as a service card without an Open link: the server-only package has no browser UI and is used through a paired Orca client.

The old `*-desktop` names (`aoe-desktop`, `ccr-desktop`, `deepseek-harness-desktop`, `herdr-desktop`, `hermes-webui-desktop`, `hermes-workspace-desktop`, `omnirouter-desktop`) are deprecated shims: upgrading one installs its service replacement, after which you can `brew uninstall` the shim. The replacements are `aoe-dashboard`, `ccr-service`, `deepseek-harness`, `herdr-service`, `hermes-webui`, `hermes-workspace` and `omnirouter` respectively.

### Desktop apps (prebuilt packages)

These formulae repackage an upstream installer or release archive instead of compiling a window. See [deb-repacks.md](deb-repacks.md) for the step-by-step pattern used to install a `.deb` with Homebrew.

| Formula | Description | Upstream | Notes | Install |
|---|---|---|---|---|
| `kilo-desktop` | Kilo AI coding agent and data science desktop app | [Kilo-Org/kilo-desktop](https://github.com/Kilo-Org/kilo-desktop) | Official amd64 `.deb`, repackaged; Electron with host GTK libraries; tracks stable releases only | `brew install coetzeestroom/octavo/kilo-desktop` |
| `freebuff-desktop` | Free AI coding agent desktop app | [CodebuffAI/codebuff-community](https://github.com/CodebuffAI/codebuff-community) | Official amd64 `.deb`, repackaged; Electron with host GTK libraries; tracks `freebuff-desktop-v*` prereleases via the freebuff.com download redirect | `brew install coetzeestroom/octavo/freebuff-desktop` |
| `orca-ide-desktop` | Orca IDE for parallel agentic development | [stablyai/orca](https://github.com/stablyai/orca) | Official amd64 `.deb`, repackaged; Electron with host GTK libraries; tracks stable releases; installed alongside `orca-server` (separate `orca-ide-desktop` launcher) | `brew install coetzeestroom/octavo/orca-ide-desktop` |

## Install and run examples

```bash
# One-time tap setup
brew tap coetzeestroom/homebrew-octavo
brew trust coetzeestroom/octavo

# Shell frameworks — then follow the caveats to hook into your shell
brew install coetzeestroom/octavo/oh-my-fish      # add OMF_PATH + source to config.fish

# Webapp services — start/stop with brew services (upstream default ports)
brew install coetzeestroom/octavo/octavo-deck
brew services start octavo-deck                   # http://127.0.0.1:64700 (landing page)
brew install coetzeestroom/octavo/hermes-dashboard
brew services start hermes-dashboard              # http://127.0.0.1:9119
brew install coetzeestroom/octavo/ccr-service
brew services start ccr-service                   # UI :3458, gateway :3456
brew install coetzeestroom/octavo/aoe-dashboard
brew services start aoe-dashboard                 # http://127.0.0.1:7001
brew install coetzeestroom/octavo/hermes-webui
brew services start hermes-webui                  # http://127.0.0.1:8787
brew install coetzeestroom/octavo/hermes-workspace
brew services start hermes-workspace              # http://127.0.0.1:3000
brew install coetzeestroom/octavo/deepseek-harness
brew services start deepseek-harness              # http://127.0.0.1:3080 (open via Octavo Deck: token redirect)
brew install coetzeestroom/octavo/omnirouter
brew services start omnirouter                    # http://127.0.0.1:7002
brew install coetzeestroom/octavo/orca-server
brew services start orca-server                   # WebSocket runtime on 127.0.0.1:6768
"$(brew --prefix orca-server)/bin/orca-ide" pair --address 127.0.0.1  # pairing link
brew tap alecuba16/tap                            # upstream herdr-webui formula (dependency of herdr-service)
brew trust alecuba16/tap                          # brew 6+ refuses untrusted taps
brew install coetzeestroom/octavo/herdr-service
brew services start herdr-service                 # http://127.0.0.1:8787 (override HERDR_WEBUI_PORT if hermes-webui is running)

# Prebuilt desktop apps — unpack the upstream .deb, then launch
brew install coetzeestroom/octavo/kilo-desktop    && kilo-desktop
brew install coetzeestroom/octavo/freebuff-desktop && freebuff-desktop
brew install coetzeestroom/octavo/orca-ide-desktop && orca-ide-desktop
```

### Running Orca Server

`orca-server` installs Orca's server-only Linux bundle, including its own Node runtime; it does not install the desktop app or browser client (install `orca-ide-desktop` for the GUI). Its `bin/orca-ide` CLI does not collide with the desktop formula's `orca-ide-desktop` launcher. It needs glibc 2.28 or newer. Install and authenticate any agent CLIs on the server itself. Use a paired Orca client to work with it; the pairing link grants access and should be kept private.

The service binds only to loopback and uses port 6768. Set `ORCA_SERVER_PORT=<port>` in `~/.homebrew/services/orca-server.env` and restart the service to change it. For a client on another machine, use an SSH tunnel or a private authenticated connection; pass the address the client can reach to `orca-ide pair --address`. See [Orca's remote server documentation](https://orca.dev/docs/remote-servers).

The service uses Orca's supervisor to preserve terminal sessions. On Linux x86-64, a paired client can update the active runtime independently of Homebrew; the tap's scheduled bump keeps the Homebrew formula current, and `brew upgrade orca-server` updates the installed package.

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
- Webapp services need no host WebKitGTK/GTK or Rust toolchain anymore. To change a port, add its override variable (shown in `brew info` caveats and on its Octavo Deck card) to `~/.homebrew/services/<formula>.env`, then `brew services restart <formula>`. Watch the one remaining shared default: `hermes-webui`/`herdr-service` on 8787 — Octavo Deck flags shared ports. (`aoe-dashboard`/`omnirouter` both default upstream to 8080, so the tap assigns them 7001/7002.)
- `kilo-desktop` needs no build toolchain: it unpacks the upstream `.deb` and installs the Electron app, using the host GTK/NSS/libsecret libraries. Expect a ~314 MB download and a ~1.5 GB keg.
- `freebuff-desktop` is the same shape: no build toolchain, upstream amd64 `.deb` unpacked into the keg, Electron on the host GTK/NSS/libsecret libraries. Expect a ~171 MB download and a ~586 MB keg.
- `orca-ide-desktop` is also an upstream amd64 `.deb` repack (Orca's Electron IDE, ~257 MB download, ~833 MB keg) with `--no-sandbox`, a 512x512 icon and an `orca-ide-desktop.desktop` entry. It can be installed beside `orca-server`; the two formulae use different launcher names.
