class HermesWorkspace < Formula
  desc "Control plane server for a Hermes Agent gateway"
  homepage "https://github.com/outsourc-e/hermes-workspace"
  url "https://github.com/outsourc-e/hermes-workspace/archive/refs/tags/v2.3.0.tar.gz"
  sha256 "1b0f4478527af098b0cefe33c61ec7dee16e520a30ec195fa0919eba577ddbbc"
  license "MIT"

  livecheck do
    url :stable
    strategy :github_latest
  end

  depends_on "pnpm" => :build
  depends_on "node"

  # Upstream default port (`process.env.PORT || "3000"` in server-entry.js).
  # Override with HERMES_WORKSPACE_PORT in hermes-workspace.env; the serve wrapper
  # maps it to the PORT the upstream server reads.
  DEFAULT_PORT = 3_000

  # The SSR server is bundled with esbuild so the installed app does not ship
  # ~1 GB of node_modules; CJS dependencies still call `require` for Node
  # builtins, which ESM output needs a real `require` for.
  ESBUILD_BANNER = "import { createRequire as __cr } from 'node:module'; " \
                   "const require = __cr(import.meta.url);".freeze

  def install
    # The lockfile pins build scripts for esbuild and the native resolver, and
    # pnpm refuses to install until every scripted dependency is classified.
    # Electron is a desktop-packaging dev dependency and is not needed here.
    system "pnpm", "install", "--frozen-lockfile",
           "--store-dir", (buildpath/".pnpm-store").to_s,
           "--allow-build=esbuild", "--allow-build=unrs-resolver",
           "--allow-build=!electron", "--allow-build=!electron-winstaller"

    ENV["NODE_OPTIONS"] = "--max-old-space-size=4096"
    system "pnpm", "build"

    # Roll the SSR server and its runtime dependencies into one ESM file.
    libexec.mkpath
    system "pnpm", "exec", "esbuild", "server-entry.js",
           "--bundle", "--platform=node", "--format=esm", "--target=node20",
           "--log-level=error", "--banner:js=#{ESBUILD_BANNER}",
           "--outfile=#{libexec}/server.mjs"

    libexec.install "dist", "skills"

    # Service entry point. HOST stays pinned to loopback: server-entry.js
    # refuses non-loopback binds without a password, and a brew service
    # should never silently expose a terminal/file control plane.
    (libexec/"hermes-workspace-serve").write <<~SH
      #!/usr/bin/env bash
      set -euo pipefail
      cd "#{opt_libexec}"
      export HOST=127.0.0.1
      export PORT="${HERMES_WORKSPACE_PORT:-3000}"
      export NODE_ENV=production
      exec "#{formula_opt_bin("node")}/node" "#{opt_libexec}/server.mjs"
    SH
    chmod 0755, libexec/"hermes-workspace-serve"

    # Register this app with Octavo Deck (see octavo-deck.md in the tap).
    (share/"octavo-deck").mkpath
    (share/"octavo-deck/hermes-workspace.json").write <<~JSON
      {
        "id": "hermes-workspace",
        "title": "Hermes Workspace",
        "description": "Control plane for a Hermes Agent gateway.",
        "glyph": "Hs",
        "port": #{DEFAULT_PORT},
        "port_env": "HERMES_WORKSPACE_PORT",
        "path": "/",
        "service": "hermes-workspace",
        "health": "/",
        "auth": "none",
        "logs": ["var/log/hermes-workspace.log", "var/log/hermes-workspace.err"]
      }
    JSON
  end

  service do
    run ["#{opt_libexec}/hermes-workspace-serve"]
    run_type :immediate
    keep_alive true
    working_dir opt_libexec
    environment_variables PATH: "#{formula_opt_bin("node")}:#{std_service_path_env}"
    log_path var/"log/hermes-workspace.log"
    error_log_path var/"log/hermes-workspace.err"
  end

  def caveats
    <<~EOS
      Manage the Hermes Workspace service with:

        brew services start hermes-workspace
        brew services stop hermes-workspace
        brew services restart hermes-workspace

      The Workspace listens on http://127.0.0.1:3000 (upstream default) and
      is registered with Octavo Deck (`brew services start octavo-deck`).

      The Workspace is a control plane for a Hermes Agent gateway. Point it
      at your gateway in ~/.homebrew/services/hermes-workspace.env, e.g.:

        HERMES_API_URL=http://127.0.0.1:8642
        HERMES_DASHBOARD_URL=http://127.0.0.1:9119

      then restart the service. Without a gateway the UI still opens and
      reports the agent as offline.

      Port override: add HERMES_WORKSPACE_PORT=<port> to hermes-workspace.env and
      restart the service. Octavo Deck shows the effective port.
    EOS
  end

  test do
    require "json"
    require "net/http"
    require "socket"

    assert_predicate libexec/"hermes-workspace-serve", :executable?
    assert_predicate libexec/"server.mjs", :file?
    assert_path_exists libexec/"dist/server/server.js"

    registry = JSON.parse((share/"octavo-deck/hermes-workspace.json").read)
    assert_equal "hermes-workspace", registry["id"]
    assert_equal 3_000, registry["port"]
    assert_equal "HERMES_WORKSPACE_PORT", registry["port_env"]

    port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
    env = { "HOST" => "127.0.0.1", "PORT" => port.to_s, "NODE_ENV" => "production" }
    node = formula_opt_bin("node")/"node"
    io = IO.popen(env, [node, libexec/"server.mjs"], chdir: libexec, err: File::NULL)
    begin
      response = nil
      60.times do
        response = Net::HTTP.get_response(URI("http://127.0.0.1:#{port}/"))
        break
      rescue SystemCallError
        sleep 0.5
      end
      assert_equal "200", response.code
    ensure
      Process.kill("TERM", io.pid)
      Process.wait(io.pid)
    end
  end
end
