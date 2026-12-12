class OmnirouterDesktop < Formula
  desc "Desktop app for the OmniRouter web UI (renamed)"
  homepage "https://github.com/Godde3s/omnirouter"
  url "https://github.com/Godde3s/omnirouter/releases/download/v1.4.0/dist-omnirouter-linux-amd64.tar.gz"
  sha256 "883d2ea6e7a3d9069a4e08f6883814d1db29afb3901d9a7e12bd748349f4b488"
  license "MIT"
  revision 1

  deprecate! date:                "2026-12-12",
             because:             "has been renamed to `omnirouter`",
             replacement_formula: "omnirouter"

  depends_on "omnirouter"

  def install
    # Deprecated shim: the Pake desktop builds in this tap were replaced by
    # per-app brew services registered with Octavo Deck. Installing this
    # shim pulls in the replacement formula so `brew upgrade` keeps working;
    # uninstall the shim afterwards (the replacement stays installed).
    (libexec/"REPLACED").write <<~EOS
      omnirouter-desktop has been renamed to omnirouter (a brew service in this tap).
      Start it with `brew services start omnirouter` and open it from
      Octavo Deck (`brew services start octavo-deck`).
    EOS
  end

  def caveats
    <<~EOS
      omnirouter-desktop is deprecated: it has been renamed to `omnirouter`, a brew
      service registered with Octavo Deck. There is no desktop window
      anymore; the app runs as a background service instead.

        brew services start omnirouter
        brew services start octavo-deck

      This shim installed `omnirouter` as a dependency. Remove the shim
      (the service formula stays installed):

        brew uninstall omnirouter-desktop
    EOS
  end

  test do
    assert_path_exists libexec/"REPLACED"
  end
end
