class HermesWebuiDesktop < Formula
  desc "Desktop window for the Hermes WebUI (renamed)"
  homepage "https://github.com/nesquena/hermes-webui"
  url "https://github.com/nesquena/hermes-webui/archive/refs/tags/v0.52.796.tar.gz"
  sha256 "55443feb5d1dbac0e4ef961c2d80521af887d25bbb3e8e3e3de6907edc719340"
  license "MIT"
  revision 1

  deprecate! date:                "2026-12-12",
             because:             "has been renamed to `hermes-webui`",
             replacement_formula: "hermes-webui"

  depends_on "hermes-webui"

  def install
    # Deprecated shim: the Pake desktop builds in this tap were replaced by
    # per-app brew services registered with Octavo Deck. Installing this
    # shim pulls in the replacement formula so `brew upgrade` keeps working;
    # uninstall the shim afterwards (the replacement stays installed).
    (libexec/"REPLACED").write <<~EOS
      hermes-webui-desktop has been renamed to hermes-webui (a brew service in this tap).
      Start it with `brew services start hermes-webui` and open it from
      Octavo Deck (`brew services start octavo-deck`).
    EOS
  end

  def caveats
    <<~EOS
      hermes-webui-desktop is deprecated: it has been renamed to `hermes-webui`, a brew
      service registered with Octavo Deck. There is no desktop window
      anymore; the app runs as a background service instead.

        brew services start hermes-webui
        brew services start octavo-deck

      This shim installed `hermes-webui` as a dependency. Remove the shim
      (the service formula stays installed):

        brew uninstall hermes-webui-desktop
    EOS
  end

  test do
    assert_path_exists libexec/"REPLACED"
  end
end
