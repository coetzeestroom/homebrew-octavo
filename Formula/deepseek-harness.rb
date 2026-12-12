class DeepseekHarness < Formula
  desc "Web UI service for the DeepSeek Harness agent (dsh)"
  homepage "https://github.com/deepseek-ai/deepseek-harness"
  url "https://registry.npmjs.org/@deepseek-ai/dsh/-/dsh-0.2.2-rc.1.tgz"
  sha256 "ad21968aed0337a326b853507a23b30eacbbec4d67ab07f3b6fde69b75b19cd6"
  license "MIT"

  livecheck do
    url "https://registry.npmjs.org/@deepseek-ai/dsh/latest"
    strategy :json do |json|
      json["version"]
    end
  end

  depends_on "node"

  # `dsh web` with no --port listens on 3080 (verified against 0.2.2-rc.1).
  # Override with DSH_WEB_PORT in deepseek-harness.env; the serve wrapper passes it
  # through as --port. Octavo Deck resolves the same variable for its card.
  DEFAULT_PORT = 3_080

  def install
    # `dsh` resolves the bundles named in its profile from this tree; the
    # profile itself is created in $DSH_HOME on first launch.
    system "npm", "install", *std_npm_args
    bin.install_symlink libexec/"bin/dsh"

    # Trim non-runtime files from the npm tree to keep the installed payload
    # small: TypeScript declarations, source maps and per-package docs are
    # not needed at run time. LICENSE files are intentionally kept.
    system "find", (libexec/"lib/node_modules").to_s, "-type", "f",
           "(", "-name", "*.map", "-o", "-name", "*.d.ts",
           "-o", "-name", "README.md", "-o", "-name", "CHANGELOG.md", ")",
           "-delete"

    # Service entry point: foreground web UI, never auto-open a browser.
    (libexec/"deepseek-harness-serve").write <<~SH
      #!/usr/bin/env bash
      set -euo pipefail
      exec "#{opt_bin}/dsh" web --no-open --port "${DSH_WEB_PORT:-3080}"
    SH
    chmod 0755, libexec/"deepseek-harness-serve"

    # Register with Octavo Deck. `dsh web` mints a per-process ?token= and
    # plain / returns 401, so the card goes through the Deck's /go/<id>
    # redirect, which extracts the freshest token URL from the service log.
    (share/"octavo-deck").mkpath
    (share/"octavo-deck/deepseek-harness.json").write <<~JSON
      {
        "id": "deepseek-harness",
        "title": "DeepSeek Harness",
        "description": "dsh web UI (token redirect via Octavo Deck).",
        "glyph": "Ds",
        "port": #{DEFAULT_PORT},
        "port_env": "DSH_WEB_PORT",
        "path": "/",
        "service": "deepseek-harness",
        "health": "/",
        "auth": "dsh-token-log",
        "logs": ["var/log/deepseek-harness.log", "var/log/deepseek-harness.err"]
      }
    JSON
  end

  service do
    run ["#{opt_libexec}/deepseek-harness-serve"]
    run_type :immediate
    keep_alive true
    working_dir Dir.home
    environment_variables PATH: "#{formula_opt_bin("node")}:#{std_service_path_env}"
    log_path var/"log/deepseek-harness.log"
    error_log_path var/"log/deepseek-harness.err"
  end

  def caveats
    <<~EOS
      Manage the DeepSeek Harness service with:

        brew services start deepseek-harness
        brew services stop deepseek-harness
        brew services restart deepseek-harness

      `dsh web` prints a fresh ?token= URL on every start and plain / on
      http://127.0.0.1:3080 returns 401 by design. Open the app through
      Octavo Deck (`brew services start octavo-deck`, then the DeepSeek
      Harness card), which redirects to the token URL from the service log,
      or grab it yourself:

        grep -o 'http://[^ ]*token=[^ ]*' "#{var}/log/deepseek-harness.log" | tail -1

      Port override: add DSH_WEB_PORT=<port> to
      ~/.homebrew/services/deepseek-harness.env and restart the service.
    EOS
  end

  test do
    require "json"

    assert_predicate bin/"dsh", :executable?
    assert_predicate libexec/"deepseek-harness-serve", :executable?
    assert_match "--no-open", (libexec/"deepseek-harness-serve").read

    registry = JSON.parse((share/"octavo-deck/deepseek-harness.json").read)
    assert_equal "deepseek-harness", registry["id"]
    assert_equal 3_080, registry["port"]
    assert_equal "DSH_WEB_PORT", registry["port_env"]
    assert_equal "dsh-token-log", registry["auth"]
  end
end
