# AGENTS.md — homebrew-octavo

A Homebrew **tap** (custom repository of formulae) distributing upstream shell frameworks (`oh-my-zsh`, `oh-my-bash`, `oh-my-fish`) via `brew install`, plus local webapps run as `brew services` and registered on the **Octavo Deck** landing page (`octavo-deck`), and two repackaged Electron desktop apps (`kilo-desktop`, `freebuff-desktop`). The old Pake/Tauri desktop wrappers are gone: the `*-desktop` names that used to be Pake windows are now deprecated shims pointing at their service replacements (see `octavo-deck.md`).

## Project structure

```
Formula/
├── oh-my-zsh.rb    # ohmyzsh/ohmyzsh — untagged, pinned commit
├── oh-my-bash.rb   # ohmybash/oh-my-bash — untagged, pinned commit
├── oh-my-fish.rb   # oh-my-fish/oh-my-fish — tagged releases (v8+)
├── octavo-deck.rb  # this tap — landing page + registry for the webapp services below
├── hermes-dashboard.rb  # NousResearch/hermes-agent — tagged releases (v2026.8.31+), service wrapper; depends on (not-yet-tapped) hermes-agent
├── ccr-service.rb  # musistudio/claude-code-router — tagged releases (v3.1.3+), service wrapper; depends on homebrew-core's claude-code-router
├── aoe-dashboard.rb  # agent-of-empires/agent-of-empires — tagged releases, service wrapper; depends on homebrew-core's aoe
├── herdr-service.rb  # alecuba16/herdr-webui — service wrapper; depends on alecuba16/tap/herdr-webui (upstream formula, tapped separately)
├── hermes-webui.rb  # nesquena/hermes-webui — Python WebUI payload + service
├── hermes-workspace.rb  # outsourc-e/hermes-workspace — bundled SSR payload + service
├── deepseek-harness.rb  # @deepseek-ai/dsh npm tarball — `dsh web` payload + service
├── omnirouter.rb  # Godde3s/omnirouter tarball binary + service; Linux only
├── kilo-desktop.rb  # Kilo-Org/kilo-desktop .deb — repackaged Electron app; Linux amd64 only
├── freebuff-desktop.rb  # CodebuffAI/codebuff-community .deb — repackaged Electron app; Linux amd64 only
└── *-desktop.rb (aoe/ccr/deepseek-harness/herdr/hermes-webui/hermes-workspace/omnirouter)  # DEPRECATED shims: depend on the service replacement, install nothing else
```

## Essential commands

| Command | What it does |
|---|---|
| `brew style <formula.rb>` | Lint a formula (Homebrew's RuboCop) |
| `brew audit --new-formula <formula.rb>` | New-formula audit |
| `brew install --build-from-source <formula.rb>` | Install from local source |
| `brew test --HEAD <formula>` | Run the formula's `test do` block |
| `brew bump --open-pr --formulae --tap=coetzeer/homebrew-octavo` | Bump all formulae via autobump |
| `brew bump --open-pr <formula>` | Bump a single formula |

## How each formula works

All formulae follow the same pattern:

1. `url` points to a GitHub archive tarball (commit hash for untagged projects, tag for tagged).
2. `sha256` is the corresponding tarball checksum.
3. `install` copies everything into `libexec` (or generates the service file for wrappers).
4. Each formula prints `caveats` showing how to source the framework from the user's shell config.
5. `test do` runs the framework's init script in a non-interactive shell and checks a known output value.

### Versioning

- **oh-my-zsh** and **oh-my-bash**: upstream doesn't tag releases. Version is the commit date (`YYYY-MM-DD` format). `livecheck` is explicitly skipped. Updating means picking a new commit hash, computing the tarball checksum, and setting version to the commit date.
- **oh-my-fish**, **hermes-dashboard**, **ccr-service**, **aoe-dashboard**, **hermes-webui**, and **hermes-workspace**: upstream tags releases. Version follows the upstream tag. Homebrew auto-detects tags via `livecheck`.
- **deepseek-harness**: version tracks the npm `latest` dist-tag of `@deepseek-ai/dsh` exactly. `url` is the registry tarball (`https://registry.npmjs.org/@deepseek-ai/dsh/-/dsh-<version>.tgz`) and `livecheck` reads `version` from `https://registry.npmjs.org/@deepseek-ai/dsh/latest` with the `:json` strategy. The dedicated `bump-deepseek-harness.yml` workflow opens the bump PR.
- **omnirouter** and **herdr-service**: `url` is a versioned release-asset tarball (not an archive of the tag), so generic `brew bump` cannot construct the new URL from the tag alone; each keeps a dedicated per-formula bump workflow (`bump-omnirouter.yml`, `bump-herdr-service.yml`) running `brew bump` for that formula.
- **octavo-deck**: ships inside this tap — the server code lives in the formula's `install` heredoc, the `url` is a fetch formality pinned to a tap commit (like the other wrappers), `livecheck` is skipped, and `version` is bumped by hand in the formula.
- **kilo-desktop**: version tracks **stable** GitHub releases of `Kilo-Org/kilo-desktop` (the frequent `-preview-` tags are marked prerelease and ignored). `url` points at the versioned amd64 `.deb` asset, `livecheck` scrapes `https://github.com/Kilo-Org/kilo-desktop/releases/latest` with `strategy :page_match` (the GitHub API is blocked, see below), and the version is inferred from the URL (do not add a `version` line). The dedicated `bump-kilo-desktop.yml` workflow opens the bump PR.
- **freebuff-desktop**: version tracks the `freebuff-desktop-v*` **prerelease** tags of `CodebuffAI/codebuff-community` — upstream publishes every desktop build as a prerelease there, so `releases/latest` and the `:github_latest`/`:github_releases` strategies never see them. `url` points at the versioned `Freebuff-<version>-linux-amd64.deb` asset, `livecheck` uses `strategy :header_match` against `https://freebuff.com/api/desktop/download/linux` (which 302s to the current asset; the version is matched from the asset filename in the response headers, because Homebrew merges redirect headers and the first `Location` tag is overwritten by the signed URL), and — unlike kilo-desktop — the version is stated explicitly with a `version` line, because Homebrew mis-detects `Freebuff-<version>-linux-amd64.deb` as version `64` (from `amd64`). The dedicated `bump-freebuff-desktop.yml` workflow reads that same redirect (capturing the first `Location` header, before it is signed) to open the bump PR, passing `--version`.

### Install pattern

```ruby
def install
  libexec.install Dir["*"]
end
```

Shell frameworks use `libexec.install Dir["*"]` — never `prefix.install` or `bin.install`. The frameworks are sourced by the user's shell, not symlinked into PATH.

**Webapp service formulae are the other exceptions**: they use the `service` block to define a `brew services`-managed process (generates a launchd plist on macOS, a systemd unit on Linux). Two shapes:

- **Type 2 (binary already packaged upstream)**: `aoe-dashboard` (depends_on homebrew-core `aoe`), `ccr-service` (depends_on homebrew-core `claude-code-router`, which installs the `ccr` npm CLI), `hermes-dashboard` (depends_on `hermes-agent`, not yet in any tap — declared preemptively), and `herdr-service` (depends_on `herdr-webui` from `alecuba16/tap`, deliberately not re-packaged here under the same name). These install only a marker/wrapper script, the `service` block, and their Octavo Deck registry entry. The `url` is a formality pointing at the upstream repo.
- **Type 3 (formula installs the payload)**: `hermes-webui` (Python tree + venv), `hermes-workspace` (pnpm-built SSR bundle), `deepseek-harness` (npm tree), `omnirouter` (tarball binary). Each installs its payload into `libexec`/`bin`, a small `libexec/<app>-serve` wrapper as the service entry point, and its Deck registry entry.

### Caveats pattern

Shell framework formulae have a `caveats` block that tells the user:
1. Which shell config file to edit (`.zshrc`, `.bashrc`, `config.fish`).
2. The exact `export`/`set` and `source` lines to add.
3. How to disable the framework's built-in auto-updater (since Homebrew manages updates).
4. Where runtime data goes (read-only Cellar workaround).

**Webapp services**: caveats show `brew services start/stop/restart` commands, the upstream-default listening port, the per-formula env-file variable (`~/.homebrew/services/<formula>.env`) that overrides it, and the Octavo Deck registration. Keep that shape for any new webapp formula.

### Webapp services (the Octavo Deck pattern)

Every local webapp in this tap runs as a `brew services` process on its **upstream default port** and registers a card on Octavo Deck by installing one JSON file into its own keg at `share/octavo-deck/<id>.json`. Full design (schema, endpoints, security model, the checklist for adding a new webapp): **`octavo-deck.md`**.

Registry entry fields: `id`, `title`, `description`, `glyph`, `port` (upstream default), `port_env`, `path`, `service` (brew service/formula name), `health`, `auth` (`none`, `dsh-token-log` or `token-log` — the token variants both extract a fresh launch-token URL from the service logs, honoring the optional `token_param` when it isn't `token`, e.g. ccr's `ccr_web_token`), `logs` (brew-prefix-relative `var/log/...` paths). Type-2 wrappers and type-3 payload formulae both ship one; the `test do` block parses it back and asserts `id`/`port`/`port_env` so a drifted entry fails CI.

**Ports are upstream defaults, overridable per app.** Each formula has a `DEFAULT_PORT` constant and the service must consume the override at run time, via whichever mechanism the upstream supports: a native env var the binary already reads (don't pass an explicit `--port` flag that would shadow it), or the `libexec/<app>-serve` wrapper mapping the namespaced `<APP>_PORT` onto the upstream flag/env. Users override by adding `<NAME>=<port>` to `~/.homebrew/services/<formula>.env` and restarting that service; `brew services` reads only that service's file (`Library/Homebrew/service.rb`), injects it at start, it survives upgrades, and silently skips group/world-writable files (keep env files `0644` or stricter). Octavo Deck parses the same per-formula file, so cards show the *effective* port (plus a warning when two apps share one).

| App (service) | Default port | Override env | Override mechanism |
|---|---|---|---|
| `octavo-deck` | 64700 | `OCTAVO_DECK_PORT` | server env/`--port` |
| `aoe-dashboard` | 7001 (tap-chosen) | `AOE_SERVE_PORT` | serve wrapper `--port` |
| `ccr-service` | 3458 UI (gateway 3456) | `CCR_WEB_PORT` | native `ccr serve` env |
| `hermes-dashboard` | 9119 | `HERMES_DASHBOARD_PORT` | serve wrapper `--port` |
| `hermes-webui` | 8787 | `HERMES_WEBUI_PORT` | native server env |
| `hermes-workspace` | 3000 | `HERMES_WORKSPACE_PORT` | serve wrapper → `PORT` |
| `deepseek-harness` | 3080 | `DSH_WEB_PORT` | serve wrapper `--port` |
| `omnirouter` | 7002 (tap-chosen) | `OMNIROUTER_PORT` | serve wrapper → `PORT` |
| `herdr-service` | 8787 ⚠ collides with hermes-webui | `HERDR_WEBUI_PORT` | serve wrapper `--bind` |

`aoe-dashboard` and `omnirouter` both default upstream to 8080, so their tap defaults are the checked-free 7001/7002 (overrides still work via `AOE_SERVE_PORT`/`OMNIROUTER_PORT`; 7001/7002 verified unused in the tap registry and not listening locally when assigned). The remaining shared upstream default is 8787 (`hermes-webui`/`herdr-service`): run only one of them on 8787 unless you override a port. Gateway ports other tools hard-code (`ccr` 3456, hermes-dashboard 9119) must not move casually.

**Type-3 payload notes** (the payload half of the old Pake formulae, minus the window):

- `hermes-webui`: `Dir["*.py"]` glob + `api/static/scripts`, `.venv` with only the `pyyaml` resource (see its gotchas). The serve wrapper just `cd`s into libexec and execs the venv python; host/port come from the server's own env handling.
- `hermes-workspace`: pnpm install/build + esbuild bundle unchanged (see its gotchas). The serve wrapper pins `HOST=127.0.0.1` (upstream refuses non-loopback binds without a password — keep it that way), maps `HERMES_WORKSPACE_PORT` → `PORT`, sets `NODE_ENV=production`, and `cd`s into libexec so `skills/` resolves.
- `deepseek-harness`: npm install + tree trim unchanged. Serve wrapper: `dsh web --no-open --port "${DSH_WEB_PORT:-3080}"`. `std_npm_args` passes `--ignore-scripts` on purpose — `node-pty` ships prebuilt binaries, so don't add `--build-from-source`/`--foreground-scripts` "fixes".
- `omnirouter`: tarball binary into `bin/omnirouter`; serve wrapper maps `OMNIROUTER_PORT` → `PORT` (the binary reads bare `PORT`; the wrapper keeps the override namespaced anyway).

### octavo-deck (landing page + registry)

`octavo-deck` is a loopback-only landing page at `http://127.0.0.1:64700` listing every registered webapp as a card: effective port, live responding/not-responding dot (HTTP probe of each app's `health` path), brew-service state (`brew services list --json`, merged in `/api/apps`), shared-port warnings, and Start/Stop/Restart/Logs actions. `bin/octavo-deck` plus the keg `.desktop` entry are its "application" face — no compiled window.

Implementation facts that matter when editing it:

- Single formula file: `install` writes a Python-stdlib-only server (`libexec/octavo-deck.py`, inline HTML/CSS/JS in the same file) from a quoted heredoc. There is no build step and no sub-source-tree to keep in sync — edit the heredoc in `Formula/octavo-deck.rb` directly, and keep the Python `VERSION` in step with the formula `version` when bumping.
- Discovery is a request-time glob of `<prefix>/opt/*/share/octavo-deck/*.json` (keg files win; seed fallbacks in the server are filtered to installed formulae via `opt/`/`Cellar/` presence). Uninstalling a formula removes its card because the entry lives in its keg; an unlinked keg (`--no-link`) has no entry visible to the glob, but the seed still cards it via Cellar presence.
- Mutating/log APIs require the per-process token injected into the served page (`X-Octavo-Deck-Token` header, 403 without it) and a loopback `Host` header (421 otherwise); the server also refuses to bind non-loopback hosts. Service actions shell out to `brew services <action> <service>` with the service name taken only from registry entries (allowlist), always with `HOMEBREW_NO_AUTO_UPDATE=1` so a cold cache can't turn a click into an API download.
- `GET /go/<id>` is the one unauthenticated route (browser navigation can't send the header): a plain 302 to the app URL, except token-log apps (`dsh-token-log`/`token-log`), where it extracts the freshest `?token=` URL from the app's service logs and 302s there. Loopback-only is the trust boundary; don't expose the port.
- Testability hooks: `OCTAVO_DECK_PREFIX` overrides brew-prefix discovery and `OCTAVO_DECK_PORT`/`--port` the listen port, so `test do` boots the real server against a fixture prefix (fake keg entry + fake log) and asserts `/healthz`, token auth, `/api/apps`, the `/go` redirect, log tailing, and the 403 on unauthenticated POST. `brew_prefix()` otherwise derives from `HOMEBREW_PREFIX`, then the `brew` on PATH, then known prefixes.

### deepseek-harness (service, token auth)

`dsh web` mints a random per-process launch token, prints `http://127.0.0.1:<port>/?token=<token>` once at startup, and answers plain `/` with 401 — auth cannot be disabled (a signed cookie backed by `$DSH_HOME/.credentials.yaml` only helps after a token exchange). As a long-lived service there is no window to redirect: Octavo Deck's `/go/deepseek-harness` extracts the latest token URL from `var/log/deepseek-harness.log`/`.err` and 302s to it, which is why the registry entry carries `auth: "dsh-token-log"` and both log paths. The token also lands in those logs (loopback service logs; the Deck log viewer is token-gated). Manual fallback is in the caveats (`grep -o 'http://[^ ]*token=[^ ]*' ... | tail -1`). `dsh web` must keep `--no-open` in the service wrapper or it opens the system browser on every restart.


### kilo-desktop (deb repack)

This formula does not build or wrap anything: it downloads the official amd64 `.deb` from the upstream GitHub release and repackages it.

1. `ar x cached_download` unpacks the Debian archive, then `tar -xf data.tar.*` expands it (`binutils` and `xz` are build dependencies).
2. The contents of `usr/lib/kilo-desktop` are installed into `libexec`; `bin/kilo-desktop` is a two-line launcher that `exec`s `#{opt_libexec}/kilo-desktop --no-sandbox "$@"`.
3. The 1024×1024 icon is installed under `share/icons/hicolor`, and a desktop entry with an absolute `Exec`/`Icon` is written to `share/applications` (keg-linked into `$(brew --prefix)/share/applications`); menu visibility needs `$XDG_DATA_DIRS` or a hand-made link — see the gotcha below.

Things to remember:

- **Sandbox**: the deb ships `chrome-sandbox` mode `0755` and has no `postinst`, and Homebrew cannot make it setuid root, so `--no-sandbox` is required on distros that restrict unprivileged user namespaces (Ubuntu 23.10+).
- **Host runtime libraries**: GTK 3, NSS, libsecret, libnotify and AT-SPI are treated as system prerequisites rather than Homebrew dependencies, to avoid a large GUI dependency graph.
- **No bottle**: the download is ~314 MB and the installed keg is ~1.5 GB, so the formula installs from source and `test-kilo-desktop.yml` only installs and tests.
- **Stable channel only**: upstream publishes preview builds several times a day; they are marked prerelease on GitHub and deliberately ignored.
- **No `version` line**: Homebrew detects `1.0.0` from the asset filename, and an explicit `version` fails `brew audit` as redundant. For the same reason the bump workflow calls `brew bump-formula-pr` with `--url` but **without** `--version`.
- **`--version` is not a version probe**: running `kilo-desktop --version` boots the full app. The `test do` block checks files only.
- **Menu entry visibility**: the `.desktop` file is valid (`desktop-file-validate` passes; `kbuildsycoca6 --menutest` places it under Development) and keg-linked into `$(brew --prefix)/share/applications`, but KDE only scans `$XDG_DATA_DIRS` plus `~/.local/share/applications`, and `brew shellenv` does not add the prefix share — so either add `$(brew --prefix)/share` to `XDG_DATA_DIRS` or hand-link it (both in the caveats).
- **The Kilo GitHub org blocks authenticated API access**: `Kilo-Org` has an IP allow list enabled, so every authenticated API request from a GitHub-hosted runner fails with "your IP address is not permitted to access this resource". This is why `livecheck` uses `strategy :page_match` against the public `releases/latest` web page instead of `:github_latest`, and why `bump-kilo-desktop.yml` strips `GH_TOKEN`/`HOMEBREW_GITHUB_API_TOKEN` from its `releases/latest` request. Anonymous requests to `github.com` and `api.github.com` still work.

### freebuff-desktop (deb repack)

Same shape as kilo-desktop: no build or wrapping, just the official amd64 `.deb` repackaged. The differences are in where upstream puts things and how releases are published:

1. The Electron payload lives under `opt/Freebuff/` (capital F) instead of `usr/lib/<name>`: `libexec.install Dir["opt/Freebuff/*"]` puts the `freebuff` binary (lowercase) and `resources/app.asar` in `libexec`, and `bin/freebuff-desktop` execs `#{opt_libexec}/freebuff --no-sandbox "$@"`.
2. The icon is `usr/share/icons/hicolor/512x512/apps/freebuff.png` (512×512, not kilo's 1024×1024), installed as `freebuff-desktop.png`; the generated desktop entry keeps upstream's `Name=Freebuff`, `StartupWMClass=Freebuff` and `MimeType=x-scheme-handler/freebuff;`.
3. The tracked release is the `freebuff-desktop-v<version>` **prerelease** in `CodebuffAI/codebuff-community` (`Freebuff-<version>-linux-amd64.deb` asset). `https://freebuff.com/api/desktop/download/linux` 302s to that asset and is the source of truth for both `livecheck` (`:header_match`) and `bump-freebuff-desktop.yml`; never point either at `releases/latest` or the GitHub releases API, which hide prereleases.

Things to remember:

- **Sandbox**: the deb's `postinst` chowns `chrome-sandbox` to root and chmods it `4755`; Homebrew cannot do either, so the launcher always passes `--no-sandbox` (same as kilo-desktop).
- **Menu entry is a manual link**: the formula intentionally has no `post_install_steps`. For formulae, `base: :home` steps resolve through `Dir.home`, and post-install runs with `HOME` set to a temporary directory that is deleted afterwards, so a symlink created there never reaches the user's real `~/.local/share/applications` (a formula has no `home` method for the step runner to resolve, unlike casks). The desktop entry is installed into the keg/prefix `share/applications`, and `caveats` gives the `ln -sf` command to link it into the user's applications directory, plus the `update-desktop-database` refresh for immediate `freebuff://` handler recognition.
- **Host runtime libraries**: the deb's `Depends:` is `libgtk-3-0, libnotify4, libnss3, libxss1, libxtst6, xdg-utils, libatspi2.0-0, libuuid1, libsecret-1-0` (+ recommends `libappindicator3-1`). Like kilo-desktop these are treated as system prerequisites named in `caveats`, not Homebrew dependencies.
- **No bottle, explicit `version` line**: ~171 MB download, ~586 MB installed payload, so `test-freebuff-desktop.yml` only installs and tests. Homebrew mis-detects the version from `Freebuff-0.0.211-linux-amd64.deb` as `64` (from `amd64`), so the formula carries `version "0.0.211"` and the bump workflow passes `--version` — the opposite of kilo-desktop, whose `kilo-desktop_1.0.1_amd64.deb` name parses correctly and must not gain a redundant `version` line.
- **License**: the deb declares `License: unknown` and the binary is proprietary, hence `license :cannot_represent` (the MIT `license` field on the `codebuff-community` repo describes that showcase repo, not the desktop binary).
- **Prerelease channel is the release channel**: every `freebuff-desktop-v*` tag the website's download endpoint points at is marked prerelease on GitHub. That is upstream's stable distribution channel, not a beta to filter out.

### hermes-webui (service)

Wraps `nesquena/hermes-webui`, a dependency-light Python server (`server.py` + `api/` + `static/`) with no build step:

1. Every top-level `*.py` module is installed into `libexec` along with `api/`, `static/` and `scripts/`; docs, tests, container files and Nix expressions stay out of the installed payload. Use `Dir["*.py"]` rather than a file list: upstream adds startup modules (e.g. `startup_memory_limits.py` in v0.52.757) that `server.py` imports at module scope, and a missing one makes the server exit before it binds the port.
2. `virtualenv_create(libexec/".venv", "python@3.13")` plus the `pyyaml` resource provide the only hard dependency. The venv is named `.venv` on purpose: `api/config.py` resolves `REPO_ROOT/.venv` when it looks for a Python interpreter.
3. The service entry point is `libexec/hermes-webui-serve` (cd into libexec, exec the venv python on `server.py`; host/port come from the server's own `HERMES_WEBUI_HOST`/`HERMES_WEBUI_PORT` env handling, upstream defaults 127.0.0.1:8787).
4. `test do` boots `server.py` on a free port and asserts `GET /health` returns 200, so CI exercises the real payload after the source build.

Notes:

- `cryptography` (upstream's optional passkey/WebAuthn support) is deliberately not bundled — building it from source needs Rust. Password auth via `HERMES_WEBUI_PASSWORD` works without it.
- Chat needs a running Hermes Agent gateway; the UI starts without one and reports the agent as offline.
- Session state follows upstream defaults (`~/.hermes`) unless `HERMES_WEBUI_STATE_DIR` is set.

### hermes-workspace (service)

Wraps `outsourc-e/hermes-workspace`, a TanStack Start (Vite) app. `install` is the heaviest build in the tap:

1. `pnpm install --frozen-lockfile` with explicit `--allow-build` flags. pnpm 12 aborts with `ERR_PNPM_IGNORED_BUILDS` unless every scripted dependency was classified: `esbuild` and `unrs-resolver` are allowed, `electron`/`electron-winstaller` are denied. `--store-dir` keeps the store inside `buildpath`.
2. `pnpm build` writes `dist/client` (static assets) and `dist/server` (the SSR handler).
3. `pnpm exec esbuild server-entry.js --bundle --format=esm --banner:js=...` bundles the SSR server and every runtime dependency into `libexec/server.mjs` (~21 MB). Shipping `node_modules` instead would be ~1 GB. The banner installs a real `require` via `createRequire`, because CJS dependencies (`react-dom`) call `require` for Node builtins and plain ESM output crashes on them.
4. The serve wrapper runs `node server.mjs` with `HOST=127.0.0.1` pinned, `PORT` mapped from `HERMES_WORKSPACE_PORT` (upstream default 3000), `NODE_ENV=production`, and `cd`s into `libexec` so `skills/` resolves.
5. `test do` boots `server.mjs` on a free port and asserts `GET /` returns 200.

Notes:

- `server-entry.js` is upstream's Node HTTP wrapper around `dist/server/server.js`. `node dist/server/server.js` exits immediately and `package.json`'s `start` script still points at a stale `.output/server/index.mjs`, so always go through `server-entry.js`.
- The Workspace is a control plane for a Hermes Agent gateway: `HERMES_API_URL` (default `http://127.0.0.1:8642`) and `HERMES_DASHBOARD_URL` (default `http://127.0.0.1:9119`), both settable via `hermes-workspace.env`. Without a gateway the UI still opens and reports the agent as offline.

## Convention: pin commit hashes with `git-synced`

When updating untagged formulae (oh-my-zsh, oh-my-bash), the commit hash used in the `url` must match a commit from the upstream repository's default branch. The autobump workflow uses `--bump-synced` to enforce this.

## Gotchas

- **LSP type errors on formula files are normal**: Homebrew's Ruby DSL (`desc`, `homepage`, `url`, `sha256`, `libexec`, `opt_libexec`, `shell_output`, `livecheck`, `prefix`, `opt_prefix`, etc.) is not resolvable by standard Ruby LSP. The project diagnostics shown by LSP are expected and harmless.
- **`brew style` is strict**: Homebrew enforces RuboCop rules. A common violation is line length in test blocks — wrap long lines with `\` continuation or split into multiple lines.
- **`brew test --HEAD` requires the formula to be installed**: `brew test` won't work on an uninstalled formula. Use `brew install --build-from-source` first, then `brew test`.
- **oh-my-fish upgrades wipe user-installed packages**: Since `omf install` writes into `$OMF_PATH/pkg` (which is inside the Homebrew keg), `brew upgrade oh-my-fish` removes them. The caveats warn about this.
- **`brew trust` needed on brew 6+**: `brew tap coetzeer/homebrew-octavo` must be followed by `brew trust coetzeer/octavo` once, or installs will be refused.
- **Commit messages use a specific format**: Untagged formula updates use `"Update <formula> to <abbreviated commit> (<date>)"` e.g. `"Update oh-my-zsh to commit 8a5b3930 (2026-09-06)"`.
- **`hermes-dashboard` depends on `hermes-agent`**: The `depends_on "hermes-agent"` line requires `hermes-agent` to exist as a formula in the same tap or another tapped repository. If it's not yet added, `brew install hermes-dashboard` will fail with a "no available formula" error — the dependency is declared preemptively.
- **`hermes-dashboard` uses `service` block**: The `brew services` system generates a launchd plist on macOS and a systemd unit on Linux. The `environment_variables` and `run` paths use `Dir.home` evaluated at formula load time, so the service file is baked with the full absolute path for the user running `brew services start`.
- **`hermes-dashboard` uses `std_service_path_env`**: The PATH includes Homebrew's standard service path via `std_service_path_env` helper, prepended with the hermes-agent venv and node binary paths.
- **`ccr-service` depends on homebrew-core's `claude-code-router`**: The wrapper adds only the `service` block; the dependency installs the `ccr` npm CLI (requires `node`). The service runs `ccr serve --no-open` in the foreground (management UI on port 3458, model gateway on port 3456). `ccr start` must NOT be used in the service block — it daemonizes and would exit, causing a restart loop under `keep_alive`.
- **`aoe-dashboard` must pass `--foreground` to `aoe serve`**: `aoe serve` daemonizes by default (its documented systemd mode is `--foreground`); without it the service parent exits, `keep_alive` restarts it, and each restart fails with "Cannot verify the existing daemon; refusing replacement" against its own daemon child. Also note aoe keeps a single daemon per machine: a standalone/TUI-autostarted `aoe serve` (upstream default 8080, token auth) blocks the service (tap-chosen 7001) the same way — run one or the other, see the caveats. And aoe 1.28 refuses `--auth=none` without `--behind-proxy`, so the service uses default token auth with the Deck's `/go` token-log redirect (like dsh) instead of the old passwordless `--auth none`.
- **Wrapper formulae need a real file in the keg**: Brew's empty-installation check ignores `INSTALL_RECEIPT.json`, so writing that file does not prevent "Empty installation" failures in `brew test-bot`. `ccr-service` and `hermes-dashboard` install a `libexec/SERVICE_WRAPPER` marker instead (hermes-dashboard was migrated off `INSTALL_RECEIPT.json` with the Octavo Deck change). `hermes-dashboard` still cannot install anywhere until a `hermes-agent` formula exists to satisfy its preemptive `depends_on`.
- **`deepseek-harness` skips npm install scripts on purpose**: `std_npm_args` passes `--ignore-scripts`, and `node-pty` works because it ships prebuilt `prebuilds/linux-*/pty.node` binaries. Do not add `--build-from-source`/`--foreground-scripts` "fixes"; they pull in a full node-gyp toolchain for no benefit.
- **Deprecated `*-desktop` shims**: the seven old Pake names (`aoe-desktop`, `ccr-desktop`, `deepseek-harness-desktop`, `herdr-desktop`, `hermes-webui-desktop`, `hermes-workspace-desktop`, `omnirouter-desktop`) are minimal formulae with `deprecate! ... replacement_formula:` that `depends_on` their service replacement and install only a `libexec/REPLACED` marker, so `brew upgrade <old>` pulls in the replacement; users then `brew uninstall <old>` (the replacement stays). They auto-disable a year after deprecation (Dec 2027) — delete the shim files before then. Shims intentionally ship no Octavo Deck registry entry, or the Deck would show the app twice.
- **`herdr-service` relies on the upstream tap**: the binary comes from `alecuba16/tap/herdr-webui` (tapped separately; without it, install fails to resolve `herdr-webui`). Never rename our wrapper back to `herdr-webui`: two taps cannot both keg-link `bin/herdr-webui`, and the upstream formula ships its own brew service on the same port — users must start only one of `herdr-service` (this tap, Deck-registered) or `herdr-webui` (upstream). Our wrapper's `url` is only a fetch formality tracking upstream releases.
- **Octavo Deck shell-outs**: service actions run `brew services` as a subprocess with `HOMEBREW_NO_AUTO_UPDATE=1` (a cold brew cache otherwise turns `/api/apps` into a multi-second API download) and service names allowlisted from registry entries only. The API token rotates every Deck restart and is injected into the served page; `/go/<id>` is unauthenticated by necessity (browser navigation), so the Deck's loopback bind + Host check are the whole trust boundary — never bind it off-loopback or tunnel it. Residual risk (accepted/documented in octavo-deck.md §4): TCP loopback has no peer-credential check (`SO_PEERCRED` is AF_UNIX-only), so another local OS account could fetch the page token — single-user-machine assumption.
- **Octavo Deck registry scan**: entries come from globbing `<prefix>/opt/*/share/octavo-deck/*.json` at request time, so a `--no-link` keg's entry is invisible (the built-in seed still cards it via Cellar presence, filtered to installed formulae only — keep the seed in step when a default port or log path changes). A card's port is the `<formula>.env`-resolved effective port, not necessarily the keg's `port`.
- **Desktop menu entries cannot be linked into `~/.local/share/applications` from a formula**: `post_install_steps` with `base: :home` / `target_base: :home` looks right, but Homebrew 7 runs formula post-install sandboxed with `HOME` replaced by an `mktmpdir` (`Formula#run_post_install` / `common_sandbox_env`), and `InstallSteps::Runner#root_path` falls back to `Pathname(Dir.home)`, which follows `$HOME` — so the symlink is created in the ephemeral temp home and deleted when it exits, while `brew postinstall` still exits 0. The sandbox also grants no write to the real home (only Cellar/prefix link dirs/temp/cache). Verified with `kilo-desktop` on Homebrew 7.0.21 (2026-12-11): no symlink in the real `~/.local/share/applications` for any desktop formula, despite the entry being valid and keg-linked into `$(brew --prefix)/share/applications`. Do not re-add `post_install_steps` home symlinks; keep the entry in `share/applications` and document `$XDG_DATA_DIRS` / hand-made `ln -s` + `kbuildsycoca6 --noincremental` (KDE) in the caveats, as the desktop formulae now do.
- **`hermes-webui` only bundles PyYAML**: `resource "pyyaml"` is built from the PyPI sdist into `libexec/.venv`. Adding `cryptography` would require a full Rust/OpenSSL build at install time; password auth covers the gap.
- **`hermes-webui` must install new top-level modules**: `server.py` imports sibling modules directly (`startup_memory_limits.py` arrived in v0.52.757), and the formula globs `Dir["*.py"]` so a bump cannot leave one out. The `test do` block writes the server's stdout/stderr to `server.log` and `flunk`s with its contents if `/health` never answers, instead of dying with `NoMethodError` on a nil response.
- **`hermes-workspace` needs `--allow-build` flags**: with pnpm 12 a bare `pnpm install --frozen-lockfile` fails on `ERR_PNPM_IGNORED_BUILDS`. Keep esbuild and `unrs-resolver` allowed and electron denied; `--ignore-scripts` does not silence the error.
- **`hermes-workspace` bundles the SSR server with esbuild**: the ESM output needs the `--banner:js` `createRequire` shim, otherwise `react-dom` throws `Dynamic require of "util" is not supported`. Re-test `node server.mjs` after upgrading upstream.
- **Webapp ports are upstream defaults** (see the table under "Webapp services"), with tap-chosen exceptions `octavo-deck` 64700 and `aoe-dashboard` 7001 / `omnirouter` 7002 (both upstream-default 8080, de-collided; check 7xxx stays free in the registry table before assigning more). 8787 is still shared by `hermes-webui`/`herdr-service`; override via `~/.homebrew/services/<formula>.env` (per-formula files; the Deck resolves and displays the effective port and flags shares). Brew skips env files that are group/world-writable or belong to root services.
- **`deepseek-harness` token failures**: a Deck card that 401s or a `/go/deepseek-harness` 404 means the token line is missing from the service logs — usually the service is stopped, crashed before printing, or its log was rotated (`keep_alive` restarts re-print a fresh token each time; the Deck takes the last match across `var/log/deepseek-harness.log`/`.err` by mtime). Use the Deck Logs view to diagnose instead of guessing.
- **`octavo-deck` edits**: the server is a quoted heredoc inside `Formula/octavo-deck.rb`; `brew style` checks the Ruby, not the embedded Python/JS, so syntax-check the Python separately (extract the heredoc body) and keep the Python `VERSION` synced with the formula `version`. The `test do` fixture (`OCTAVO_DECK_PREFIX` + fake keg/log) is the fastest way to exercise endpoints in CI.
- **`kilo-desktop` is a deb repack, not a Pake build**: `ar`/`xz` are build dependencies, and the launcher always passes `--no-sandbox` because the deb's `chrome-sandbox` is not setuid. Do not add a Pake/Rust build step or a bottle here; the installed keg is ~1.5 GB.
- **`kilo-desktop` must not carry a `version` line**: Homebrew detects `1.0.0` from `kilo-desktop_1.0.0_amd64.deb`, and `brew audit` rejects an explicit version as redundant. The autobump workflow therefore omits `--version` so `bump-formula-pr` does not insert one.
- **`kilo-desktop --version` launches the app**: it is not a headless version probe, so the formula test checks the installed files instead.
- **`kilo-desktop` livecheck must not touch the GitHub API**: `Kilo-Org` enforces an IP allow list that rejects authenticated API requests from GitHub-hosted runners, so `strategy :github_latest` fails `brew livecheck` in CI. The formula scrapes `releases/latest` with `:page_match` instead; keep it that way, and keep `bump-kilo-desktop.yml`'s `releases/latest` request free of `GH_TOKEN`/`HOMEBREW_GITHUB_API_TOKEN`.
- **`freebuff-desktop` livecheck must not use GitHub strategies**: every `freebuff-desktop-v*` release in `CodebuffAI/codebuff-community` is a prerelease, and both `:github_latest` and `:github_releases` skip prereleases (the REST list endpoint hides them too), so they would report nothing forever. `livecheck` uses `:header_match` on the freebuff.com download redirect instead; keep `bump-freebuff-desktop.yml` reading that redirect rather than `releases/latest`.
- **`freebuff-desktop` is a deb repack with kilo's caveats**: `ar`/`xz` build dependencies, payload from `opt/Freebuff/*` (not `usr/lib/freebuff-desktop`), 512×512 icon, launcher always passes `--no-sandbox` because the deb's `chrome-sandbox` would need a root-owned setuid helper, host libraries from the deb's `Depends:` are system prerequisites, and there is no bottle (~171 MB download, ~586 MB keg). It **must** carry an explicit `version` line (and its bump workflow must pass `--version`): Homebrew mis-detects `Freebuff-<version>-linux-amd64.deb` as version `64` from `amd64`, unlike kilo's underscore-separated asset name, which parses correctly and must not gain a redundant `version` line. Removing freebuff's `version` line breaks `brew info`/`livecheck` version reporting.
- **`freebuff-desktop --version` launches the app**: it is not a headless version probe, so (like kilo-desktop) the formula test checks the installed files instead.

## CI/CD

- **test-*.yml (test-bot)**: `test-oh-my-*.yml`, `test-ccr-service.yml`, `test-hermes-dashboard.yml` and `test-aoe-dashboard.yml` run `brew test-bot` on `macos-26` and `ubuntu-latest` (inside the Homebrew container) to cover tap syntax and formula installation. There is no longer a single `tests.yml`; the webapp-service and deb-repack formulae use separate source-build workflows below.
- **test-<formula>.yml (source build)**: One workflow per converted webapp (`test-octavo-deck.yml`, `test-hermes-webui.yml`, `test-hermes-workspace.yml`, `test-deepseek-harness.yml`, `test-omnirouter.yml`, `test-herdr-service.yml`), same shape as `test-kilo-desktop.yml`: `brew style`, `brew audit --new`, `brew livecheck`, `brew install --build-from-source`, `brew test` on `ubuntu-24.04`. No host WebKitGTK/Rust deps anymore (that was the Pake build's composite action, now deleted). The deprecated `*-desktop` shims have no dedicated workflow; tap-syntax coverage comes from the test-bot jobs and the style/audit runs in review.
- **autobump.yml**: Scheduled daily at 14:10 UTC. Runs `brew bump --no-fork --open-pr` to auto-update formulae. Only triggers on PR merge to `main` or schedule. The tagged-release webapps (`aoe-dashboard`, `ccr-service`, `hermes-dashboard`, `hermes-webui`, `hermes-workspace`, `oh-my-fish`) are bumped here; asset-tarball (`omnirouter`, `herdr-service`), npm (`deepseek-harness`) and deb (`kilo-desktop`, `freebuff-desktop`) formulae keep dedicated bump workflows below. `octavo-deck` is never autobumped (manual version).
- **bump-deepseek-harness.yml**: Scheduled daily at 15:10 UTC (plus `workflow_dispatch` and pushes touching its own file). Reads the npm `latest` tag for `@deepseek-ai/dsh`, compares it with the version pinned in the formula, then runs `brew bump-formula-pr --write-only --url=... --version=... --no-audit` on branch `bump-deepseek-harness-<version>` and opens the PR with `gh`. It skips when a PR for that branch already exists.
- **bump-omnirouter.yml** / **bump-herdr-service.yml**: Scheduled daily at 15:30 UTC (plus `workflow_dispatch` and pushes touching their own file). Run `brew bump --no-fork --open-pr` for the single formula; their `url`s are versioned release-asset tarballs, so they stay out of the generic autobump list.
- **test-kilo-desktop.yml**: Runs `brew style`, `brew audit --new`, `brew livecheck`, `brew install --build-from-source` and `brew test` on `ubuntu-24.04` for `Formula/kilo-desktop.rb`. There is no bottle step: the formula only repackages the upstream `.deb`.
- **bump-kilo-desktop.yml**: Scheduled daily at 16:50 UTC (plus `workflow_dispatch` and pushes touching its own file). Reads `releases/latest` for `Kilo-Org/kilo-desktop` (GitHub excludes prereleases), selects the `kilo-desktop_*_amd64.deb` asset, and runs `brew bump-formula-pr --write-only --url=... --no-audit` on branch `bump-kilo-desktop-<version>` before opening the PR with `gh`. It deliberately omits `--version` so no redundant version stanza is added.
- **test-freebuff-desktop.yml**: Runs `brew style`, `brew audit --new`, `brew livecheck`, `brew install --build-from-source` and `brew test` on `ubuntu-24.04` for `Formula/freebuff-desktop.rb`. There is no bottle step: the formula only repackages the upstream `.deb`.
- **bump-freebuff-desktop.yml**: Scheduled daily at 17:30 UTC (plus `workflow_dispatch` and pushes touching its own file). Reads the first `Location` header of `https://freebuff.com/api/desktop/download/linux` (upstream's current `freebuff-desktop-v*` prerelease asset in `CodebuffAI/codebuff-community` — GitHub's `releases/latest` and release-list endpoints hide prereleases), validates the `Freebuff-<version>-linux-amd64.deb` URL, and runs `brew bump-formula-pr --write-only --url=... --version=... --no-audit` on branch `bump-freebuff-desktop-<version>` before opening the PR with `gh`. Unlike kilo's workflow it passes `--version`, because Homebrew mis-detects this asset filename's version as `64`.
- **dependabot.yml**: Weekly updates for GitHub Actions, grouped into one update stream.
- **auto-merge-dependabot.yml**: Scheduled daily at 17:20 UTC (plus `workflow_dispatch`). Merges open Dependabot PRs with `--squash --match-head-commit`. Dependabot PRs only touch `.github/workflows/**` and every `test-*.yml` is `paths:`-filtered to its own formula, so they never get checks; `auto-merge.yml` skips any PR with an empty `statusCheckRollup`, which would leave them open forever. This job therefore allows an empty check set and only requires successful checks when a PR actually has any, and skips PRs that are not `MERGEABLE` (conflicts). Mergeability is read in a short retry loop because GitHub returns `UNKNOWN` on the first read while it computes the merge commit.
- **publish.yml**: Removed; this tap no longer publishes build artifacts.

## Shell config

CI workflows use `bash -xeuo pipefail {0}` shell. All formulae use `shell_output(...)` for test commands, typically with `2>/dev/null` to suppress framework chatter.
