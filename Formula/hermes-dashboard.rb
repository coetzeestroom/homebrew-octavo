class HermesDashboard < Formula
  desc "Web Dashboard for Hermes Agent - config, API keys, sessions"
  homepage "https://hermes-agent.nousresearch.com/docs/user-guide/features/web-dashboard"
  url "https://github.com/NousResearch/hermes-agent/archive/refs/tags/v2026.9.24.tar.gz"
  sha256 "15b15ce4e6ec8ea424a081823709d1e17f0943e7b42b59597d24ebb94cbd1742"
  license "MIT"
  head "https://github.com/NousResearch/hermes-agent.git", branch: "main"

  livecheck do
    url :stable
    strategy :github_releases
    regex(/^v?(20\d{2}\.\d{1,2}\.\d{1,2}(?:\.\d+)?)$/i)
  end

  depends_on "hermes-agent"

  # The dashboard CLI takes --port but reads no port env var upstream, so
  # the serve wrapper supplies HERMES_DASHBOARD_PORT (default 9119, the
  # port hermes-workspace's HERMES_DASHBOARD_URL expects).
  DEFAULT_PORT = 9_119

  def install
    # Wrapper formula — the service definition is what matters. Brew's
    # empty-installation check ignores INSTALL_RECEIPT.json (the old
    # pattern here), so install a real marker file into libexec.
    (libexec/"SERVICE_WRAPPER").write <<~EOS
      hermes-dashboard is a service wrapper for Hermes Agent.
      Run `brew services start hermes-dashboard` to start the dashboard.
    EOS

    # Resolve the Hermes home at service start, not install time: brew
    # installs with HOME pointed at a temp buildpath, so baking Dir.home
    # into a script here would point at a deleted temp dir. The service
    # block sets HERMES_HOME, evaluated at `brew services start` time.
    (libexec/"hermes-dashboard-serve").write <<~SH
      #!/usr/bin/env bash
      set -euo pipefail
      HERMES_HOME="${HERMES_HOME:-${HOME}/.hermes}"
      exec "${HERMES_HOME}/hermes-agent/venv/bin/hermes" dashboard \
        --port "${HERMES_DASHBOARD_PORT:-9119}" --host 127.0.0.1 \
        --no-open --insecure
    SH
    chmod 0755, libexec/"hermes-dashboard-serve"

    # Register this app with Octavo Deck (see octavo-deck.md in the tap).
    (share/"octavo-deck").mkpath
    (share/"octavo-deck/hermes-dashboard.json").write <<~JSON
      {
        "id": "hermes-dashboard",
        "title": "Hermes Dashboard",
        "description": "Hermes Agent config, API keys and sessions.",
        "glyph": "H",
        "port": #{DEFAULT_PORT},
        "port_env": "HERMES_DASHBOARD_PORT",
        "path": "/",
        "service": "hermes-dashboard",
        "health": "/",
        "auth": "none",
        "logs": ["var/log/hermes-dashboard.log", "var/log/hermes-dashboard.err"]
      }
    JSON
  end

  service do
    hermes_home = "#{Dir.home}/.hermes"
    hermes_venv = "#{hermes_home}/hermes-agent/venv"
    dash_path = "#{hermes_venv}/bin:#{hermes_home}/hermes-agent/node_modules/.bin" \
                ":#{hermes_home}/node/bin:#{Dir.home}/.local/bin:#{std_service_path_env}"
    run ["#{opt_libexec}/hermes-dashboard-serve"]
    run_type :immediate
    keep_alive true
    working_dir hermes_home
    environment_variables(
      PATH:        dash_path,
      VIRTUAL_ENV: hermes_venv,
      HERMES_HOME: hermes_home,
    )
    log_path var/"log/hermes-dashboard.log"
    error_log_path var/"log/hermes-dashboard.err"
  end

  def caveats
    <<~EOS
      Manage the Hermes Dashboard with:

        brew services start hermes-dashboard
        brew services stop hermes-dashboard
        brew services restart hermes-dashboard

      The dashboard will be available at http://127.0.0.1:9119 and is
      registered with Octavo Deck (`brew services start octavo-deck`).

      Port override: add HERMES_DASHBOARD_PORT=<port> to
      ~/.homebrew/services/hermes-dashboard.env and restart the service. Note
      hermes-workspace expects the dashboard at :9119 by default; update
      its HERMES_DASHBOARD_URL if you move the dashboard.

      This service depends on hermes-agent (installed separately).
    EOS
  end

  test do
    require "json"

    assert_path_exists libexec/"SERVICE_WRAPPER"
    assert_predicate libexec/"hermes-dashboard-serve", :executable?
    assert_match "HERMES_HOME", (libexec/"hermes-dashboard-serve").read

    registry = JSON.parse((share/"octavo-deck/hermes-dashboard.json").read)
    assert_equal "hermes-dashboard", registry["id"]
    assert_equal 9_119, registry["port"]
    assert_equal "HERMES_DASHBOARD_PORT", registry["port_env"]
  end
end
