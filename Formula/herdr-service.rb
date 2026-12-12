class HerdrService < Formula
  desc "Service wrapper for Herdr WebUI (terminal multiplexer)"
  homepage "https://github.com/alecuba16/herdr-webui"
  # Fetch formality like the other wrapper formulae in this tap: the binary
  # itself comes from the dependency below (alecuba16/tap/herdr-webui, the
  # upstream formula), this formula only adds the service + Deck entry.
  url "https://github.com/alecuba16/herdr-webui/releases/download/v0.7.60/herdr-webui-linux-x86_64.tar.gz"
  sha256 "2f1fb2eac137048c93e044a3025c6ca5a819cf6076e1b8101c15d98bd9bdc2ac"
  license "MIT"

  livecheck do
    url "https://github.com/alecuba16/herdr-webui/releases/latest"
    strategy :github_latest
  end

  depends_on "alecuba16/tap/herdr-webui"

  # Upstream default bind is 127.0.0.1:8787 (no --bind flag). That collides
  # with hermes-webui's default 8787; override one of them via its per-formula env file
  # (HERDR_WEBUI_PORT here, HERMES_WEBUI_PORT there).
  DEFAULT_PORT = 8_787

  def install
    # Service entry point: builtin backend over plain loopback HTTP, the
    # same flags the upstream quick-start uses. The bind port comes from
    # HERDR_WEBUI_PORT in the service environment (herdr-service.env).
    (libexec/"herdr-webui-serve").write <<~SH
      #!/usr/bin/env bash
      set -euo pipefail
      exec "#{formula_opt_bin("herdr-webui")}/herdr-webui" \\
        --https off --backend-mode builtin \\
        --bind "127.0.0.1:${HERDR_WEBUI_PORT:-8787}"
    SH
    chmod 0755, libexec/"herdr-webui-serve"

    # Register this app with Octavo Deck (see octavo-deck.md in the tap).
    (share/"octavo-deck").mkpath
    (share/"octavo-deck/herdr-service.json").write <<~JSON
      {
        "id": "herdr-service",
        "title": "Herdr WebUI",
        "description": "Terminal multiplexer web UI (builtin backend).",
        "glyph": "He",
        "port": #{DEFAULT_PORT},
        "port_env": "HERDR_WEBUI_PORT",
        "path": "/",
        "service": "herdr-service",
        "health": "/",
        "auth": "none",
        "logs": ["var/log/herdr-service.log", "var/log/herdr-service.err"]
      }
    JSON
  end

  service do
    run ["#{opt_libexec}/herdr-webui-serve"]
    run_type :immediate
    keep_alive true
    working_dir Dir.home
    environment_variables PATH: std_service_path_env
    log_path var/"log/herdr-service.log"
    error_log_path var/"log/herdr-service.err"
  end

  def caveats
    <<~EOS
      Manage the Herdr WebUI service with:

        brew services start herdr-service
        brew services stop herdr-service
        brew services restart herdr-service

      Herdr WebUI listens on http://127.0.0.1:8787 (upstream default) and
      is registered with Octavo Deck (`brew services start octavo-deck`).

      This wrapper depends on the upstream formula in alecuba16/tap/herdr-webui
      (tap and trust it first if needed: `brew tap alecuba16/tap &&
      brew trust alecuba16/tap`). That formula ships
      its own brew service for the same binary and port — start only one of
      herdr-service (this tap, Deck-registered) or herdr-webui (upstream).

      Port 8787 is also hermes-webui's default: only run one of them on
      8787. Override with HERDR_WEBUI_PORT=<port> in
      ~/.homebrew/services/herdr-service.env, then restart the service. Octavo
      Deck shows the effective port and warns about shared ports.
    EOS
  end

  test do
    require "json"

    assert_predicate libexec/"herdr-webui-serve", :executable?
    assert_match "--bind", (libexec/"herdr-webui-serve").read
    assert_path_exists "#{HOMEBREW_PREFIX}/opt/herdr-webui/bin/herdr-webui"

    registry = JSON.parse((share/"octavo-deck/herdr-service.json").read)
    assert_equal "herdr-service", registry["id"]
    assert_equal 8_787, registry["port"]
    assert_equal "HERDR_WEBUI_PORT", registry["port_env"]
  end
end
