class HerdrDesktop < Formula
  desc "Desktop app for the Herdr web UI (renamed)"
  homepage "https://github.com/alecuba16/herdr-webui"
  url "https://github.com/alecuba16/herdr-webui/releases/download/v0.7.60/herdr-webui-linux-x86_64.tar.gz"
  sha256 "2f1fb2eac137048c93e044a3025c6ca5a819cf6076e1b8101c15d98bd9bdc2ac"
  license "MIT"
  revision 1

  deprecate! date:                "2026-12-12",
             because:             "has been renamed to `herdr-service`",
             replacement_formula: "herdr-service"

  depends_on "herdr-service"

  def install
    # Deprecated shim: the Pake desktop builds in this tap were replaced by
    # per-app brew services registered with Octavo Deck. Installing this
    # shim pulls in the replacement formula so `brew upgrade` keeps working;
    # uninstall the shim afterwards (the replacement stays installed).
    (libexec/"REPLACED").write <<~EOS
      herdr-desktop has been renamed to herdr-service (a brew service in this tap).
      Start it with `brew services start herdr-service` and open it from
      Octavo Deck (`brew services start octavo-deck`).
    EOS
  end

  def caveats
    <<~EOS
      herdr-desktop is deprecated: it has been renamed to `herdr-service`, a brew
      service registered with Octavo Deck. There is no desktop window
      anymore; the app runs as a background service instead.

        brew services start herdr-service
        brew services start octavo-deck

      This shim installed `herdr-service` as a dependency. Remove the shim
      (the service formula stays installed):

        brew uninstall herdr-desktop
    EOS
  end

  test do
    assert_path_exists libexec/"REPLACED"
  end
end
