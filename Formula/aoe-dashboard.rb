class AoeDashboard < Formula
  desc "Web dashboard service for Agent of Empires"
  homepage "https://github.com/agent-of-empires/agent-of-empires"
  url "https://github.com/agent-of-empires/agent-of-empires/archive/refs/tags/v1.28.0.tar.gz"
  sha256 "b75085d3ca9837b06555b9ff2cb16a1e8c2eed0cd786a86fac67ae1cde8ae769"
  license "MIT"

  livecheck do
    url :stable
    regex(/^v?(\d+(?:\.\d+)+)$/i)
    strategy :git
  end

  depends_on "aoe"

  # Tap-chosen default port 7001 (free in this tap; verified against the
  # registry table in octavo-deck.md). Upstream `aoe serve` defaults to
  # 8080, which omnirouter also defaults to, so both moved: the serve
  # wrapper passes --port "${AOE_SERVE_PORT:-7001}", keeping the env
  # override working and winning over any [serve] port in config.toml.
  # Auth is upstream's default token auth (1.28 refuses --auth=none
  # without --behind-proxy): the token URL is printed at startup and
  # Octavo Deck's /go redirect extracts it from the service log.
  DEFAULT_PORT = 7_001

  def install
    # Wrapper formula — the service definition is what matters.
    # Install upstream documentation so the keg is not empty.
    pkgshare.install "README.md"

    # --foreground is required under brew services: `aoe serve` daemonizes
    # by default, so without it the parent exits, keep_alive restarts it,
    # and each restart fails verifying the still-running daemon child.
    (libexec/"aoe-serve").write <<~SH
      #!/usr/bin/env bash
      set -euo pipefail
      exec "#{formula_opt_bin("aoe")}/aoe" serve --foreground \\
        --host 127.0.0.1 --port "${AOE_SERVE_PORT:-7001}"
    SH
    chmod 0755, libexec/"aoe-serve"

    # Register this app with Octavo Deck (see octavo-deck.md in the tap).
    (share/"octavo-deck").mkpath
    (share/"octavo-deck/aoe-dashboard.json").write <<~JSON
      {
        "id": "aoe-dashboard",
        "title": "Agent of Empires",
        "description": "Terminal session manager dashboard.",
        "glyph": "Ao",
        "port": #{DEFAULT_PORT},
        "port_env": "AOE_SERVE_PORT",
        "path": "/",
        "service": "aoe-dashboard",
        "health": "/",
        "auth": "token-log",
        "logs": ["var/log/aoe-dashboard.log", "var/log/aoe-dashboard.err"]
      }
    JSON
  end

  service do
    run ["#{opt_libexec}/aoe-serve"]
    run_type :immediate
    keep_alive true
    working_dir Dir.home
    environment_variables PATH: "#{formula_opt_bin("aoe")}:#{std_service_path_env}"
    log_path var/"log/aoe-dashboard.log"
    error_log_path var/"log/aoe-dashboard.err"
  end

  def caveats
    <<~EOS
      Manage the Agent of Empires dashboard with:

        brew services start aoe-dashboard
        brew services stop aoe-dashboard
        brew services restart aoe-dashboard

      The dashboard listens on http://127.0.0.1:7001 (tap-chosen; upstream
      defaults to 8080, shared with omnirouter). `aoe serve` uses token
      auth and prints a fresh ?token= URL on every start, so open it via
      its Octavo Deck card (`brew services start octavo-deck`), which
      redirects to that URL, or grab it from the service log:

        grep -o 'http://[^ ]*token=[^ ]*' "#{var}/log/aoe-dashboard.log" | tail -1

      Port override: add AOE_SERVE_PORT=<port> to
      ~/.homebrew/services/aoe-dashboard.env, then `brew services restart
      aoe-dashboard`. Octavo Deck shows the effective port.

      Run only this service or a standalone `aoe serve` daemon, not both:
      aoe keeps a single daemon and refuses to replace one it cannot
      verify (see the service log if the dashboard never comes up).
    EOS
  end

  test do
    require "json"

    assert_path_exists pkgshare/"README.md"
    assert_predicate libexec/"aoe-serve", :executable?

    registry = JSON.parse((share/"octavo-deck/aoe-dashboard.json").read)
    assert_equal "aoe-dashboard", registry["id"]
    assert_equal 7_001, registry["port"]
    assert_equal "AOE_SERVE_PORT", registry["port_env"]
  end
end
