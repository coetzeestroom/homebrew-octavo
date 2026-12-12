class DeepseekHarnessDesktop < Formula
  desc "Desktop app for the DeepSeek Harness (dsh) agent web UI (renamed)"
  homepage "https://github.com/deepseek-ai/deepseek-harness"
  url "https://registry.npmjs.org/@deepseek-ai/dsh/-/dsh-0.2.2-rc.1.tgz"
  sha256 "ad21968aed0337a326b853507a23b30eacbbec4d67ab07f3b6fde69b75b19cd6"
  license "MIT"
  revision 1

  deprecate! date:                "2026-12-12",
             because:             "has been renamed to `deepseek-harness`",
             replacement_formula: "deepseek-harness"

  depends_on "deepseek-harness"

  def install
    # Deprecated shim: the Pake desktop builds in this tap were replaced by
    # per-app brew services registered with Octavo Deck. Installing this
    # shim pulls in the replacement formula so `brew upgrade` keeps working;
    # uninstall the shim afterwards (the replacement stays installed).
    (libexec/"REPLACED").write <<~EOS
      deepseek-harness-desktop has been renamed to deepseek-harness (a brew service in this tap).
      Start it with `brew services start deepseek-harness` and open it from
      Octavo Deck (`brew services start octavo-deck`).
    EOS
  end

  def caveats
    <<~EOS
      deepseek-harness-desktop is deprecated: it has been renamed to `deepseek-harness`, a brew
      service registered with Octavo Deck. There is no desktop window
      anymore; the app runs as a background service instead.

        brew services start deepseek-harness
        brew services start octavo-deck

      This shim installed `deepseek-harness` as a dependency. Remove the shim
      (the service formula stays installed):

        brew uninstall deepseek-harness-desktop
    EOS
  end

  test do
    assert_path_exists libexec/"REPLACED"
  end
end
