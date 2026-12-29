class OrcaIdeDesktop < Formula
  desc "Orca IDE for parallel agentic development"
  homepage "https://github.com/stablyai/orca"
  url "https://github.com/stablyai/orca/releases/download/v1.4.327/orca-ide_1.4.327_amd64.deb"
  sha256 "9e3226c6688f91e1f41ca586917ae042244069f24495fb076164b45f16085ab9"
  license "MIT"

  # Orca publishes stable v<version> releases with `orca-ide_<version>_amd64.deb`
  # assets. The version parses from that URL, so no `version` stanza is needed.
  livecheck do
    url "https://github.com/stablyai/orca/releases/latest"
    regex(/^v?(\d+(?:\.\d+)+)$/i)
    strategy :github_latest
  end

  depends_on "binutils" => :build
  depends_on "xz" => :build
  depends_on arch: :x86_64
  depends_on :linux

  def install
    # A .deb is an ar archive containing control.tar.* and data.tar.*.
    cd buildpath do
      system "ar", "x", cached_download
      data_tar = Dir["data.tar.*"].first
      odie "The Orca IDE .deb has no data archive" if data_tar.nil?
      system "tar", "-xf", data_tar
    end

    libexec.install Dir["opt/Orca/*"]

    # Homebrew cannot install Electron's chrome-sandbox with root ownership,
    # so the launcher disables the setuid sandbox.
    (bin/"orca-ide-desktop").write <<~SH
      #!/usr/bin/env bash
      exec "#{opt_libexec}/orca-ide" --no-sandbox "$@"
    SH
    chmod 0755, bin/"orca-ide-desktop"

    (share/"icons/hicolor/512x512/apps").install \
      "usr/share/icons/hicolor/512x512/apps/orca-ide.png" => "orca-ide-desktop.png"

    (share/"applications").mkpath
    (share/"applications/orca-ide-desktop.desktop").write <<~EOS
      [Desktop Entry]
      Type=Application
      Name=Orca
      Comment=Next-gen IDE for parallel agentic development
      Exec=#{opt_bin}/orca-ide-desktop %U
      Icon=#{opt_prefix}/share/icons/hicolor/512x512/apps/orca-ide-desktop.png
      Terminal=false
      Categories=Development;IDE;
      MimeType=x-scheme-handler/orca;
      StartupWMClass=orca-ide
    EOS
  end

  def caveats
    <<~EOS
      Launch Orca IDE from the application menu or a terminal:

        orca-ide-desktop

      The launcher passes --no-sandbox because Homebrew cannot install
      Electron's SUID sandbox helper with root ownership. The app also uses
      the host GTK 3, NSS, libnotify, X11, AT-SPI, libsecret and xdg-utils
      libraries (the upstream .deb's `Depends:`), which a normal desktop
      Linux installation already provides.

      To show Orca in your application menu, add the Homebrew prefix to
      $XDG_DATA_DIRS for your graphical session and restart it (this covers
      every Homebrew desktop app), or link the desktop entry by hand:

        mkdir -p "${XDG_DATA_HOME:-$HOME/.local/share}/applications"
        ln -sf #{opt_prefix}/share/applications/orca-ide-desktop.desktop \\
          "${XDG_DATA_HOME:-$HOME/.local/share}/applications/orca-ide-desktop.desktop"

      If the `orca://` handler is not recognised immediately, refresh the
      desktop database with:

        update-desktop-database "${XDG_DATA_HOME:-$HOME/.local/share}/applications"

      Remove the link by hand after `brew uninstall`:

        rm -f "${XDG_DATA_HOME:-$HOME/.local/share}/applications/orca-ide-desktop.desktop"

      This formula repackages the desktop .deb only and does not install a
      `bin/orca-ide` CLI (that name belongs to `orca-server`). To run a
      headless Orca runtime for paired clients, install `orca-server`.
    EOS
  end

  test do
    assert_predicate bin/"orca-ide-desktop", :executable?
    assert_match "--no-sandbox", (bin/"orca-ide-desktop").read
    assert_predicate libexec/"orca-ide", :executable?
    assert_predicate libexec/"resources/app.asar", :file?
    assert_path_exists share/"icons/hicolor/512x512/apps/orca-ide-desktop.png"
    assert_path_exists share/"applications/orca-ide-desktop.desktop"
    assert_match "#{opt_bin}/orca-ide-desktop", (share/"applications/orca-ide-desktop.desktop").read
  end
end
