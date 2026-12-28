# AGENTS.md — homebrew-octavo

This Homebrew tap distributes shell frameworks, local webapps managed by brew services and listed in Octavo Deck, and two repackaged Electron apps. The former Pake/Tauri desktop formulae are deprecated shims to service replacements; see octavo-deck.md.

## Project structure

- Shell frameworks: Formula/oh-my-{zsh,bash,fish}.rb.
- Deck: Formula/octavo-deck.rb (server is embedded in the formula).
- Type-2 service wrappers: hermes-dashboard (preemptive hermes-agent dependency), ccr-service (core claude-code-router), aoe-dashboard (core aoe), herdr-service (alecuba16/tap/herdr-webui).
- Type-3 services that package payloads: hermes-webui, hermes-workspace, deepseek-harness, omnirouter (Linux only), orca-server (Linux x86-64/arm64).
- Linux amd64 repacks: kilo-desktop, freebuff-desktop and orca-ide-desktop.
- Deprecated service shims: aoe-desktop, ccr-desktop, deepseek-harness-desktop, herdr-desktop, hermes-webui-desktop, hermes-workspace-desktop, omnirouter-desktop.

## Essential commands

- Lint: brew style {formula.rb}
- New formula audit: brew audit --new-formula {formula.rb}
- Source install: brew install --build-from-source {formula.rb}
- Test an installed formula: brew test --HEAD {formula}
- Bump all: brew bump --open-pr --formulae --tap=coetzeer/homebrew-octavo
- Bump one: brew bump --open-pr {formula}

## Formula conventions

Archive formulae pin an upstream URL and matching SHA-256; service wrappers may use a fetch-formality URL, while deepseek-harness and the desktop repacks use npm/.deb assets. Frameworks install into libexec and test a known init output in a non-interactive shell. Do not put sourced frameworks in prefix or bin.

Framework caveats name the shell config (.zshrc, .bashrc or config.fish), give exact source/export or fish set lines, explain how to disable upstream auto-updates, and identify writable runtime-data locations. Webapp caveats show brew services start/stop/restart, the upstream default port, the per-formula env-file override and Deck registration.

Versioning:

- oh-my-fish, hermes-dashboard, ccr-service, aoe-dashboard, hermes-webui and hermes-workspace follow upstream tags.
- deepseek-harness exactly tracks npm latest for @deepseek-ai/dsh. Use https://registry.npmjs.org/@deepseek-ai/dsh/-/dsh-{version}.tgz, JSON livecheck at registry.npmjs.org/@deepseek-ai/dsh/latest, and its dedicated bump workflow.
- omnirouter and herdr-service use versioned release-asset tarballs, so retain dedicated bump workflows.
- orca-server's URL is the upstream server checksum manifest; the server resource selects Linux x86-64/arm64 archives. bump-orca-server.yml verifies the manifest and both downloads before atomically updating all URLs/checksums.
- orca-ide-desktop follows stable stablyai/orca tags via the amd64 .deb release asset (`orca-ide_{version}_amd64.deb`); Homebrew parses the version from that URL, so do not add a version stanza. Its launcher is `orca-ide-desktop` to avoid colliding with `bin/orca-ide` from orca-server.
- octavo-deck is in this tap: its URL is a pinned tap commit for fetch formality, livecheck is skipped, and version is manual.
- kilo-desktop tracks stable releases only. Its kilo-desktop_{version}_amd64.deb URL parses the version; do not add a version stanza. Use page_match on releases/latest because authenticated GitHub API access is blocked for Kilo-Org.
- freebuff-desktop tracks freebuff-desktop-v* prereleases, the upstream distribution channel. Use the freebuff.com download redirect for header_match livecheck and its bump workflow. Match the asset filename because Homebrew merges redirect headers; capture the first Location before it is signed. Keep an explicit version: Homebrew parses amd64 as version 64 from the asset name.

Shell frameworks use libexec.install Dir["*"].

Webapp formulae use a service block (launchd on macOS, systemd on Linux). Type 2 wrappers (aoe-dashboard, ccr-service, hermes-dashboard, herdr-service) install a real marker/wrapper file, the service definition and a Deck registry entry; their URLs are fetch formalities. Type 3 formulae (hermes-webui, hermes-workspace, deepseek-harness, omnirouter) install payload, a service wrapper and registry entry.

## Webapp services and Octavo Deck

Every local app runs on its upstream default port and installs one JSON registry file at share/octavo-deck/{id}.json. Schema, endpoints, security and the add-app checklist are in octavo-deck.md. Entries contain id, title, description, glyph, upstream port, namespaced port_env, path, service name, health path, auth and brew-prefix-relative log paths. Auth is none, dsh-token-log or token-log; token-log extracts the newest launch URL and honors token_param when the query key is not token (ccr uses ccr_web_token). Tests parse the entry and assert id, port and port_env.

Each formula has DEFAULT_PORT. The service must honor its namespaced override through an upstream env var or wrapper mapping; do not pass a flag that shadows a native env var. Users set the override in ~/.homebrew/services/{formula}.env and restart the service. Brew loads only that formula's file, preserves it across upgrades, and skips group/world-writable files; use permissions 0644 or stricter. Deck displays the effective port and warns on collisions.

| Service | Default | Override | Mechanism |
|---|---:|---|---|
| octavo-deck | 64700 | OCTAVO_DECK_PORT | Server env or --port |
| aoe-dashboard | 7001 | AOE_SERVE_PORT | Wrapper --port |
| ccr-service | UI 3458; gateway 3456 | CCR_WEB_PORT | Native ccr serve env |
| hermes-dashboard | 9119 | HERMES_DASHBOARD_PORT | Wrapper --port |
| hermes-webui | 8787 | HERMES_WEBUI_PORT | Native server env |
| hermes-workspace | 3000 | HERMES_WORKSPACE_PORT | Wrapper to PORT |
| deepseek-harness | 3080 | DSH_WEB_PORT | Wrapper --port |
| omnirouter | 7002 | OMNIROUTER_PORT | Wrapper to PORT |
| orca-server | 6768 | ORCA_SERVER_PORT | Wrapper --port |
| herdr-service | 8787 | HERDR_WEBUI_PORT | Wrapper --bind |

aoe-dashboard and omnirouter both default upstream to 8080; tap defaults 7001/7002 are checked free. hermes-webui and herdr-service both default to 8787; run only one there or override it. Do not casually move hard-coded gateway ports 3456 (ccr) or 9119 (Hermes Dashboard). Keep tap-chosen ports unique in the registry.

Type-3 service details:

- hermes-webui installs every top-level *.py plus api/, static/ and scripts/. Its .venv contains only PyYAML. The wrapper cd's to libexec and runs venv Python; upstream handles host/port.
- hermes-workspace builds with pnpm, bundles the SSR server with esbuild, and runs server.mjs from libexec. Pin HOST=127.0.0.1, map HERMES_WORKSPACE_PORT to PORT, set NODE_ENV=production, and keep the working directory so skills/ resolves.
- deepseek-harness runs dsh web --no-open, passing DSH_WEB_PORT or default 3080 to --port. npm install intentionally skips scripts; node-pty has prebuilt binaries, so do not add build-from-source or foreground-scripts.
- omnirouter installs the tarball binary in bin; its wrapper maps OMNIROUTER_PORT to the binary's PORT env.
- orca-server keeps the upstream server-only Linux bundle together in libexec, runs orca-ide serve --supervise --no-pairing on 127.0.0.1 with an explicit --port, and pairs via orca-ide pair. Its registry entry sets open: false because the WebSocket runtime has no browser UI.

### Octavo Deck implementation

Deck is a loopback-only page at 127.0.0.1:64700. It shows effective ports, HTTP health, brew service state, shared-port warnings, and Start/Stop/Restart/Logs actions. bin/octavo-deck and the keg desktop entry are its application face; there is no compiled window. Its Python stdlib server and inline HTML/CSS/JS are written by a quoted heredoc in Formula/octavo-deck.rb; edit that file directly and sync Python VERSION with formula version. brew style does not validate embedded Python/JS, so syntax-check Python separately.

Discovery scans {prefix}/opt/*/share/octavo-deck/*.json at request time. Uninstall removes the keg entry; a --no-link keg is not found by the glob, so built-in seed entries also cover installed formulae detected in opt/ or Cellar/. Keep seeds aligned with default ports and log paths. Cards show the env-file-resolved port.

Mutating/log APIs require the per-process X-Octavo-Deck-Token header and a loopback Host (403/421 otherwise); the server must refuse non-loopback binds. Service names come only from registry entries, and brew services subprocesses set HOMEBREW_NO_AUTO_UPDATE=1. GET /go/{id} is unauthenticated for browser navigation and redirects to the app; token-log apps redirect to the freshest launch-token URL in logs. This route relies on loopback as its trust boundary: never expose or tunnel Deck. TCP loopback has no peer-credential check; the documented assumption is a single-user machine.

OCTAVO_DECK_PREFIX and OCTAVO_DECK_PORT/--port enable tests against a fixture prefix. The test boots the real server and covers /healthz, token auth, /api/apps, /go redirects, log tailing and unauthenticated POST rejection. brew_prefix() checks HOMEBREW_PREFIX, brew on PATH, then known prefixes.

### deepseek-harness authentication

dsh web creates a random per-process launch token, logs http://127.0.0.1:{port}/?token={token}, and returns 401 for plain /. Auth cannot be disabled; the credentials cookie backed by $DSH_HOME/.credentials.yaml only works after token exchange. Keep --no-open in the service wrapper. Register auth as dsh-token-log and both log paths so /go/deepseek-harness can redirect to the latest token URL. Manual fallback in caveats: grep the URL containing token= from the service logs. The Deck log viewer is token-gated.

## Desktop .deb repacks

See deb-repacks.md for the full how-to on installing a .deb via a Homebrew formula.

All three desktop formulae repackage upstream amd64 .deb files without building an app. Use ar and xz to unpack, install payload into libexec, and launch with --no-sandbox: Homebrew cannot set chrome-sandbox setuid root. Runtime GUI libraries are host prerequisites, not Homebrew dependencies. --version launches the app, so tests check installed files only. No bottles; test workflows install and test from source.

Kilo-specific details:

- Unpack with ar and tar (binutils and xz build dependencies). Payload is usr/lib/kilo-desktop; launcher runs the libexec binary. The deb has chrome-sandbox mode 0755 and no postinst, so Homebrew cannot set it setuid root; --no-sandbox is required on systems restricting unprivileged user namespaces. Install the 1024x1024 icon and an absolute-path desktop entry in share/applications.
- Track stable releases only; preview tags are prereleases. Livecheck scrapes releases/latest via page_match. Kilo-Org rejects authenticated API calls from GitHub-hosted runner IPs, so the bump workflow's releases/latest request must strip GH_TOKEN and HOMEBREW_GITHUB_API_TOKEN. Anonymous requests work.
- Do not state version; Homebrew parses it from kilo-desktop_{version}_amd64.deb and audit rejects redundancy. Bump with --url and no --version.
- GTK 3, NSS, libsecret, libnotify and AT-SPI are host prerequisites. The desktop entry is keg-linked to prefix/share/applications, but KDE scans XDG_DATA_DIRS and ~/.local/share/applications; brew shellenv does not add the prefix share. Caveats should say to add brew --prefix/share to XDG_DATA_DIRS or hand-link the entry. ~314 MB download, ~1.5 GB installed.

Freebuff-specific details:

- Payload is opt/Freebuff/*; binary is lowercase freebuff. Install the 512x512 freebuff icon and preserve Name=Freebuff, StartupWMClass=Freebuff and MimeType=x-scheme-handler/freebuff;.
- Track freebuff-desktop-v* prereleases in CodebuffAI/codebuff-community; this is the upstream stable channel. GitHub latest/release-list strategies hide them. https://freebuff.com/api/desktop/download/linux redirects to the current asset; livecheck uses header_match to match the asset filename because Homebrew merges redirect headers and overwrites the first Location with the signed URL. The bump workflow captures the first Location before signing.
- Keep explicit version and pass --version when bumping: Homebrew reads amd64 as version 64 from Freebuff-{version}-linux-amd64.deb. License is :cannot_represent (the desktop binary is proprietary; upstream repo MIT does not cover it).
- Host prerequisites from the deb include GTK 3, libnotify, NSS, XSS, XTST, xdg-utils, AT-SPI, libuuid and libsecret; do not add these as Homebrew dependencies. ~171 MB download, ~586 MB installed. Do not use formula post_install_steps to link desktop entries into a real user's home: Homebrew 7 runs them with a temporary HOME and sandbox. Install into share/applications and document XDG_DATA_DIRS or manual linking in caveats. KDE may need kbuildsycoca6 refresh; freebuff caveats also show update-desktop-database for URI handler recognition.

Orca IDE-specific details:

- Payload is opt/Orca/*; Electron binary is orca-ide (chrome-sandbox mode 0755, postinst chmods it 4755). Install the 512x512 orca-ide.png icon and a desktop entry preserving Name=Orca, StartupWMClass=orca-ide and MimeType=x-scheme-handler/orca;. Do not link the bundled `resources/bin/orca-ide` CLI: that name belongs to orca-server.
- License is MIT (upstream stablyai/orca repo, despite `License: unknown` in the .deb control). Host prerequisites from the deb's Depends include GTK 3, NSS, libnotify, AT-SPI, libsecret, xdg-utils, xdotool, xclip and xvfb. ~257 MB download, ~833 MB installed.
- `:github_latest` livecheck on stablyai/orca/releases/latest works (unlike Kilo-Org). bump-orca-ide-desktop.yml reads the release API, bumps with `--url` and no `--version`, and checks the recomputed sha256 against the release asset digest.

## hermes-webui

Wrap nesquena/hermes-webui without a build step: install Dir["*.py"] plus api/, static/ and scripts/, since server.py imports sibling startup modules. Build libexec/.venv with python@3.13 and the PyYAML resource; api/config.py expects .venv. The wrapper runs server.py from libexec; HERMES_WEBUI_HOST/HERMES_WEBUI_PORT handle host/port (default 127.0.0.1:8787). Test /health against a free port and include server log output on startup failure rather than dereferencing a nil response.

Do not bundle cryptography: optional passkey support needs Rust/OpenSSL; password auth via HERMES_WEBUI_PASSWORD works. Chat needs the Hermes Agent gateway. Session data defaults to ~/.hermes; HERMES_WEBUI_STATE_DIR overrides it.

## hermes-workspace

Build outsourc-e/hermes-workspace with pnpm 12 and esbuild. pnpm install --frozen-lockfile needs explicit --allow-build for esbuild and unrs-resolver and denial for electron/electron-winstaller; keep the store under buildpath with --store-dir. Build dist/client and dist/server, then bundle server-entry.js as ESM server.mjs (~21 MB) with a createRequire banner; CJS dependencies such as react-dom need Node builtin require. Do not ship the ~1 GB node_modules tree.

Run server.mjs, not dist/server/server.js (exits immediately) or the stale package start target. Wrapper pins HOST=127.0.0.1 (required without password), maps HERMES_WORKSPACE_PORT to PORT, sets NODE_ENV=production and cd's to libexec. Test GET / on a free port. HERMES_API_URL defaults to 127.0.0.1:8642 and HERMES_DASHBOARD_URL to 127.0.0.1:9119; both can be set in hermes-workspace.env. UI works without a gateway and shows offline status.

## Other gotchas

- Formula Ruby DSL diagnostics from standard Ruby LSP are expected; Homebrew supplies desc, url, libexec, shell_output, livecheck, prefix, etc. brew style is strict, especially line lengths in tests. brew test --HEAD needs the formula installed first.
- On brew 6+, users run brew trust coetzeer/octavo after tapping. oh-my-fish upgrades remove packages installed inside its keg at $OMF_PATH/pkg.
- hermes-dashboard's preemptive hermes-agent dependency must resolve from a tap/core formula. Its service paths are baked from Dir.home at formula load; PATH uses std_service_path_env plus agent venv and Node paths.
- ccr-service must run ccr serve --no-open in foreground; ccr start daemonizes and causes keep_alive loops. It depends on core claude-code-router, which provides ccr and Node.
- aoe-dashboard must run aoe serve --foreground. aoe daemonizes by default and permits one daemon per machine; a standalone/TUI server can block the service. aoe 1.28 rejects --auth=none without --behind-proxy; retain default token auth and Deck token-log redirect.
- Wrapper formulae need a real keg file for test-bot's empty-install check. ccr-service and hermes-dashboard use libexec/SERVICE_WRAPPER; INSTALL_RECEIPT.json alone does not count. hermes-dashboard remains un-installable until hermes-agent exists.
- herdr-service depends on separately tapped alecuba16/tap/herdr-webui. Do not rename the wrapper to herdr-webui: it would collide in bin and duplicate upstream's service/port. Start only one of the two.
- Deprecated desktop shims use deprecate! replacement_formula:, depend on their service replacement and install only libexec/REPLACED. They intentionally have no Deck entry. They auto-disable in Dec 2027; remove them before then.
- Do not add post_install_steps for desktop home symlinks. Homebrew 7's formula runner replaces HOME with a temporary directory and sandbox denies writes to real home. Keep the keg/prefix share entry and document XDG_DATA_DIRS/manual linking in caveats.
- hermes-webui must keep the *.py glob for new startup modules; test failures should print server logs. Its only Python resource is PyYAML; cryptography would add a Rust/OpenSSL build.
- hermes-workspace pnpm 12 requires the build allow/deny flags above; its esbuild ESM output needs createRequire or react-dom fails on dynamic Node builtin require.
- Default app ports are upstream values except Deck 64700 and the de-collided aoe/omnirouter 7001/7002. 8787 is shared. Env files are per-service, 0644 or stricter; Brew skips files writable by group/others.
- deepseek-harness auth errors or /go 404s usually mean no token URL in service logs (stopped, early crash or rotated logs). Check the Deck Logs view; restarts print a fresh token.
- Keep the Deck seed in sync with registry defaults/log paths. Its Python VERSION must match formula version; test its quoted-heredoc Python separately from brew style.

## CI/CD

- test-bot workflows cover shell formulae and type-2 wrappers on macos-26 and ubuntu-latest. Type-3/webapp workflows (octavo-deck, hermes-webui, hermes-workspace, deepseek-harness, omnirouter, herdr-service) and desktop workflows run style, audit, livecheck, source install and brew test on ubuntu-24.04; desktop workflows omit bottle steps. Deprecated shims have no dedicated workflow.
- autobump.yml runs daily at 14:10 UTC and on merges to main for tagged formulae. It excludes manual octavo-deck, versioned asset tarballs, npm and desktop repacks.
- Dedicated bump workflows: deepseek-harness (npm latest, 15:10 UTC), omnirouter/herdr-service (15:30), kilo-desktop (stable GitHub latest, 16:50; no --version), freebuff-desktop (redirect's first Location, 17:30; pass --version), orca-server (release API plus checksum manifest, 18:10; verify both Linux archives), orca-ide-desktop (stable GitHub latest, 18:30; no --version; verify asset digest). Preserve each formula's source and version parsing rules above.
- Dependabot updates Actions weekly. auto-merge-dependabot runs daily at 17:20 UTC; it allows an empty check set, requires successful checks when present, retries GitHub's initial UNKNOWN mergeability and skips non-MERGEABLE PRs.
- There is no tests.yml or publish.yml.

## Shell config

CI uses bash -xeuo pipefail {0}. Formula test commands use shell_output(...), usually with 2>/dev/null to suppress framework chatter.
