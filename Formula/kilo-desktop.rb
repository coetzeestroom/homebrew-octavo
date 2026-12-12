class KiloDesktop < Formula
  desc "AI coding agent and interactive data science desktop app"
  homepage "https://kilo.ai"
  url "https://github.com/Kilo-Org/kilo-desktop/releases/download/v1.0.2/kilo-desktop_1.0.2_amd64.deb"
  sha256 "667b63d1ca6c7eb4d44e459615694dacc4b50142390f9e71538c52bf97f215fe"
  # OCVSAL 1.0 is source-available but not an SPDX identifier.
  license :cannot_represent

  # Kilo's organization has an IP allow list that rejects authenticated GitHub
  # API requests from GitHub-hosted runners, so the API-based `:github_latest`
  # strategy always fails in CI ("your IP address is not permitted to access
  # this resource"). Scrape the public `releases/latest` page instead: it
  # redirects to the newest stable tag, because GitHub does not count the
  # frequent `-preview-` prereleases as "latest".
  livecheck do
    url "https://github.com/Kilo-Org/kilo-desktop/releases/latest"
    regex(%r{/kilo-desktop/releases/tag/v?(\d+(?:\.\d+)+)}i)
    strategy :page_match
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
      odie "The Kilo Desktop .deb has no data archive" if data_tar.nil?
      system "tar", "-xf", data_tar
    end

    libexec.install Dir["usr/lib/kilo-desktop/*"]

    # Homebrew cannot install Electron's chrome-sandbox with root ownership,
    # so the launcher disables the setuid sandbox.
    (bin/"kilo-desktop").write <<~SH
      #!/usr/bin/env bash
      exec "#{opt_libexec}/kilo-desktop" --no-sandbox "$@"
    SH
    chmod 0755, bin/"kilo-desktop"

    (share/"icons/hicolor/1024x1024/apps").install \
      "usr/share/pixmaps/kilo-desktop.png" => "kilo-desktop.png"

    (share/"applications").mkpath
    (share/"applications/kilo-desktop.desktop").write <<~EOS
      [Desktop Entry]
      Type=Application
      Name=Kilo
      Comment=AI coding agent and interactive data science desktop
      Exec=#{opt_bin}/kilo-desktop %U
      Icon=#{opt_prefix}/share/icons/hicolor/1024x1024/apps/kilo-desktop.png
      Terminal=false
      Categories=Development;
      MimeType=x-scheme-handler/kilo-desktop;
      StartupWMClass=Kilo
    EOS
  end

  def caveats
    <<~EOS
      Launch Kilo from the application menu or a terminal:

        kilo-desktop

      The launcher passes --no-sandbox because Homebrew cannot install
      Electron's SUID sandbox helper with root ownership. The app also uses
      the host GTK 3, NSS, libsecret, libnotify and AT-SPI libraries, which a
      normal desktop Linux installation already provides.

      The menu entry is installed at
      #{opt_prefix}/share/applications/kilo-desktop.desktop (linked into
      #{HOMEBREW_PREFIX}/share/applications), but Homebrew's sandboxed
      post-install cannot link it into your user applications directory,
      and desktop environments only scan $XDG_DATA_DIRS. Add the Homebrew
      prefix to $XDG_DATA_DIRS for your graphical session once (covers
      every Homebrew desktop app), then restart your session. On
      KDE/Plasma, put this in ~/.config/plasma-workspace/env/homebrew-xdg.sh
      (a graphical session may not source a shell profile):

        export XDG_DATA_DIRS="#{HOMEBREW_PREFIX}/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"

      Fish users, in ~/.config/fish/config.fish instead:

        set -q XDG_DATA_DIRS; or set XDG_DATA_DIRS /usr/local/share /usr/share
        set -gx XDG_DATA_DIRS "#{HOMEBREW_PREFIX}/share" $XDG_DATA_DIRS

      Or link just this app by hand, then refresh KDE's menu cache:

        apps_dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
        mkdir -p "$apps_dir"
        ln -s #{opt_prefix}/share/applications/kilo-desktop.desktop "$apps_dir/"
        kbuildsycoca6 --noincremental  # KDE/Plasma; ignore on other desktops

      Remove a hand-made link after `brew uninstall`:

        rm -f "${XDG_DATA_HOME:-$HOME/.local/share}/applications/kilo-desktop.desktop"
    EOS
  end

  test do
    assert_predicate bin/"kilo-desktop", :executable?
    assert_match "--no-sandbox", (bin/"kilo-desktop").read
    assert_predicate libexec/"kilo-desktop", :executable?
    assert_predicate libexec/"resources/app.asar", :file?
    assert_path_exists share/"applications/kilo-desktop.desktop"
  end
end
