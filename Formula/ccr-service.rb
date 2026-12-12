class CcrService < Formula
  desc "Service wrapper for claude-code-router (ccr) - router gateway and web UI"
  homepage "https://github.com/musistudio/claude-code-router"
  url "https://github.com/musistudio/claude-code-router/archive/refs/tags/v3.1.6.tar.gz"
  sha256 "ddfc7b235aaa7a6d48c2d1183ae14d1c4f91f264974d3f3498fc7d2265e9cb59"
  license "MIT"
  head "https://github.com/musistudio/claude-code-router.git", branch: "main"

  depends_on "claude-code-router"

  # Upstream default management-UI port (`ccr serve` falls back to
  # $CCR_WEB_PORT, then 3458; the model gateway stays on 3456). No --port
  # flag in the service block on purpose, so the env override wins.
  DEFAULT_PORT = 3_458

  def install
    # Wrapper formula — the service definition is what matters.
    # Brew's empty-installation check ignores INSTALL_RECEIPT.json, so
    # install a real marker file into libexec.
    (libexec/"SERVICE_WRAPPER").write <<~EOS
      ccr-service is a service wrapper for claude-code-router.
      Run `brew services start ccr-service` to start the router.
    EOS

    # Register this app with Octavo Deck (see octavo-deck.md in the tap).
    # The card links to the management UI; the gateway port is in the text.
    (share/"octavo-deck").mkpath
    (share/"octavo-deck/ccr-service.json").write <<~JSON
      {
        "id": "ccr-service",
        "title": "Claude Code Router",
        "description": "Model gateway (:3456) and management UI (:3458).",
        "glyph": "Cc",
        "port": #{DEFAULT_PORT},
        "port_env": "CCR_WEB_PORT",
        "path": "/",
        "service": "ccr-service",
        "health": "/",
        "auth": "token-log",
        "token_param": "ccr_web_token",
        "logs": ["var/log/ccr.log", "var/log/ccr.err"]
      }
    JSON
  end

  service do
    ccr_bin = "#{HOMEBREW_PREFIX}/opt/claude-code-router/bin/ccr"
    run [ccr_bin, "serve", "--no-open"]
    run_type :immediate
    keep_alive true
    working_dir Dir.home
    environment_variables PATH: std_service_path_env
    log_path var/"log/ccr.log"
    error_log_path var/"log/ccr.err"
  end

  def caveats
    <<~EOS
      Manage the Claude Code Router service with:

        brew services start ccr-service
        brew services stop ccr-service
        brew services restart ccr-service

      The web management UI will be available at http://127.0.0.1:3458
      and the model gateway at http://127.0.0.1:3456. The UI is registered
      with Octavo Deck (`brew services start octavo-deck`): open it via its
      Deck card, which redirects with the fresh `ccr_web_token` parameter
      ccr prints at startup — a plain tab gets a page whose management
      RPC calls return 401.

      UI port override: add CCR_WEB_PORT=<port> to
      ~/.homebrew/services/ccr-service.env, then `brew services restart
      ccr-service`. The gateway port is configured in the CCR web UI.

      Configuration lives in ~/.claude-code-router/. Open the web UI to add
      providers, then apply an Agent Config profile to connect Claude Code
      or other coding agents to the router.

      This service depends on claude-code-router (installed automatically).
    EOS
  end

  test do
    require "json"

    assert_path_exists libexec/"SERVICE_WRAPPER"
    assert_path_exists "#{HOMEBREW_PREFIX}/opt/claude-code-router/bin/ccr"

    registry = JSON.parse((share/"octavo-deck/ccr-service.json").read)
    assert_equal "ccr-service", registry["id"]
    assert_equal 3_458, registry["port"]
    assert_equal "CCR_WEB_PORT", registry["port_env"]
  end
end
