class CcrDesktop < Formula
  desc "Desktop app for the Claude Code Router (ccr) web UI (renamed)"
  homepage "https://github.com/musistudio/claude-code-router"
  url "https://github.com/musistudio/claude-code-router/archive/refs/tags/v3.1.6.tar.gz"
  sha256 "ddfc7b235aaa7a6d48c2d1183ae14d1c4f91f264974d3f3498fc7d2265e9cb59"
  license "MIT"

  deprecate! date:                "2026-12-12",
             because:             "has been renamed to `ccr-service`",
             replacement_formula: "ccr-service"

  depends_on "ccr-service"

  def install
    # Deprecated shim: the Pake desktop builds in this tap were replaced by
    # per-app brew services registered with Octavo Deck. Installing this
    # shim pulls in the replacement formula so `brew upgrade` keeps working;
    # uninstall the shim afterwards (the replacement stays installed).
    (libexec/"REPLACED").write <<~EOS
      ccr-desktop has been renamed to ccr-service (a brew service in this tap).
      Start it with `brew services start ccr-service` and open it from
      Octavo Deck (`brew services start octavo-deck`).
    EOS
  end

  def caveats
    <<~EOS
      ccr-desktop is deprecated: it has been renamed to `ccr-service`, a brew
      service registered with Octavo Deck. There is no desktop window
      anymore; the app runs as a background service instead.

        brew services start ccr-service
        brew services start octavo-deck

      This shim installed `ccr-service` as a dependency. Remove the shim
      (the service formula stays installed):

        brew uninstall ccr-desktop
    EOS
  end

  test do
    assert_path_exists libexec/"REPLACED"
  end
end
