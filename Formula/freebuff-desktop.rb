class FreebuffDesktop < Formula
  desc "Free AI coding agent desktop app"
  homepage "https://freebuff.com"
  url "https://github.com/CodebuffAI/codebuff-community/releases/download/freebuff-desktop-v0.0.211/Freebuff-0.0.211-linux-amd64.deb"
  # Homebrew mis-detects this filename's version as `64` (from `amd64`), so
  # the version is stated explicitly, unlike kilo-desktop's
  # `kilo-desktop_1.0.1_amd64.deb` asset name, which parses correctly.
  version "0.0.211"
  sha256 "3567965d91bcf2a0160cfac603a0c07197316200b11d89f4f569dcaeb8d26f59"
  # The upstream .deb declares `License: unknown`; the desktop binary is
  # proprietary, so there is no SPDX identifier to represent it.
  license :cannot_represent

  # Freebuff Desktop releases are GitHub prereleases (`freebuff-desktop-v*`
  # tags in CodebuffAI/codebuff-community), so the GitHub livecheck
  # strategies, which skip prereleases, never see a new version. The
  # website's download endpoint redirects to the current release asset
  # instead; match the version out of the asset filename in the redirect
  # response headers (the final signed URL's headers carry a
  # `Freebuff-<version>-linux-amd64.deb` content disposition).
  livecheck do
    url "https://freebuff.com/api/desktop/download/linux"
    regex(/Freebuff-(\d+(?:\.\d+)+)-linux-amd64\.deb/i)
    strategy :header_match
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
      odie "The Freebuff Desktop .deb has no data archive" if data_tar.nil?
      system "tar", "-xf", data_tar
    end

    libexec.install Dir["opt/Freebuff/*"]

    # Homebrew cannot install Electron's chrome-sandbox with root ownership
    # (the upstream `postinst` chmods it 4755), so the launcher disables
    # the setuid sandbox.
    (bin/"freebuff-desktop").write <<~SH
      #!/usr/bin/env bash
      exec "#{opt_libexec}/freebuff" --no-sandbox "$@"
    SH
    chmod 0755, bin/"freebuff-desktop"

    (share/"icons/hicolor/512x512/apps").install \
      "usr/share/icons/hicolor/512x512/apps/freebuff.png" => "freebuff-desktop.png"

    (share/"applications").mkpath
    (share/"applications/freebuff-desktop.desktop").write <<~EOS
      [Desktop Entry]
      Type=Application
      Name=Freebuff
      Comment=Free AI coding agent desktop app
      Exec=#{opt_bin}/freebuff-desktop %U
      Icon=#{opt_prefix}/share/icons/hicolor/512x512/apps/freebuff-desktop.png
      Terminal=false
      Categories=Development;
      MimeType=x-scheme-handler/freebuff;
      StartupWMClass=Freebuff
    EOS
  end

  def caveats
    <<~EOS
      Launch Freebuff from the application menu or a terminal:

        freebuff-desktop

      The launcher passes --no-sandbox because Homebrew cannot install
      Electron's SUID sandbox helper with root ownership. The app also uses
      the host GTK 3, NSS, libnotify, X11, AT-SPI, libsecret and xdg-utils
      libraries (the upstream .deb's `Depends:`), which a normal desktop
      Linux installation already provides.

      To show Freebuff in your application menu, link the desktop entry
      Homebrew installed under the prefix into your applications directory
      (some desktop environments do not scan the prefix):

        mkdir -p ~/.local/share/applications
        ln -sf #{opt_prefix}/share/applications/freebuff-desktop.desktop \
          ~/.local/share/applications/freebuff-desktop.desktop

      If the `freebuff://` handler is not recognised immediately, refresh
      the desktop database with:

        update-desktop-database ~/.local/share/applications

      Remove the link by hand after `brew uninstall`:

        rm -f ~/.local/share/applications/freebuff-desktop.desktop
    EOS
  end

  test do
    assert_predicate bin/"freebuff-desktop", :executable?
    assert_match "--no-sandbox", (bin/"freebuff-desktop").read
    assert_predicate libexec/"freebuff", :executable?
    assert_predicate libexec/"resources/app.asar", :file?
    assert_path_exists share/"applications/freebuff-desktop.desktop"
  end
end
