class Omnirouter < Formula
  desc "LLM gateway and web dashboard service"
  homepage "https://github.com/Godde3s/omnirouter"
  url "https://github.com/Godde3s/omnirouter/releases/download/v1.4.0/dist-omnirouter-linux-amd64.tar.gz"
  sha256 "883d2ea6e7a3d9069a4e08f6883814d1db29afb3901d9a7e12bd748349f4b488"
  license "MIT"

  livecheck do
    url "https://github.com/Godde3s/omnirouter/releases/latest"
    strategy :github_latest
  end

  depends_on arch: :x86_64
  depends_on :linux

  # Tap-chosen default port 7002 (free in this tap; verified against the
  # registry table in octavo-deck.md). The binary reads PORT with an
  # upstream default of 8080, shared with aoe-dashboard, so both moved;
  # the serve wrapper still honours OMNIROUTER_PORT from omnirouter.env.
  DEFAULT_PORT = 7_002

  def install
    # Install the upstream Go binary.
    bin.install "omnirouter-linux-amd64" => "omnirouter"

    # Service entry point. The binary reads PORT from the environment;
    # the wrapper maps the namespaced OMNIROUTER_PORT override onto it so
    # omnirouter.env needs no bare PORT.
    (libexec/"omnirouter-serve").write <<~SH
      #!/usr/bin/env bash
      set -euo pipefail
      # Upstream defaults HOST=0.0.0.0 with ADMIN_PASSWORD=admin; pin the
      # bind to loopback so the persistent service is never LAN-exposed
      # with the default admin password.
      export HOST=127.0.0.1
      export PORT="${OMNIROUTER_PORT:-7002}"
      exec "#{opt_bin}/omnirouter"
    SH
    chmod 0755, libexec/"omnirouter-serve"

    # Register this app with Octavo Deck (see octavo-deck.md in the tap).
    (share/"octavo-deck").mkpath
    (share/"octavo-deck/omnirouter.json").write <<~JSON
      {
        "id": "omnirouter",
        "title": "OmniRouter",
        "description": "LLM router gateway and dashboard.",
        "glyph": "Om",
        "port": #{DEFAULT_PORT},
        "port_env": "OMNIROUTER_PORT",
        "path": "/",
        "service": "omnirouter",
        "health": "/",
        "auth": "none",
        "logs": ["var/log/omnirouter.log", "var/log/omnirouter.err"]
      }
    JSON
  end

  service do
    run ["#{opt_libexec}/omnirouter-serve"]
    run_type :immediate
    keep_alive true
    working_dir Dir.home
    environment_variables PATH: std_service_path_env
    log_path var/"log/omnirouter.log"
    error_log_path var/"log/omnirouter.err"
  end

  def caveats
    <<~EOS
      Manage the OmniRouter service with:

        brew services start omnirouter
        brew services stop omnirouter
        brew services restart omnirouter

      OmniRouter listens on http://127.0.0.1:7002 (tap-chosen; upstream
      defaults to 8080, shared with aoe-dashboard) and is registered with
      Octavo Deck (`brew services start octavo-deck`). The bind is pinned
      to loopback (upstream defaults to 0.0.0.0); upstream also defaults
      ADMIN_PASSWORD to "admin" — set a real one in
      ~/.homebrew/services/omnirouter.env if you ever widen the bind.

      Override with OMNIROUTER_PORT=<port> in
      ~/.homebrew/services/omnirouter.env, then restart the service. Octavo
      Deck shows the effective port.
    EOS
  end

  test do
    require "json"

    assert_predicate bin/"omnirouter", :executable?
    assert_predicate libexec/"omnirouter-serve", :executable?

    registry = JSON.parse((share/"octavo-deck/omnirouter.json").read)
    assert_equal "omnirouter", registry["id"]
    assert_equal 7_002, registry["port"]
    assert_equal "OMNIROUTER_PORT", registry["port_env"]
  end
end
