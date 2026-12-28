class OctavoDeck < Formula
  desc "Landing page and service registry for local web apps"
  homepage "https://github.com/coetzeestroom/homebrew-octavo"
  # The Deck server lives in this formula (written into libexec by
  # `install`), so the URL is a fetch formality like the other wrapper
  # formulae in this tap, pinned to a tap commit whose tarball checksum
  # stays valid forever.
  url "https://github.com/coetzeestroom/homebrew-octavo/archive/ad10fdeaa83c504077439629f60fc661d16de2c3.tar.gz"
  version "0.2.0"
  sha256 "6fd3c333486597929a9ce65438ffdd8e60c6a72da3f7191916bfb10a364a75d3"
  license "MIT"

  livecheck do
    skip "Octavo Deck ships inside this tap; bump `version` in the formula by hand"
  end

  depends_on "python@3.13"

  # Our own server has no upstream default; 64700 sits above the Linux
  # ephemeral range. Override with OCTAVO_DECK_PORT in octavo-deck.env.
  DEFAULT_PORT = 64_700

  def install
    (libexec/"octavo-deck.py").write <<~'PY'
      #!/usr/bin/env python3
      """Octavo Deck: one landing page for every local web app in the tap.

      Registry entries are discovered at request time by globbing
      <brew-prefix>/opt/*/share/octavo-deck/*.json — each webapp formula
      installs its own entry into its keg (see octavo-deck.md in the tap),
      so uninstalling a formula removes its card automatically. A small
      built-in seed covers installs that predate the convention.

      The server binds loopback only and refuses non-loopback hosts. Every
      /api/* route requires the per-process token injected into the page,
      so a random local web page cannot drive `brew services` through the
      Deck even though both live on 127.0.0.1.
      """

      import glob
      import hmac
      import json
      import os
      import re
      import secrets
      import shutil
      import socket
      import subprocess
      import struct
      import sys
      import time
      import urllib.error
      import urllib.request
      from concurrent.futures import ThreadPoolExecutor
      from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
      from pathlib import Path
      from urllib.parse import parse_qs, unquote, urlparse

      VERSION = "0.2.0"
      DEFAULT_HOST = "127.0.0.1"
      DEFAULT_PORT = 64700
      TOKEN = secrets.token_urlsafe(32)
      LOOPBACK_HOSTS = {"127.0.0.1", "localhost", "::1"}
      ACTIONS = {"start", "stop", "restart"}

      SEED_APPS = [
          {
              "id": "octavo-deck", "title": "Octavo Deck",
              "description": "This landing page and registry.",
              "glyph": "🂡", "port": 64700,
              "port_env": "OCTAVO_DECK_PORT", "path": "/",
              "service": "octavo-deck", "health": "/healthz",
              "auth": "none",
              "logs": ["var/log/octavo-deck.log", "var/log/octavo-deck.err"],
          },
          {
              "id": "aoe-dashboard", "title": "Agent of Empires",
              "description": "Terminal session manager dashboard.",
              "glyph": "Ao", "port": 7001,
              "port_env": "AOE_SERVE_PORT", "path": "/",
              "service": "aoe-dashboard", "health": "/",
              "auth": "token-log",
              "logs": ["var/log/aoe-dashboard.log", "var/log/aoe-dashboard.err"],
          },
          {
              "id": "ccr-service", "title": "Claude Code Router",
              "description": "Model gateway (:3456) and management UI.",
              "glyph": "Cc", "port": 3458,
              "port_env": "CCR_WEB_PORT", "path": "/",
              "service": "ccr-service", "health": "/",
              "auth": "token-log", "token_param": "ccr_web_token",
              "logs": ["var/log/ccr.log", "var/log/ccr.err"],
          },
          {
              "id": "hermes-dashboard", "title": "Hermes Dashboard",
              "description": "Hermes Agent config, keys and sessions.",
              "glyph": "H", "port": 9119,
              "port_env": "HERMES_DASHBOARD_PORT", "path": "/",
              "service": "hermes-dashboard", "health": "/",
              "auth": "none",
              "logs": ["var/log/hermes-dashboard.log",
                       "var/log/hermes-dashboard.err"],
          },
          {
              "id": "hermes-webui", "title": "Hermes WebUI",
              "description": "Chat UI for a running Hermes Agent gateway.",
              "glyph": "Hw", "port": 8787,
              "port_env": "HERMES_WEBUI_PORT", "path": "/",
              "service": "hermes-webui", "health": "/health",
              "auth": "none",
              "logs": ["var/log/hermes-webui.log", "var/log/hermes-webui.err"],
          },
          {
              "id": "hermes-workspace", "title": "Hermes Workspace",
              "description": "Control plane for a Hermes Agent gateway.",
              "glyph": "Hs", "port": 3000,
              "port_env": "HERMES_WORKSPACE_PORT", "path": "/",
              "service": "hermes-workspace", "health": "/",
              "auth": "none",
              "logs": ["var/log/hermes-workspace.log",
                       "var/log/hermes-workspace.err"],
          },
          {
              "id": "deepseek-harness", "title": "DeepSeek Harness",
              "description": "dsh web UI (token redirect via Deck).",
              "glyph": "Ds", "port": 3080,
              "port_env": "DSH_WEB_PORT", "path": "/",
              "service": "deepseek-harness", "health": "/",
              "auth": "dsh-token-log",
              "logs": ["var/log/deepseek-harness.log",
                       "var/log/deepseek-harness.err"],
          },
          {
              "id": "omnirouter", "title": "OmniRouter",
              "description": "LLM router gateway and dashboard.",
              "glyph": "Om", "port": 7002,
              "port_env": "OMNIROUTER_PORT", "path": "/",
              "service": "omnirouter", "health": "/",
              "auth": "none",
              "logs": ["var/log/omnirouter.log", "var/log/omnirouter.err"],
          },
          {
              "id": "orca-server", "title": "Orca Server",
              "description": "Headless Orca runtime for paired clients.",
              "glyph": "Or", "port": 6768,
              "port_env": "ORCA_SERVER_PORT", "service": "orca-server",
              "health": "/", "auth": "none", "open": False,
              "logs": ["var/log/orca-server.log", "var/log/orca-server.err"],
          },
          {
              "id": "herdr-service", "title": "Herdr WebUI",
              "description": "Terminal multiplexer web UI (builtin backend).",
              "glyph": "He", "port": 8787,
              "port_env": "HERDR_WEBUI_PORT", "path": "/",
              "service": "herdr-service", "health": "/",
              "auth": "none",
              "logs": ["var/log/herdr-service.log", "var/log/herdr-service.err"],
          },
      ]

      _status_cache = {"at": None, "data": {}}


      def _brew_env():
          # Deck shells out to brew on request paths; never let a cold cache or an
          # auto-update check turn a click into a 30-second API download.
          env = dict(os.environ)
          env["HOMEBREW_NO_AUTO_UPDATE"] = "1"
          return env


      def brew_prefix():
          for var in ("OCTAVO_DECK_PREFIX", "HOMEBREW_PREFIX"):
              if os.environ.get(var):
                  return Path(os.environ[var])
          brew = shutil.which("brew")
          if brew:
              return Path(brew).absolute().parent.parent
          for cand in ("/home/linuxbrew/.linuxbrew", "/opt/homebrew", "/usr/local"):
              if (Path(cand) / "opt").is_dir():
                  return Path(cand)
          return Path("/home/linuxbrew/.linuxbrew")


      def brew_exe():
          found = shutil.which("brew")
          if found:
              return found
          cand = brew_prefix() / "bin" / "brew"
          return str(cand) if cand.exists() else "brew"


      def formula_env_for(service):
          # Homebrew reads per-formula env files: services/<formula>.env
          # (Library/Homebrew/service.rb), injected at `brew services start`.
          # There is no shared formula.env. Mirror that here, per service.
          if not service:
              return {}
          cfg_home = os.environ.get("HOMEBREW_USER_CONFIG_HOME")
          base = Path(cfg_home) if cfg_home else Path.home() / ".homebrew"
          env_file = base / "services" / "{}.env".format(service)
          try:
              # Mirror brew: skip group/world-writable env files entirely.
              if env_file.stat().st_mode & 0o022:
                  return {}
          except OSError:
              return {}
          values = {}
          try:
              lines = env_file.read_text(encoding="utf-8").splitlines()
          except OSError:
              return values
          for line in lines:
              line = line.strip()
              if not line or line.startswith("#") or "=" not in line:
                  continue
              key, _, value = line.partition("=")
              values[key.strip()] = value.strip().strip("\"'")
          return values


      def formula_installed(service):
          if not service:
              return False
          prefix = brew_prefix()
          return (prefix / "opt" / service).exists() or \
              (prefix / "Cellar" / service).is_dir()


      def load_registry():
          # Keg entries win. Seed entries are only a fallback for installed
          # formulae that predate registry files — never card uninstalled apps.
          apps = {}
          for app in SEED_APPS:
              if formula_installed(app.get("service") or app["id"]):
                  apps[app["id"]] = dict(app)
          pattern = str(brew_prefix() / "opt" / "*" / "share"
                        / "octavo-deck" / "*.json")
          for path in sorted(glob.glob(pattern)):
              try:
                  data = json.loads(Path(path).read_text(encoding="utf-8"))
              except (OSError, ValueError):
                  continue
              if not isinstance(data, dict):
                  continue
              if not isinstance(data.get("port"), int):
                  continue
              app_id = data.get("id") or Path(path).stem
              data["id"] = app_id
              apps[app_id] = data
          return apps


      def service_statuses():
          now = time.monotonic()
          if _status_cache["at"] is not None and now - _status_cache["at"] < 10:
              return _status_cache["data"]
          data = {}
          try:
              out = subprocess.run(
                  [brew_exe(), "services", "list", "--json"],
                  capture_output=True, text=True, timeout=10,
                  stdin=subprocess.DEVNULL, env=_brew_env(),
              )
              for row in json.loads(out.stdout or "[]"):
                  if isinstance(row, dict) and row.get("name"):
                      data[row["name"]] = row.get("status", "unknown")
          except (OSError, ValueError, subprocess.SubprocessError):
              data = {}
          _status_cache.update({"at": now, "data": data})
          return data


      def app_view(app, overrides, statuses):
          port = app["port"]
          overridden = False
          raw = overrides.get(app.get("port_env") or "")
          if raw:
              try:
                  candidate = int(raw)
              except ValueError:
                  candidate = 0
              if 1 <= candidate <= 65535:
                  port = candidate
                  overridden = candidate != app["port"]
          view = dict(app)
          view["title"] = app.get("title") or app["id"]
          view["port"] = port
          view["default_port"] = app["port"]
          view["overridden"] = overridden
          path = app.get("path") or "/"
          view["url"] = "http://127.0.0.1:{}{}".format(port, path)
          view["service_status"] = statuses.get(app.get("service") or app["id"], "unknown")
          return view


      def probe(view):
          started = time.monotonic()
          target = "http://127.0.0.1:{}{}".format(
              view["port"], view.get("health") or "/")
          try:
              req = urllib.request.Request(
                  target, headers={"User-Agent": "OctavoDeck/" + VERSION})
              with urllib.request.urlopen(req, timeout=2) as resp:
                  resp.read(64)
                  code = resp.status
          except urllib.error.HTTPError as err:
              code = err.code
          except (urllib.error.URLError, OSError, ValueError):
              try:
                  with socket.create_connection(
                          ("127.0.0.1", view["port"]), timeout=1):
                      code = 0
              except OSError:
                  code = None
          return {
              "up": code is not None,
              "code": code,
              "port": view["port"],
              "service_status": view.get("service_status"),
              "ms": round((time.monotonic() - started) * 1000),
          }


      def tail_lines(path, count):
          try:
              size = path.stat().st_size
              with path.open("rb") as fh:
                  fh.seek(max(0, size - 262144))
                  data = fh.read().decode("utf-8", "replace")
          except OSError:
              return []
          return data.splitlines()[-count:]


      def resolve_logs(app):
          prefix = brew_prefix()
          resolved = []
          for entry in app.get("logs") or []:
              path = Path(entry)
              if not path.is_absolute():
                  path = prefix / entry
              resolved.append(path)
          return resolved


      def token_regex(app):
          # Apps mint different query params (dsh/aoe: token=, ccr: ccr_web_token=).
          param = app.get("token_param") or "token"
          if not re.fullmatch(r"[A-Za-z0-9_]+", param):
              param = "token"
          return re.compile(r"https?://[^\s\"'<>]+[?&]{}(?:=|&|$)[^\s\"'<>]*"
                            .format(re.escape(param)))


      def latest_token_url(app):
          pattern = token_regex(app)
          existing = [p for p in resolve_logs(app) if p.exists()]
          existing.sort(key=lambda p: p.stat().st_mtime)
          latest = None
          for path in existing:
              for line in tail_lines(path, 2000):
                  match = pattern.search(line)
                  if match:
                      latest = match.group(0)
          if latest:
              latest = latest.rstrip(".,;:)\"'")
          return latest


      def run_service_action(service, action):
          try:
              out = subprocess.run(
                  [brew_exe(), "services", action, service],
                  capture_output=True, text=True, timeout=90,
                  stdin=subprocess.DEVNULL, env=_brew_env(),
              )
              output = ((out.stdout or "") + (out.stderr or "")).strip()
              return {"ok": out.returncode == 0,
                      "output": output[-4000:],
                      "returncode": out.returncode}
          except subprocess.TimeoutExpired:
              return {"ok": False, "output": "brew services timed out",
                      "returncode": None}
          except OSError as err:
              return {"ok": False, "output": str(err), "returncode": None}


      def views():
          statuses = service_statuses()
          apps = load_registry()
          result = [
              app_view(app, formula_env_for(app.get("service") or app["id"]), statuses)
              for app in apps.values()
          ]
          result.sort(key=lambda v: v.get("title", v["id"]).lower())
          return result


      INDEX_HTML = r"""<!doctype html>
      <html lang="en">
      <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <title>Octavo Deck</title>
      <style>
      :root {
        --paper: #14110d; --card: #211c15; --edge: #3d3424;
        --ink: #f2e8d5; --dim: #b8a888; --accent: #e0a458;
        --accent2: #7fb069; --bad: #e07a5f; --radius: 14px;
      }
      * { box-sizing: border-box; }
      body {
        margin: 0; background: var(--paper); color: var(--ink);
        font: 16px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif;
      }
      header {
        padding: 2.2rem 1.2rem 1rem; text-align: center;
        border-bottom: 1px solid var(--edge);
        background: radial-gradient(ellipse at top, #2b2113, var(--paper) 70%);
      }
      h1 {
        margin: 0; font-size: 2.4rem; letter-spacing: .02em;
        font-family: Georgia, "Iowan Old Style", "Times New Roman", serif;
      }
      h1 .suit { color: var(--accent); }
      header p { margin: .35rem 0 1rem; color: var(--dim); }
      .controls {
        display: flex; gap: .5rem; justify-content: center; flex-wrap: wrap;
      }
      .controls input {
        width: min(340px, 80vw); padding: .55rem .8rem; border-radius: 999px;
        border: 1px solid var(--edge); background: var(--card); color: var(--ink);
      }
      main {
        max-width: 1180px; margin: 0 auto; padding: 1.4rem 1rem 3rem;
        display: grid; gap: 1rem;
        grid-template-columns: repeat(auto-fill, minmax(285px, 1fr));
      }
      .card {
        background: var(--card); border: 1px solid var(--edge);
        border-radius: var(--radius); padding: 1rem 1.1rem 1.1rem;
        display: flex; flex-direction: column; gap: .55rem;
        transition: transform .15s ease, border-color .15s ease;
      }
      .card:hover { transform: translateY(-2px); border-color: var(--accent); }
      .card .top { display: flex; align-items: center; gap: .7rem; }
      .tile {
        width: 46px; height: 46px; flex: none; border-radius: 12px;
        display: grid; place-items: center; font-size: 1.15rem; font-weight: 700;
        background: linear-gradient(145deg, #3a2c17, #241a0d);
        border: 1px solid var(--edge); color: var(--accent);
      }
      .card h2 { margin: 0; font-size: 1.12rem; flex: 1; }
      .card h2 a { color: var(--ink); text-decoration: none; }
      .card h2 a:hover { color: var(--accent); text-decoration: underline; }
      .card p { margin: 0; color: var(--dim); font-size: .92rem; flex: 1; }
      .badges { display: flex; gap: .4rem; flex-wrap: wrap; align-items: center; }
      .badge {
        font-size: .78rem; padding: .14rem .5rem; border-radius: 999px;
        border: 1px solid var(--edge); color: var(--dim);
        font-family: ui-monospace, "SF Mono", Menlo, monospace;
      }
      .badge.port { color: var(--ink); }
      .badge.warn {
        color: #1c1408; background: var(--accent); border-color: var(--accent);
      }
      .badge.ovr { color: var(--accent2); border-color: var(--accent2); }
      .dot {
        width: 10px; height: 10px; border-radius: 50%;
        background: #6b5f45; flex: none;
      }
      .dot.up { background: var(--accent2); box-shadow: 0 0 7px var(--accent2); }
      .dot.down { background: var(--bad); }
      .svc { font-size: .78rem; color: var(--dim); }
      .svc b { color: var(--ink); font-weight: 600; }
      .actions { display: flex; gap: .45rem; flex-wrap: wrap; }
      button {
        cursor: pointer; border: 1px solid var(--edge); background: #2b2114;
        color: var(--ink); border-radius: 999px; padding: .35rem .75rem;
        font-size: .84rem;
      }
      button:hover { border-color: var(--accent); color: var(--accent); }
      button:disabled { opacity: .45; cursor: default; }
      .open {
        background: var(--accent); color: #1c1408; border-color: var(--accent);
        font-weight: 700;
      }
      .open:hover { color: #1c1408; filter: brightness(1.08); }
      footer {
        text-align: center; color: var(--dim);
        padding: 0 1rem 2rem; font-size: .85rem;
      }
      #toast {
        position: fixed; left: 50%; bottom: 1rem; transform: translateX(-50%);
        background: #2b2114; border: 1px solid var(--accent); color: var(--ink);
        padding: .6rem 1rem; border-radius: 10px; max-width: 88vw;
        font-size: .88rem; display: none; z-index: 30; white-space: pre-wrap;
      }
      #modal {
        position: fixed; inset: 0; background: rgba(8, 6, 3, .78);
        display: none; place-items: center; z-index: 20; padding: 1rem;
      }
      #modal.open { display: grid; }
      .sheet {
        background: #171410; border: 1px solid var(--edge);
        border-radius: var(--radius);
        width: min(920px, 96vw); max-height: 88vh;
        display: flex; flex-direction: column;
      }
      .sheet header {
        display: flex; align-items: center; gap: .6rem; text-align: left;
        padding: .8rem 1rem; border-bottom: 1px solid var(--edge);
        background: none;
      }
      .sheet h3 { margin: 0; flex: 1; font-size: 1.05rem; }
      .sheet pre {
        margin: 0; padding: 1rem; overflow: auto; font-size: .8rem;
        font-family: ui-monospace, "SF Mono", Menlo, monospace;
        white-space: pre-wrap;
      }
      .sheet pre .src { color: var(--accent); }
      @media (prefers-reduced-motion: reduce) { .card { transition: none; } }
      </style>
      </head>
      <body>
      <header>
        <h1><span class="suit">🂡</span> Octavo Deck</h1>
        <p>Every local web app in this tap, on one leaf.</p>
        <div class="controls">
          <input id="q" type="search" placeholder="Filter apps…"
            aria-label="Filter apps">
          <button id="refresh" type="button">↻ Refresh status</button>
        </div>
      </header>
      <main id="grid"></main>
      <footer id="foot">Probing local services…</footer>
      <div id="modal" role="dialog" aria-modal="true">
        <div class="sheet">
          <header>
            <h3 id="logTitle">Logs</h3>
            <button id="logRefresh" type="button">↻ Tail again</button>
            <button id="logClose" type="button">✕ Close</button>
          </header>
          <pre id="logPre">Loading…</pre>
        </div>
      </div>
      <div id="toast"></div>
      <script>
      "use strict";
      const TOKEN = "__OCTAVO_DECK_TOKEN__";
      const grid = document.getElementById("grid");
      const foot = document.getElementById("foot");
      const query = document.getElementById("q");
      const toastBox = document.getElementById("toast");
      const modal = document.getElementById("modal");
      const logPre = document.getElementById("logPre");
      const logTitle = document.getElementById("logTitle");
      let apps = [];
      let toastTimer = null;
      let logApp = null;

      function toast(message) {
        toastBox.textContent = message;
        toastBox.style.display = "block";
        clearTimeout(toastTimer);
        toastTimer = setTimeout(() => { toastBox.style.display = "none"; }, 6000);
      }
      function el(tag, cls, text) {
        const node = document.createElement(tag);
        if (cls) node.className = cls;
        if (text !== undefined) node.textContent = text;
        return node;
      }
      async function api(path, options) {
        const opts = options || {};
        opts.headers = Object.assign(
          {"X-Octavo-Deck-Token": TOKEN}, opts.headers || {});
        const res = await fetch(path, opts);
        const data = await res.json().catch(() => ({}));
        if (!res.ok && !("ok" in data)) throw new Error("HTTP " + res.status);
        return data;
      }
      function duplicatePorts() {
        const counts = {};
        apps.forEach((app) => { counts[app.port] = (counts[app.port] || 0) + 1; });
        return new Set(
          Object.keys(counts).filter((p) => counts[p] > 1).map(Number));
      }
      function openHref(app) {
        const tokenAuth = app.auth === "dsh-token-log" || app.auth === "token-log";
        return tokenAuth ? "/go/" + app.id : app.url;
      }
      function render() {
        const filter = query.value.trim().toLowerCase();
        const dupes = duplicatePorts();
        grid.replaceChildren();
        let shown = 0;
        apps.forEach((app) => {
          const hay = (app.title + " " + app.id + " " +
            (app.description || "")).toLowerCase();
          if (filter && !hay.includes(filter)) return;
          shown += 1;
          const card = el("article", "card");
          const top = el("div", "top");
          const glyph = app.glyph || (app.title || app.id || "?").charAt(0);
          top.appendChild(el("div", "tile", glyph));
          const h2 = el("h2");
          if (app.open === false) {
            h2.textContent = app.title;
          } else {
            const link = el("a", null, app.title);
            link.href = openHref(app);
            link.target = "_blank";
            link.rel = "noopener";
            h2.appendChild(link);
          }
          top.appendChild(h2);
          const dot = el("span", "dot");
          dot.id = "dot-" + app.id;
          dot.title = "Not checked yet";
          top.appendChild(dot);
          card.appendChild(top);
          card.appendChild(el("p", null, app.description || ""));
          const badges = el("div", "badges");
          const portBadge = el("span", "badge port", "127.0.0.1:" + app.port);
          portBadge.title = app.overridden
            ? app.port_env + " override (default " + app.default_port + ")"
            : "Default port";
          badges.appendChild(portBadge);
          if (app.overridden) {
            badges.appendChild(el("span", "badge ovr",
              app.port_env + "=" + app.port));
          }
          if (dupes.has(app.port)) {
            badges.appendChild(el("span", "badge warn",
              "⚠ port shared — override one via its .env file"));
          }
          if (app.auth === "dsh-token-log" || app.auth === "token-log") {
            badges.appendChild(el("span", "badge", "token via Deck"));
          }
          card.appendChild(badges);
          const svcLine = el("div", "svc");
          svcLine.appendChild(document.createTextNode("brew service: "));
          const svcState = el("b", null, app.service_status || "unknown");
          svcState.id = "svc-" + app.id;
          svcLine.appendChild(svcState);
          card.appendChild(svcLine);
          const actions = el("div", "actions");
          if (app.open !== false) {
            const open = el("a", "open");
            open.textContent = "Open ↗";
            open.href = openHref(app);
            open.target = "_blank";
            open.rel = "noopener";
            actions.appendChild(open);
          }
          const btn = (label, verb) => {
            const b = el("button", null, label);
            b.type = "button";
            b.addEventListener("click", () => act(app, verb, b));
            return b;
          };
          const logBtn = el("button", null, "Logs");
          logBtn.type = "button";
          logBtn.addEventListener("click", () => showLogs(app));
          actions.append(btn("Start", "start"), btn("Stop", "stop"),
            btn("Restart", "restart"), logBtn);
          card.appendChild(actions);
          grid.appendChild(card);
        });
        if (!shown) grid.appendChild(el("p", null, "No apps match."));
      }
      async function act(app, verb, button) {
        button.disabled = true;
        try {
          const data = await api("/api/services/" + app.id + "/" + verb,
            {method: "POST"});
          toast((data.ok ? "✓ " : "✗ ") + verb + " " + app.service +
            (data.output ? "\n" + data.output : ""));
        } catch (err) {
          toast("✗ " + verb + " " + app.service + ": " + err.message);
        } finally {
          button.disabled = false;
          loadApps(false).then(loadStatus);
        }
      }
      async function loadApps(announce) {
        try {
          const data = await api("/api/apps");
          apps = data.apps || [];
          render();
          if (announce) {
            foot.textContent = apps.length + " app(s) registered · brew prefix " +
              data.prefix;
          }
        } catch (err) {
          foot.textContent = "Could not load the registry: " + err.message;
        }
      }
      async function loadStatus() {
        try {
          const data = await api("/api/status");
          let stale = false;
          apps.forEach((app) => {
            const info = data[app.id];
            if (info && info.port !== undefined && info.port !== app.port) {
              stale = true;
            }
            const svc = document.getElementById("svc-" + app.id);
            if (svc && info && info.service_status
                && svc.textContent !== info.service_status) {
              stale = true;
            }
            const dot = document.getElementById("dot-" + app.id);
            if (!dot || !info) return;
            dot.className = "dot " + (info.up ? "up" : "down");
            dot.title = info.up
              ? "Responding (HTTP " + info.code + ", " + info.ms + " ms)"
              : "Not responding on 127.0.0.1:" + app.port;
          });
          if (stale) loadApps(false).then(loadStatus);
        } catch (err) {
          foot.textContent = "Status probe failed: " + err.message;
        }
      }
      async function showLogs(app) {
        logApp = app;
        logTitle.textContent = "Logs — " + app.title;
        modal.classList.add("open");
        logPre.replaceChildren();
        logPre.appendChild(document.createTextNode("Loading…"));
        try {
          const data = await api("/api/logs/" + app.id + "?lines=300");
          logPre.replaceChildren();
          (data.files || []).forEach((file) => {
            const head = el("span", "src", "── " + file.path +
              (file.exists ? "" : " (missing)") + "\n");
            logPre.appendChild(head);
            const body = (file.lines || []).join("\n");
            logPre.appendChild(document.createTextNode(
              body ? body + "\n" : "(empty)\n"));
          });
          if (!(data.files || []).length) {
            logPre.appendChild(document.createTextNode(
              "No log files registered for this app."));
          }
        } catch (err) {
          logPre.replaceChildren();
          logPre.appendChild(document.createTextNode(
            "Could not load logs: " + err.message));
        }
      }
      function closeLogs() {
        modal.classList.remove("open");
        logApp = null;
      }
      document.getElementById("refresh").addEventListener("click", () => {
        loadApps(false).then(loadStatus);
      });
      document.getElementById("logClose").addEventListener("click", closeLogs);
      document.getElementById("logRefresh").addEventListener("click", () => {
        if (logApp) showLogs(logApp);
      });
      modal.addEventListener("click", (event) => {
        if (event.target === modal) closeLogs();
      });
      document.addEventListener("keydown", (event) => {
        if (event.key === "Escape") closeLogs();
      });
      query.addEventListener("input", render);
      loadApps(true).then(loadStatus);
      setInterval(loadStatus, 20000);
      </script>
      </body>
      </html>
      """


      def html_page():
          return INDEX_HTML.replace("__OCTAVO_DECK_TOKEN__", TOKEN)


      class Handler(BaseHTTPRequestHandler):
          server_version = "OctavoDeck/" + VERSION

          def log_message(self, *args):
              pass

          def host_ok(self):
              host = self.headers.get("Host") or ""
              if not host:
                  return True
              hostname = urlparse("//" + host).hostname
              return hostname in LOOPBACK_HOSTS

          def authorized(self):
              given = self.headers.get("X-Octavo-Deck-Token") or ""
              return hmac.compare_digest(given, TOKEN)

          def peer_ok(self):
              # Residual risk, documented in octavo-deck.md: TCP loopback has
              # no portable peer-credential check (SO_PEERCRED is AF_UNIX-only
              # and returns anonymous creds on TCP), so any local OS account
              # that can fetch the page can also fetch its per-process token.
              # The Deck assumes a single-user machine; loopback + token +
              # Host checks still stop web drive-bys from other origins.
              return True

          def send_bytes(self, code, body, content_type, extra=None):
              self.send_response(code)
              self.send_header("Content-Type", content_type)
              self.send_header("Content-Length", str(len(body)))
              self.send_header("Cache-Control", "no-store")
              self.send_header("X-Content-Type-Options", "nosniff")
              self.send_header("X-Frame-Options", "DENY")
              for key, value in (extra or {}).items():
                  self.send_header(key, value)
              self.end_headers()
              self.wfile.write(body)

          def send_json(self, code, obj):
              body = json.dumps(obj).encode("utf-8")
              self.send_bytes(code, body, "application/json; charset=utf-8")

          def send_text(self, code, text, content_type="text/plain; charset=utf-8"):
              self.send_bytes(code, text.encode("utf-8"), content_type)

          def redirect(self, location):
              self.send_response(302)
              self.send_header("Location", location)
              self.send_header("Content-Length", "0")
              self.send_header("Cache-Control", "no-store")
              self.end_headers()

          def find_app(self, app_id):
              return load_registry().get(app_id)

          def do_GET(self):
              parsed = urlparse(self.path)
              path = parsed.path
              if not self.host_ok():
                  self.send_json(421, {"error": "loopback Host required"})
                  return
              if not self.peer_ok():
                  self.send_json(403, {"error": "Deck is restricted to its owner"})
                  return
              if path == "/":
                  csp = ("default-src 'self'; base-uri 'none'; "
                         "frame-ancestors 'none'; "
                         "script-src 'self' 'unsafe-inline'; "
                         "style-src 'self' 'unsafe-inline'; "
                         "connect-src 'self'; img-src data:; form-action 'self'")
                  self.send_bytes(200, html_page().encode("utf-8"),
                                  "text/html; charset=utf-8",
                                  {"Content-Security-Policy": csp})
                  return
              if path == "/healthz":
                  self.send_json(200, {"ok": True, "version": VERSION})
                  return
              if path.startswith("/go/"):
                  self.handle_go(unquote(path[len("/go/"):]))
                  return
              if path.startswith("/api/") and not self.authorized():
                  self.send_json(403, {"error": "missing or bad Deck token"})
                  return
              if path == "/api/apps":
                  self.send_json(200, {
                      "version": VERSION,
                      "prefix": str(brew_prefix()),
                      "apps": views(),
                  })
                  return
              if path == "/api/status":
                  current = views()
                  with ThreadPoolExecutor(max_workers=8) as pool:
                      results = list(pool.map(probe, current))
                  self.send_json(200, {
                      view["id"]: result
                      for view, result in zip(current, results)
                  })
                  return
              if path.startswith("/api/logs/"):
                  self.handle_logs(unquote(path[len("/api/logs/"):]), parsed.query)
                  return
              self.send_json(404, {"error": "not found"})

          def do_POST(self):
              parsed = urlparse(self.path)
              path = parsed.path
              if not self.host_ok():
                  self.send_json(421, {"error": "loopback Host required"})
                  return
              if not self.peer_ok():
                  self.send_json(403, {"error": "Deck is restricted to its owner"})
                  return
              if not path.startswith("/api/services/"):
                  self.send_json(404, {"error": "not found"})
                  return
              if not self.authorized():
                  self.send_json(403, {"error": "missing or bad Deck token"})
                  return
              rest = path[len("/api/services/"):]
              parts = rest.split("/")
              if len(parts) != 2:
                  self.send_json(404, {"error": "not found"})
                  return
              app_id, action = unquote(parts[0]), parts[1]
              app = self.find_app(app_id)
              if app is None or action not in ACTIONS:
                  self.send_json(404, {"error": "unknown app or action"})
                  return
              service = app.get("service") or app_id
              result = run_service_action(service, action)
              _status_cache["at"] = None
              self.send_json(200, result)

          def handle_go(self, app_id):
              app = self.find_app(app_id)
              if app is None:
                  self.send_text(404, "Unknown app: {}\n".format(app_id))
                  return
              if app.get("open") is False:
                  self.send_text(404, "This service has no browser UI.\n")
                  return
              if app.get("auth") in ("dsh-token-log", "token-log"):
                  token_url = latest_token_url(app)
                  if token_url:
                      self.redirect(token_url)
                      return
                  self.send_text(
                      404,
                      "No launch token found in the {} service log yet.\n"
                      "Is the service running? Start it from Octavo Deck and "
                      "try again — the token is printed once at startup.\n"
                      .format(app.get("service") or app_id),
                      "text/plain; charset=utf-8")
                  return
              view = app_view(app, formula_env_for(app.get("service") or app["id"]), {})
              self.redirect(view["url"])

          def handle_logs(self, app_id, query_string):
              app = self.find_app(app_id)
              if app is None:
                  self.send_json(404, {"error": "unknown app"})
                  return
              raw_lines = parse_qs(query_string).get("lines", ["200"])[0]
              try:
                  count = int(raw_lines)
              except ValueError:
                  count = 200
              count = max(1, min(count, 1000))
              files = []
              for path in resolve_logs(app):
                  exists = path.exists()
                  files.append({
                      "path": str(path),
                      "exists": exists,
                      "lines": tail_lines(path, count) if exists else [],
                  })
              self.send_json(200, {"id": app_id, "files": files})


      def main(argv):
          host = os.environ.get("OCTAVO_DECK_HOST", DEFAULT_HOST)
          raw_port = os.environ.get("OCTAVO_DECK_PORT", str(DEFAULT_PORT))
          try:
              port = int(raw_port)
          except ValueError:
              port = DEFAULT_PORT
          args = argv[1:]
          index = 0
          while index < len(args):
              arg = args[index]
              if arg in ("-h", "--help"):
                  print("usage: octavo-deck.py [--host HOST] [--port PORT]")
                  return 0
              if arg == "--host" and index + 1 < len(args):
                  host = args[index + 1]
                  index += 2
                  continue
              if arg == "--port" and index + 1 < len(args):
                  port = int(args[index + 1])
                  index += 2
                  continue
              print("unknown argument: {}".format(arg), file=sys.stderr)
              return 2
          if host not in LOOPBACK_HOSTS:
              print("Octavo Deck refuses to bind non-loopback host: {}".format(host),
                    file=sys.stderr)
              return 2
          server = ThreadingHTTPServer((host, port), Handler)
          print("Octavo Deck {} listening on http://{}:{} (brew prefix {})".format(
              VERSION, host, port, brew_prefix()), flush=True)
          try:
              server.serve_forever()
          except KeyboardInterrupt:
              pass
          return 0


      if __name__ == "__main__":
          sys.exit(main(sys.argv))
    PY

    # The Deck registers itself like every other webapp: one JSON entry in
    # its own keg under share/octavo-deck/, discovered at request time.
    pkgshare.mkpath
    (pkgshare/"octavo-deck.json").write <<~JSON
      {
        "id": "octavo-deck",
        "title": "Octavo Deck",
        "description": "Landing page and registry for local web apps.",
        "glyph": "🂡",
        "port": #{DEFAULT_PORT},
        "port_env": "OCTAVO_DECK_PORT",
        "path": "/",
        "service": "octavo-deck",
        "health": "/healthz",
        "auth": "none",
        "logs": ["var/log/octavo-deck.log", "var/log/octavo-deck.err"]
      }
    JSON

    # `octavo-deck` opens the landing page in the default browser. This is
    # the "application" face of the service: an app-menu entry (below) whose
    # Exec is this opener, with no compiled window.
    (bin/"octavo-deck").write <<~SH
      #!/usr/bin/env bash
      set -euo pipefail

      PORT="${OCTAVO_DECK_PORT:-64700}"
      CONFIG_HOME="${HOMEBREW_USER_CONFIG_HOME:-${HOME}/.homebrew}"
      ENV_FILE="${CONFIG_HOME}/services/octavo-deck.env"
      if [[ -f "${ENV_FILE}" ]]; then
        # Mirror brew + the Deck server: ignore group/world-writable env
        # files, and only ever trust a numeric in-range port from the file.
        PERM="$(stat -Lc %a "${ENV_FILE}" 2>/dev/null \\
          || stat -Lf %Lp "${ENV_FILE}" 2>/dev/null || true)"
        if [[ "${PERM}" =~ ^[0-7]+$ ]] && (( (8#${PERM} & 8#22) == 0 )); then
          OVERRIDE="$(sed -n 's/^OCTAVO_DECK_PORT=//p' "${ENV_FILE}" | tail -n 1)"
          if [[ "${OVERRIDE}" =~ ^[0-9]+$ ]] \\
            && (( 10#${OVERRIDE} >= 1 && 10#${OVERRIDE} <= 65535 )); then
            PORT="${OVERRIDE}"
          fi
        fi
      fi
      [[ "${PORT}" =~ ^[0-9]+$ ]] || PORT=64700

      URL="http://127.0.0.1:${PORT}/"
      if [[ "$(uname)" == "Darwin" ]]; then
        exec open "${URL}"
      fi
      exec xdg-open "${URL}"
    SH
    chmod 0755, bin/"octavo-deck"

    (share/"applications").mkpath
    (share/"applications/octavo-deck.desktop").write <<~EOS
      [Desktop Entry]
      Type=Application
      Name=Octavo Deck
      Comment=Landing page for the local web apps in this tap
      Exec=#{opt_bin}/octavo-deck
      Terminal=false
      Categories=Network;Utility;
      StartupWMClass=octavo-deck
    EOS
  end

  # No post_install_steps desktop symlink: Homebrew 7 runs post-install in
  # an isolated temp HOME, so a `base: :home` step would land in the temp
  # dir and vanish. The caveats give the one-time manual link instead.

  service do
    run [formula_opt_bin("python@3.13")/"python3.13", opt_libexec/"octavo-deck.py"]
    run_type :immediate
    keep_alive true
    working_dir opt_libexec
    environment_variables PATH: std_service_path_env
    log_path var/"log/octavo-deck.log"
    error_log_path var/"log/octavo-deck.err"
  end

  def caveats
    <<~EOS
      Manage Octavo Deck with:

        brew services start octavo-deck
        brew services stop octavo-deck
        brew services restart octavo-deck

      Then open the landing page (or pick "Octavo Deck" in your app menu):

        octavo-deck
        http://127.0.0.1:64700

      Every webapp formula in this tap registers a card here automatically.
      Change the Deck port by adding OCTAVO_DECK_PORT=<port> to
      ~/.homebrew/services/octavo-deck.env and restarting the service.

      The Deck binds 127.0.0.1 only. Start/stop buttons and log viewing are
      protected by a per-restart token served to the page itself.

      The menu entry is installed at
      #{opt_prefix}/share/applications/octavo-deck.desktop, but desktop
      environments only scan $XDG_DATA_DIRS. Add the Homebrew prefix share
      dir to $XDG_DATA_DIRS for your graphical session once (see the
      kilo-desktop caveats for the session-start snippet), or link just
      this app by hand:

        apps_dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
        mkdir -p "$apps_dir"
        ln -s #{opt_prefix}/share/applications/octavo-deck.desktop "$apps_dir/"
        kbuildsycoca6 --noincremental  # KDE/Plasma; ignore on other desktops

      Remove a hand-made link after `brew uninstall`:

        rm -f "${XDG_DATA_HOME:-$HOME/.local/share}/applications/octavo-deck.desktop"
    EOS
  end

  test do
    require "json"
    require "net/http"
    require "socket"
    require "uri"

    assert_predicate bin/"octavo-deck", :executable?
    registry = JSON.parse((pkgshare/"octavo-deck.json").read)
    assert_equal "octavo-deck", registry["id"]
    assert_equal 64_700, registry["port"]
    assert_equal "OCTAVO_DECK_PORT", registry["port_env"]

    port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
    prefix = testpath/"fake-prefix"
    (prefix/"opt/fakeapp/share/octavo-deck").mkpath
    (prefix/"opt/fakebackend/share/octavo-deck").mkpath
    (prefix/"opt/octavo-deck").mkpath
    (prefix/"var/log").mkpath
    (testpath/"home").mkpath
    # Per-formula env file (services/<formula>.env is what brew services
    # reads); the Deck must resolve FAKE_PORT from fakeapp.env only.
    (testpath/"home/.homebrew/services").mkpath
    (testpath/"home/.homebrew/services/fakeapp.env").write "FAKE_PORT=8888\n"
    fake_app = {
      "id"          => "fakeapp",
      "title"       => "Fake App",
      "description" => "Fixture registered from a keg file.",
      "glyph"       => "F",
      "port"        => 9_999,
      "port_env"    => "FAKE_PORT",
      "path"        => "/",
      "service"     => "fakeapp",
      "health"      => "/",
      "auth"        => "dsh-token-log",
      "logs"        => ["var/log/fakeapp.log"],
    }
    (prefix/"opt/fakeapp/share/octavo-deck/fakeapp.json")
      .write JSON.generate(fake_app)
    fake_backend = {
      "id"      => "fakebackend",
      "title"   => "Fake Backend",
      "port"    => 9_998,
      "service" => "fakebackend",
      "open"    => false,
    }
    (prefix/"opt/fakebackend/share/octavo-deck/fakebackend.json")
      .write JSON.generate(fake_backend)
    (prefix/"var/log/fakeapp.log")
      .write "boot http://127.0.0.1:9999/?token=abc123 done\n"

    env = {
      "OCTAVO_DECK_PORT"          => port.to_s,
      "OCTAVO_DECK_PREFIX"        => prefix.to_s,
      "HOME"                      => (testpath/"home").to_s,
      "HOMEBREW_USER_CONFIG_HOME" => (testpath/"home/.homebrew").to_s,
    }
    server_log = testpath/"octavo-deck.log"
    pid = spawn(env, formula_opt_bin("python@3.13")/"python3.13",
                libexec/"octavo-deck.py", chdir: libexec,
                out: server_log.to_s, err: [:child, :out])
    base = "http://127.0.0.1:#{port}"
    begin
      health = nil
      60.times do
        health = Net::HTTP.get_response(URI("#{base}/healthz"))
        break
      rescue SystemCallError
        sleep 0.5
      end
      flunk "octavo-deck did not answer /healthz:\n#{server_log.read}" if health.nil?

      assert_equal "200", health.code

      index = Net::HTTP.get_response(URI("#{base}/"))
      token = index.body[/const TOKEN = "([^"]+)"/, 1]
      refute_nil token
      headers = { "X-Octavo-Deck-Token" => token }

      apps = JSON.parse(Net::HTTP.get(URI("#{base}/api/apps"), headers))
      ids = apps["apps"].map { |app| app["id"] }
      assert_includes ids, "fakeapp"
      assert_includes ids, "fakebackend"
      assert_includes ids, "octavo-deck"
      fake_view = apps["apps"].find { |app| app["id"] == "fakeapp" }
      assert_equal 8_888, fake_view["port"]
      backend_view = apps["apps"].find { |app| app["id"] == "fakebackend" }
      assert_equal false, backend_view["open"]

      go = Net::HTTP.get_response(URI("#{base}/go/fakeapp"))
      assert_equal "302", go.code
      assert_equal "http://127.0.0.1:9999/?token=abc123", go["location"]
      assert_equal "404", Net::HTTP.get_response(URI("#{base}/go/fakebackend")).code

      logs = JSON.parse(Net::HTTP.get(URI("#{base}/api/logs/fakeapp"), headers))
      assert_match "token=abc123", logs["files"].first["lines"].join("\n")

      unauth = Net::HTTP.post(URI("#{base}/api/services/fakeapp/start"), "")
      assert_equal "403", unauth.code
    ensure
      Process.kill("TERM", pid)
      Process.wait(pid)
    end
  end
end
