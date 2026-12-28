# Design: Octavo Deck — the landing page and webapp registry

Replaces the Pake/Tauri desktop wrappers (`deepseek-harness-desktop`,
`hermes-webui-desktop`, `hermes-workspace-desktop`, `ccr-desktop`,
`omnirouter-desktop`, `herdr-desktop`, `aoe-desktop`) with a simpler model:

1. **Every webapp runs as a `brew services` process** on its upstream default
   port — no compiled WebKitGTK window, no host Rust/GTK build prerequisites,
   no per-app auth-redirect sidecars or `flock` launch wrappers.
2. **Octavo Deck** (`Formula/octavo-deck.rb`) serves one landing page that
   lists every installed webapp as a card, with live status, start/stop
   controls and log viewing. It is itself a brew service
   (`http://127.0.0.1:64700`) with a `bin/octavo-deck` opener and a keg
   `.desktop` entry as its "application" face.
3. **Apps register themselves**: each webapp formula installs one registry
   JSON file into its keg. Nothing central to edit, and uninstalling a
   formula removes its card automatically.

This document is the contract. `AGENTS.md` carries the short version plus
tap-specific gotchas; keep both in step when the convention changes.

The registry also includes headless services such as `orca-server`. Their
cards show the port, status, controls and logs without offering a browser UI.

## 1. The two webapp formula shapes

- **Type 2 — binary already packaged upstream.** The formula installs only a
  service definition (plus a wrapper script when the port needs mapping):
  `aoe-dashboard` (homebrew-core `aoe`), `ccr-service` (homebrew-core
  `claude-code-router`), `hermes-dashboard` (preemptive `hermes-agent` dep),
  `herdr-service` (`alecuba16/tap/herdr-webui` — upstream's own formula, so
  ours is a differently-named wrapper and must never reclaim the
  `herdr-webui` name, or two taps would fight over `bin/herdr-webui`).
- **Type 3 — formula installs the payload.** `hermes-webui` (Python tree +
  venv), `hermes-workspace` (pnpm-built SSR bundle), `deepseek-harness`
  (npm tree), `omnirouter` (release-tarball binary). Each ships a
  `libexec/<app>-serve` wrapper as the service entry point.

Not webapps, unchanged: the shell frameworks, and the `.deb` repacks
`kilo-desktop` / `freebuff-desktop` (native Electron apps, not Pake windows).

## 2. Ports: upstream defaults, per-formula env-file overrides, Deck shows effective port

Each formula defines `DEFAULT_PORT` = the upstream default and the service
must honour an override at run time:

- If the upstream binary already reads an env var (`AOE_SERVE_PORT`,
  `CCR_WEB_PORT`, `HERMES_WEBUI_PORT`), the service block must **not** pass
  an explicit `--port` — that would shadow the env var.
- Otherwise the serve wrapper maps a namespaced `<APP>_PORT` onto the
  upstream flag/env (`--port`, `--bind`, or `PORT`).

Users override by adding `<NAME>=<port>` to
`~/.homebrew/services/<formula>.env` and restarting that service. `brew
services` reads only that service's file (`Library/Homebrew/service.rb`),
injects it at start, and it survives upgrades; files that are
group/world-writable (or for root services) are silently skipped, so keep
env files `0644` or stricter. Overrides stay namespaced so the
wrapper/Deck mapping is unambiguous. Octavo Deck parses the same
per-formula file, so each card shows the
*effective* port, the override that produced it, and a warning when two
registered apps share a port (today: 8787 `hermes-webui`/`herdr-service`;
`aoe-dashboard`/`omnirouter` upstream-shared 8080 was de-collided to the
checked-free tap-chosen 7001/7002).

| Service | Default | Override |
|---|---|---|
| `octavo-deck` | 64700 | `OCTAVO_DECK_PORT` |
| `aoe-dashboard` | 7001 (tap-chosen; upstream 8080) | `AOE_SERVE_PORT` |
| `ccr-service` | 3458 UI, 3456 gateway | `CCR_WEB_PORT` (UI only) |
| `hermes-dashboard` | 9119 | `HERMES_DASHBOARD_PORT` |
| `hermes-webui` | 8787 | `HERMES_WEBUI_PORT` |
| `hermes-workspace` | 3000 | `HERMES_WORKSPACE_PORT` |
| `deepseek-harness` | 3080 | `DSH_WEB_PORT` |
| `omnirouter` | 7002 (tap-chosen; upstream 8080) | `OMNIROUTER_PORT` |
| `orca-server` | 6768 | `ORCA_SERVER_PORT` |
| `herdr-service` | 8787 | `HERDR_WEBUI_PORT` |

## 3. Registry convention

Install location (in the app formula's keg):

```ruby
(share/"octavo-deck").mkpath
(share/"octavo-deck/<id>.json").write <<~JSON
  { ... }
JSON
```

(`pkgshare` in `octavo-deck`'s own formula — same path.)

Schema (all fields shown; only `id` and `port` are strictly required by the
Deck loader, everything else has a sane fallback — ship them all anyway):

```json
{
  "id": "hermes-webui",
  "title": "Hermes WebUI",
  "description": "Chat UI for a running Hermes Agent gateway.",
  "glyph": "Hw",
  "port": 8787,
  "port_env": "HERMES_WEBUI_PORT",
  "path": "/",
  "service": "hermes-webui",
  "health": "/health",
  "auth": "none",
  "logs": ["var/log/hermes-webui.log", "var/log/hermes-webui.err"]
}
```

- `id` — stable Deck identity; also the filename stem.
- `port` — upstream default (an integer; the Deck ignores entries without one).
- `port_env` — the variable in `~/.homebrew/services/<service>.env` that
  overrides it (or `null`).
- `service` — the brew service/formula name the Deck's buttons drive.
- `health` — path probed for the status dot (`/health` where upstream has
  one, else `/`; any HTTP response counts as responding, with a TCP fallback).
- `open` — optional boolean; `false` omits the Open button and title link for
  services without a browser UI. `/go/<id>` also returns 404 for them.
- `auth` — `"none"`, or `"dsh-token-log"` / `"token-log"` for
  token-redirect apps (§5; the two names are the same mechanism, kept
  distinct only to show which upstream minted the token).
- `token_param` — launch-token query parameter for token-log apps
  (default `"token"`; ccr uses `"ccr_web_token"`).
- `logs` — brew-prefix-relative log paths for the log viewer and (for
  token-log apps) token extraction. Must match the formula's `service`
  `log_path`/`error_log_path` under `var/log/`.

Every webapp formula's `test do` parses its registry file back and asserts
`id`, `port` and `port_env`, so the entry can't silently drift from the
service definition.

`orca-server` is a headless WebSocket runtime; its `/` returns 404, which
still shows as responding. `open: false` prevents the Deck from presenting
that endpoint as a web UI. The service explicitly passes `--port` because
Orca can otherwise select a different port when 6768 is occupied. Pair a
separate client using `orca-ide pair`; the service does not log pairing links.

## 4. Deck server

`Formula/octavo-deck.rb` only: `install` writes a Python-stdlib-only server
to `libexec/octavo-deck.py` (single file, inline HTML/CSS/JS, no build step,
no dependencies beyond `python@3.13`). Edit the heredoc directly; keep its
`VERSION` synced with the formula `version`. Its own registry entry follows
the same convention, so the Deck lists itself.

Discovery is request-time: glob `<brew-prefix>/opt/*/share/octavo-deck/*.json`
(keg entries win; a small built-in seed inside the server fills in
*installed* formulae that predate registry files — seed cards are filtered
by installation evidence (`opt/<service>` or `Cellar/<service>` presence),
so uninstalling removes the card even for seed-only apps; keep the seed in
step when a default port/log path changes). Brew prefix
resolves from `OCTAVO_DECK_PREFIX` → `HOMEBREW_PREFIX` → the `brew` on PATH →
known prefixes; `OCTAVO_DECK_PORT`/`--port` set the listen port (the
`test do` fixture uses both hooks with a fake prefix, fake keg entry and fake
log, and exercises every endpoint below).

| Route | Auth | Behaviour |
|---|---|---|
| `GET /` | — | The SPA. A per-process token is injected into the page JS. |
| `GET /healthz` | — | `{"ok": true, "version": …}` for tests/probes. |
| `GET /go/<id>` | loopback Host only | 302 to the app URL — or, for token-log apps, to the freshest token URL from its logs (§5). |
| `GET /api/apps` | token | Registry views incl. effective port, override flag, brew-service status (`brew services list --json`, cached 10 s). |
| `GET /api/status` | token | Parallel HTTP probes of every app's `health` path: `{up, code, ms}`. |
| `GET /api/logs/<id>?lines=N` | token | Tail (last ≤1000 lines of the last 256 KB) of each registered log file. |
| `POST /api/services/<id>/<start\|stop\|restart>` | token | Runs `brew services <action> <service>`; service name only ever from the registry (allowlist). Returns `{ok, output, returncode}`. |

Security model: bind `127.0.0.1` only (the server refuses non-loopback
hosts outright); `/api/*` requires the per-process token header (403
otherwise) and a loopback `Host` header (421 otherwise). Known residual
risk (accepted, documented): TCP loopback offers no peer-credential check
(`SO_PEERCRED` is AF_UNIX-only and returns anonymous creds on TCP), so any
*other local OS account* that can fetch `/` can also fetch the page token
and drive registered services/read logs as the Deck's owner. The Deck
assumes a single-user machine — don't run it on shared machines. The token
is only
ever served over loopback, which is what stops a random local web page from
driving `brew services` or reading logs through the Deck. `GET /go/<id>`
can't carry the header (browser navigation) — it only redirects, and its
trust boundary is the loopback bind. Never expose the Deck port off-machine.

Subprocesses always run with `HOMEBREW_NO_AUTO_UPDATE=1`: with a cold brew
cache, a bare `brew services list` downloads API data and stalls a request
for tens of seconds (found in testing).

## 5. Token-log flow (dsh + aoe)

`dsh web` and `aoe serve` mint a per-process `?token=` and print the URL
once at startup; plain `/` is 401 (dsh) or a token login wall (aoe). The
`deepseek-harness` service runs `dsh web --no-open` in the foreground (else
every restart opens a browser), and `aoe-dashboard` runs
`aoe serve --foreground` (its systemd mode; without it the parent exits and
`keep_alive` restart-loops against its own daemon child), both logging to
their `var/log/<app>.log`/`.err`. Their Deck cards (`auth:
"dsh-token-log"` / `"token-log"`) link to `/go/<id>`, which scans those logs
(oldest→newest by mtime, last match wins — restarts re-print) and 302s to
the token URL. Caveats carry the manual `grep` fallback. The token in the
service log is a local secret: the log viewer that exposes it is
token-gated, and the logs themselves are ordinary loopback service logs.
Note `aoe serve` 1.28 refuses `--auth=none` without `--behind-proxy`, so
token auth + this redirect is the supported passwordless-equivalent path;
aoe also keeps a single daemon per machine, so a standalone/TUI-autostarted
daemon blocks the service (see the formula caveats).

## 6. Migration: the `*-desktop` shims

The seven retired Pake names remain as deprecated shims
(`deprecate! … replacement_formula:` + `depends_on` the replacement +
`libexec/REPLACED` marker). `brew upgrade <old>` therefore pulls in the
service formula; the caveat tells the user to then `brew uninstall <old>`
(the replacement, installed as a dependency, stays). Shims ship no registry
entry (no duplicate cards) and auto-disable a year after deprecation — delete
the files before Dec 2027. `kilo-desktop`/`freebuff-desktop` are not Pake
apps and are not shimmed.

## 7. Adding a new webapp (checklist)

1. Write the formula type-2 (depend on the packaged upstream) or type-3
   (install payload + `libexec/<app>-serve` wrapper). Service runs in the
   foreground under `keep_alive`, logs under `var/log/<app>.log`/`.err`.
2. `DEFAULT_PORT` = upstream default; service consumes the `<APP>_PORT`
   override at run time (§2). Document collisions in the caveats.
3. Ship the §3 registry entry; assert it in `test do`.
4. Caveats in the standard shape: `brew services` commands, default URL,
   `~/.homebrew/services/<formula>.env` override line, Octavo Deck mention.
5. Add the seed entry to the Deck server (same defaults) so the card shows
   even before the keg entry exists; update both if a default ever changes.
6. Add `test-<formula>.yml` (copy the shape from `test-octavo-deck.yml`)
   and a bump path (autobump list for archive-tag
   URLs, dedicated workflow for asset/npm URLs).
7. Verify: `brew style`, `brew audit --new`, install from source, `brew test`,
   start the service, and check its card + status dot on the Deck.

## 8. Lessons carried over from the Pake design

- **Homebrew 7 post-install runs in an isolated temp `HOME`** — `base: :home`
  install steps (the old desktop-entry symlinks) write into the temp dir and
  vanish, exit 0 notwithstanding, and the InstallSteps cop forbids absolute
  home paths in steps. Desktop entries ship in the keg's `share/applications`
  and caveats document `$XDG_DATA_DIRS` / hand-linking (see the AGENTS.md
  gotcha; same treatment as `kilo-desktop` since #110).
- **`brew services list --json` has no port/URL** — hence keg-side registry
  files instead of runtime discovery, with service status merged opportunistically.
- **Wrapper kegs need a real file** (`SERVICE_WRAPPER`/`REPLACED` markers);
  `INSTALL_RECEIPT.json` does not satisfy the empty-installation check.
- **Per-formula `<formula>.env` files are the persistent override channel**:
  brew services reads only `services/<formula>.env` for each service (there
  is no shared file — verified in `service.rb`), injects it at start, it
  survives upgrades, and the Deck parses the same files. Group/world-writable
  env files are silently skipped.
- **`subprocess` brew calls need `HOMEBREW_NO_AUTO_UPDATE=1`** on request
  paths, or a cold cache stalls the Deck (§4).
