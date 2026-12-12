class HermesWebui < Formula
  include Language::Python::Virtualenv

  desc "Chat UI server for a running Hermes Agent gateway"
  homepage "https://github.com/nesquena/hermes-webui"
  url "https://github.com/nesquena/hermes-webui/archive/refs/tags/v0.52.796.tar.gz"
  sha256 "55443feb5d1dbac0e4ef961c2d80521af887d25bbb3e8e3e3de6907edc719340"
  license "MIT"

  livecheck do
    url :stable
    strategy :github_latest
  end

  depends_on "libyaml"
  depends_on "python@3.13"

  # Upstream default port (server.py reads HERMES_WEBUI_PORT, default 8787).
  # Collides with herdr-webui's default; override one of them via hermes-webui.env.
  DEFAULT_PORT = 8_787

  # The WebUI only needs PyYAML at run time. `cryptography` (upstream's optional
  # passkey/WebAuthn support) is deliberately not bundled: it would drag a full
  # Rust build into every install. Password auth via HERMES_WEBUI_PASSWORD works
  # without it.
  resource "pyyaml" do
    url "https://files.pythonhosted.org/packages/05/8e/961c0007c59b8dd7729d542c61a4d537767a59645b82a0b521206e1e25c2/pyyaml-6.0.3.tar.gz"
    sha256 "d76623373421df22fb4cf8817020cbb7ef15c725b9d5e45f17e189bfc384190f"
  end

  def install
    # Only the files the server actually loads are installed; docs, tests,
    # Container files and Nix expressions are left out of the installed payload.
    # Every top-level module is installed by glob because upstream adds new ones
    # that `server.py` imports at startup (e.g. `startup_memory_limits.py` in
    # v0.52.757); a missing module makes the server exit immediately.
    libexec.install Dir["*.py"], "api", "static", "scripts", "pyproject.toml",
                    "requirements.txt", "LICENSE", "README.md"

    # Upstream's config discovery looks for `.venv` inside the repo root, so the
    # Homebrew-managed virtualenv lives at libexec/.venv on purpose.
    venv = virtualenv_create(libexec/".venv", "python3.13")
    venv.pip_install resource("pyyaml")

    # Service entry point. The server reads HERMES_WEBUI_PORT from the
    # environment (upstream default 8787), so a port override in
    # ~/.homebrew/services/hermes-webui.env takes effect on the next
    # `brew services restart hermes-webui` with no formula edit. Octavo
    # Deck resolves the same variable for its card. The host is pinned
    # to loopback: passing a non-loopback HERMES_WEBUI_HOST through
    # would expose the WebUI and its session state on the LAN.
    (libexec/"hermes-webui-serve").write <<~SH
      #!/usr/bin/env bash
      set -euo pipefail
      cd "#{opt_libexec}"
      export HERMES_WEBUI_HOST=127.0.0.1
      exec "#{opt_libexec}/.venv/bin/python" "#{opt_libexec}/server.py"
    SH
    chmod 0755, libexec/"hermes-webui-serve"

    # Register this app with Octavo Deck (see octavo-deck.md in the tap).
    (share/"octavo-deck").mkpath
    (share/"octavo-deck/hermes-webui.json").write <<~JSON
      {
        "id": "hermes-webui",
        "title": "Hermes WebUI",
        "description": "Chat UI for a running Hermes Agent gateway.",
        "glyph": "Hw",
        "port": #{DEFAULT_PORT},
        "port_env": "HERMES_WEBUI_PORT",
        "path": "/",
        "service": "hermes-webui",
        "health": "/health",
        "auth": "none",
        "logs": ["var/log/hermes-webui.log", "var/log/hermes-webui.err"]
      }
    JSON
  end

  service do
    run ["#{opt_libexec}/hermes-webui-serve"]
    run_type :immediate
    keep_alive true
    working_dir opt_libexec
    environment_variables PATH: "#{formula_opt_bin("python@3.13")}:#{std_service_path_env}"
    log_path var/"log/hermes-webui.log"
    error_log_path var/"log/hermes-webui.err"
  end

  def caveats
    <<~EOS
      Manage the Hermes WebUI service with:

        brew services start hermes-webui
        brew services stop hermes-webui
        brew services restart hermes-webui

      The WebUI listens on http://127.0.0.1:8787 (upstream default) and is
      registered with Octavo Deck (`brew services start octavo-deck`).

      Chat needs a running Hermes Agent gateway; the UI itself starts without
      one and reports the agent as offline.

      Port override (it collides with herdr-webui's default 8787): add
      HERMES_WEBUI_PORT=<port> to ~/.homebrew/services/hermes-webui.env, then
      `brew services restart hermes-webui`. Octavo Deck shows the effective
      port. Set HERMES_WEBUI_PASSWORD in the same file to require a password.
      Optional passkey/WebAuthn support is not bundled (it needs Python
      `cryptography`); the server starts fine without it.

      Session state follows upstream defaults (~/.hermes) unless
      HERMES_WEBUI_STATE_DIR is set in hermes-webui.env.
    EOS
  end

  test do
    require "json"
    require "net/http"
    require "socket"

    assert_predicate libexec/"hermes-webui-serve", :executable?
    assert_match "6.0", shell_output("#{libexec}/.venv/bin/python -c 'import yaml; print(yaml.__version__)'")

    registry = JSON.parse((share/"octavo-deck/hermes-webui.json").read)
    assert_equal "hermes-webui", registry["id"]
    assert_equal 8_787, registry["port"]
    assert_equal "HERMES_WEBUI_PORT", registry["port_env"]

    port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
    (testpath/"state").mkpath
    env = {
      "HERMES_WEBUI_HOST"      => "127.0.0.1",
      "HERMES_WEBUI_PORT"      => port.to_s,
      "HERMES_WEBUI_STATE_DIR" => (testpath/"state").to_s,
    }
    server_log = testpath/"server.log"
    pid = spawn(env, libexec/".venv/bin/python", libexec/"server.py",
                chdir: libexec, out: server_log.to_s, err: [:child, :out])
    begin
      response = nil
      60.times do
        response = Net::HTTP.get_response(URI("http://127.0.0.1:#{port}/health"))
        break
      rescue SystemCallError
        sleep 0.5
      end
      flunk "server did not answer /health on 127.0.0.1:#{port}:\n#{server_log.read}" if response.nil?

      assert_equal "200", response.code
    ensure
      Process.kill("TERM", pid)
      Process.wait(pid)
    end
  end
end
