class OrcaServer < Formula
  desc "Headless Orca server for paired clients"
  homepage "https://github.com/stablyai/orca"
  url "https://github.com/stablyai/orca/releases/download/v1.4.324/orca-server-sha256sums.txt"
  sha256 "9682a7a2cead18550eb0115a82be6ef3aea59385993cbe914cbf53f2aeb0935a"
  license "MIT"

  livecheck do
    url "https://github.com/stablyai/orca/releases/latest"
    regex(/^v?(\d+(?:\.\d+)+)$/i)
    strategy :github_latest
  end

  depends_on :linux

  # The checksum manifest is the stable URL above. Resources support
  # architecture-specific URLs, so each machine fetches only its own payload.
  resource "server" do
    on_arm do
      url "https://github.com/stablyai/orca/releases/download/v1.4.324/orca-server-linux-arm64.tar.gz"
      sha256 "1f292632874505dbaf863fc8395f21e94fcfc67dd89647f8b32b12ef7e69c735"
    end

    on_intel do
      url "https://github.com/stablyai/orca/releases/download/v1.4.324/orca-server-linux-x64.tar.gz"
      sha256 "d7fd0b130f3731cd451f0a308643bd5bbc0cc6eb8107d7c18a18f0240bfec140"
    end
  end

  # Upstream normally picks 6768 but can fall back to a different port if it
  # is occupied. Pass it explicitly so the service and Deck always agree.
  DEFAULT_PORT = 6_768

  def install
    # The launcher resolves paths relative to the archive root. Keep the
    # bundled Node, orcad, helpers and VERSION together in their original tree.
    resource("server").stage { libexec.install Dir["*"] }
    bin.install_symlink libexec/"bin/orca-ide"

    (libexec/"orca-server-serve").write <<~SH
      #!/bin/sh
      exec "#{opt_bin}/orca-ide" serve --supervise --no-pairing \\
        --bind 127.0.0.1 --pairing-address 127.0.0.1 \\
        --port "${ORCA_SERVER_PORT:-#{DEFAULT_PORT}}"
    SH
    chmod 0755, libexec/"orca-server-serve"

    (share/"octavo-deck").mkpath
    (share/"octavo-deck/orca-server.json").write <<~JSON
      {
        "id": "orca-server",
        "title": "Orca Server",
        "description": "Headless Orca runtime for paired clients.",
        "glyph": "Or",
        "port": #{DEFAULT_PORT},
        "port_env": "ORCA_SERVER_PORT",
        "service": "orca-server",
        "health": "/",
        "auth": "none",
        "open": false,
        "logs": ["var/log/orca-server.log", "var/log/orca-server.err"]
      }
    JSON
  end

  service do
    run ["#{opt_libexec}/orca-server-serve"]
    run_type :immediate
    keep_alive true
    working_dir Dir.home
    environment_variables PATH: std_service_path_env
    log_path var/"log/orca-server.log"
    error_log_path var/"log/orca-server.err"
  end

  def caveats
    <<~EOS
      Manage the Orca Server service with:

        brew services start orca-server
        brew services stop orca-server
        brew services restart orca-server

      The runtime listens on 127.0.0.1:6768 and is registered with Octavo
      Deck (`brew services start octavo-deck`). It has no browser UI; connect
      with a paired Orca client via a local connection or an SSH tunnel.

      Create a pairing link as the user running the service:

        #{opt_bin}/orca-ide pair --address 127.0.0.1

      Treat the pairing link like a password. For a tunnel or reverse proxy,
      pass its reachable address to `orca-ide pair --address` instead.
      Orca recommends keeping connections on a private network.

      To change the port, add ORCA_SERVER_PORT=<port> to
      ~/.homebrew/services/orca-server.env and restart the service. The Deck
      shows the effective port. Do not run a desktop sharing the same Orca
      profile alongside this service.

      Agent CLIs and their credentials must be installed on this server.
      The supervised Linux x86-64 runtime can also be updated by paired
      clients, independently of the Homebrew version. `brew upgrade orca-server`
      updates the installed package; a newer client-updated runtime may remain
      active in Orca's data directory.
    EOS
  end

  test do
    require "English"
    require "json"
    require "socket"
    require "timeout"

    assert_predicate bin/"orca-ide", :executable?
    assert_predicate libexec/"orca-server-serve", :executable?
    assert_match version.to_s, shell_output("#{bin}/orca-ide --version")

    registry = JSON.parse((share/"octavo-deck/orca-server.json").read)
    assert_equal "orca-server", registry["id"]
    assert_equal 6_768, registry["port"]
    assert_equal "ORCA_SERVER_PORT", registry["port_env"]
    assert_equal false, registry["open"]

    port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
    profile = testpath/"profile"
    env = {
      "HOME"                => testpath.to_s,
      "ORCA_USER_DATA_PATH" => profile.to_s,
      "ORCA_SERVER_PORT"    => port.to_s,
      "PATH"                => "/usr/bin:/bin",
      "TMPDIR"              => testpath.to_s,
      "XDG_CONFIG_HOME"     => (testpath/"config").to_s,
      "XDG_DATA_HOME"       => (testpath/"data").to_s,
      "XDG_CACHE_HOME"      => (testpath/"cache").to_s,
    }
    server_log = testpath/"server.log"
    pid = spawn(env, libexec/"orca-server-serve", out: server_log.to_s, err: [:child, :out],
                pgroup: true, unsetenv_others: true)
    begin
      ready = false
      120.times do
        begin
          TCPSocket.open("127.0.0.1", port, &:close)
          ready = server_log.exist? && server_log.read.include?("Terminal daemon: live")
          break if ready
        rescue SystemCallError
          nil
        end
        sleep 0.5
      end
      flunk "Orca server did not start:\n#{server_log.read}" unless ready

      assert_match "Bound endpoint: ws://127.0.0.1:#{port}", server_log.read
      assert_match "Terminal daemon: live", server_log.read
      pairing = IO.popen(env, [bin/"orca-ide", "pair", "--address", "127.0.0.1", "--json"],
                         err: File::NULL, unsetenv_others: true, &:read)
      assert_predicate $CHILD_STATUS, :success?
      assert_match(%r{orca://pair\?}, pairing)
    ensure
      begin
        Process.kill("TERM", -pid)
      rescue Errno::ESRCH
        nil
      end
      begin
        Timeout.timeout(15) { Process.wait(pid) }
      rescue Timeout::Error
        Process.kill("KILL", -pid)
        Process.wait(pid)
      end
      # Orca intentionally keeps its terminal daemon alive after the server
      # exits. Stop only daemons whose command line names this test profile.
      Dir[profile/"daemon/*.pid"].each do |pid_file|
        daemon_pid = JSON.parse(File.read(pid_file))["pid"]
        next if !daemon_pid.is_a?(Integer) || daemon_pid <= 1

        cmdline = File.binread("/proc/#{daemon_pid}/cmdline")
        Process.kill("TERM", daemon_pid) if cmdline.include?(profile.to_s)
      rescue Errno::ENOENT, Errno::ESRCH, JSON::ParserError
        nil
      end
    end
  end
end
