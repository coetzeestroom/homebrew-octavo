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

  # Upstream default port: `aoe serve` falls back to $AOE_SERVE_PORT, then
  # 8080. No --port flag here on purpose, so the env override wins.
  DEFAULT_PORT = 8_080

  def install
    # Wrapper formula — the service definition is what matters.
    # Install upstream documentation so the keg is not empty.
    pkgshare.install "README.md"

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
        "auth": "none",
        "logs": ["var/log/aoe-dashboard.log", "var/log/aoe-dashboard.err"]
      }
    JSON
  end

  service do
    run [formula_opt_bin("aoe")/"aoe", "serve", "--host", "127.0.0.1", "--auth", "none"]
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

      The dashboard listens on http://127.0.0.1:8080 (upstream default) and
      is configured for passwordless access. It is registered with Octavo
      Deck (`brew services start octavo-deck`).

      Port override (8080 is also omnirouter's default): add
      AOE_SERVE_PORT=<port> to ~/.homebrew/services/formula.env, then
      `brew services restart aoe-dashboard`. Octavo Deck shows the
      effective port and warns about shared ports.
    EOS
  end

  test do
    require "json"

    assert_path_exists pkgshare/"README.md"

    registry = JSON.parse((share/"octavo-deck/aoe-dashboard.json").read)
    assert_equal "aoe-dashboard", registry["id"]
    assert_equal 8_080, registry["port"]
    assert_equal "AOE_SERVE_PORT", registry["port_env"]
  end
end
