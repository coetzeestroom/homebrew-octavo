class AoeDesktop < Formula
  desc "Desktop app for the Agent of Empires web UI (renamed)"
  homepage "https://github.com/agent-of-empires/agent-of-empires"
  url "https://github.com/agent-of-empires/agent-of-empires/archive/refs/tags/v1.28.0.tar.gz"
  sha256 "b75085d3ca9837b06555b9ff2cb16a1e8c2eed0cd786a86fac67ae1cde8ae769"
  license "MIT"
  revision 1

  deprecate! date:                "2026-12-12",
             because:             "has been renamed to `aoe-dashboard`",
             replacement_formula: "aoe-dashboard"

  depends_on "aoe-dashboard"

  def install
    # Deprecated shim: the Pake desktop builds in this tap were replaced by
    # per-app brew services registered with Octavo Deck. Installing this
    # shim pulls in the replacement formula so `brew upgrade` keeps working;
    # uninstall the shim afterwards (the replacement stays installed).
    (libexec/"REPLACED").write <<~EOS
      aoe-desktop has been renamed to aoe-dashboard (a brew service in this tap).
      Start it with `brew services start aoe-dashboard` and open it from
      Octavo Deck (`brew services start octavo-deck`).
    EOS
  end

  def caveats
    <<~EOS
      aoe-desktop is deprecated: it has been renamed to `aoe-dashboard`, a brew
      service registered with Octavo Deck. There is no desktop window
      anymore; the app runs as a background service instead.

        brew services start aoe-dashboard
        brew services start octavo-deck

      This shim installed `aoe-dashboard` as a dependency. Remove the shim
      (the service formula stays installed):

        brew uninstall aoe-desktop
    EOS
  end

  test do
    assert_path_exists libexec/"REPLACED"
  end
end
