class HermesWorkspaceDesktop < Formula
  desc "Desktop window for the Hermes Workspace (renamed)"
  homepage "https://github.com/outsourc-e/hermes-workspace"
  url "https://github.com/outsourc-e/hermes-workspace/archive/refs/tags/v2.3.0.tar.gz"
  sha256 "1b0f4478527af098b0cefe33c61ec7dee16e520a30ec195fa0919eba577ddbbc"
  license "MIT"
  revision 1

  deprecate! date:                "2026-12-12",
             because:             "has been renamed to `hermes-workspace`",
             replacement_formula: "hermes-workspace"

  depends_on "hermes-workspace"

  def install
    # Deprecated shim: the Pake desktop builds in this tap were replaced by
    # per-app brew services registered with Octavo Deck. Installing this
    # shim pulls in the replacement formula so `brew upgrade` keeps working;
    # uninstall the shim afterwards (the replacement stays installed).
    (libexec/"REPLACED").write <<~EOS
      hermes-workspace-desktop has been renamed to hermes-workspace (a brew service in this tap).
      Start it with `brew services start hermes-workspace` and open it from
      Octavo Deck (`brew services start octavo-deck`).
    EOS
  end

  def caveats
    <<~EOS
      hermes-workspace-desktop is deprecated: it has been renamed to `hermes-workspace`, a brew
      service registered with Octavo Deck. There is no desktop window
      anymore; the app runs as a background service instead.

        brew services start hermes-workspace
        brew services start octavo-deck

      This shim installed `hermes-workspace` as a dependency. Remove the shim
      (the service formula stays installed):

        brew uninstall hermes-workspace-desktop
    EOS
  end

  test do
    assert_path_exists libexec/"REPLACED"
  end
end
