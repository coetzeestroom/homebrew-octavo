# Installing a `.deb` file with a Homebrew formula

This tap repackages upstream amd64 `.deb` desktop apps without compiling them: `Formula/kilo-desktop.rb`, `Formula/freebuff-desktop.rb`, and `Formula/orca-ide-desktop.rb`. They are Electron apps; runtime GUI libraries (GTK 3, NSS, libnotify, AT-SPI, libsecret, xdg-utils, etc.) come from the `.deb`'s `Depends:` and are **host prerequisites, not Homebrew dependencies**. There are no bottles; dedicated test workflows run style, audit, livecheck, `brew install --build-from-source`, and `brew test` on `ubuntu-24.04`.

## Formula skeleton

```ruby
class OrcaIdeDesktop < Formula
  desc "Orca IDE for parallel agentic development"
  homepage "https://github.com/stablyai/orca"
  url "https://github.com/stablyai/orca/releases/download/v1.4.324/orca-ide_1.4.324_amd64.deb"
  sha256 "fe50e3a0381c1d9701e020fcf8b25815d316e99f06bf09d86bc75abd9c54015f"
  license "MIT"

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

  test do
    assert_predicate bin/"orca-ide-desktop", :executable?
    assert_match "--no-sandbox", (bin/"orca-ide-desktop").read
    assert_predicate libexec/"orca-ide", :executable?
    assert_predicate libexec/"resources/app.asar", :file?
    assert_path_exists share/"icons/hicolor/512x512/apps/orca-ide-desktop.png"
    assert_path_exists share/"applications/orca-ide-desktop.desktop"
  end
end
```

## Key rules and gotchas

- **Unpacking:** `binutils` supplies `ar`, `xz` supplies `tar` support for `data.tar.xz`. Inspect a `.deb` first with `ar x <file>` then `tar -tJf data.tar.*`; also read `control` (for `Depends:` and license) and `postinst` (for what dpkg would do). Payloads used here: `usr/lib/kilo-desktop/*`, `opt/Freebuff/*`, `opt/Orca/*`.
- **Checksum:** pin the SHA-256 of the exact `.deb`. For GitHub releases, `gh api repos/<owner>/<repo>/releases/latest` gives `.assets[].digest` (`sha256:...`), which can also validate the checksum a bump workflow computes.
- **`--no-sandbox` is required:** Homebrew cannot install Electron's `chrome-sandbox` with root ownership/setuid (upstream `postinst` chmods it `4755`; the tarred file is `0755`). Without `--no-sandbox`, launching fails on systems restricting unprivileged user namespaces.
- **Desktop entries:** install the icon under `share/icons/hicolor/<size>/apps/` (or `share/icons/hicolor/1024x1024/apps` from `usr/share/pixmaps/`), write an absolute-path `.desktop` file into `share/applications/` with `Exec=#{opt_bin}/<formula> %U` and `Icon=#{opt_prefix}/share/icons/...`, and preserve upstream `Name`, `StartupWMClass` and `MimeType` fields.
- **No `post_install_steps` for user home links:** Homebrew 7 runs them with a temporary `HOME` and the sandbox denies writes to the real home. Keep the keg/prefix `share` entry and document adding `$(brew --prefix)/share` to `$XDG_DATA_DIRS` or hand-linking into `~/.local/share/applications` (plus `update-desktop-database` for URI handlers) in `caveats`. KDE may need `kbuildsycoca6 --noincremental`.
- **No `bin` collisions:** launcher names must not clash with other formulae — `orca-server` owns `bin/orca-ide`, so the desktop formula uses `bin/orca-ide-desktop` and does not link the `.deb`'s bundled `resources/bin/orca-ide` CLI.
- **Version parsing:** the version is derived from the URL filename. `kilo-desktop_{version}_amd64.deb` and `orca-ide_{version}_amd64.deb` parse correctly — omit the `version` stanza (`brew audit` rejects redundancy) and bump with `brew bump-formula-pr --write-only --url=... --no-audit` (no `--version`). `Freebuff-{version}-linux-amd64.deb` makes Homebrew parse `64`, so it keeps an explicit `version` stanza and passes `--version` when bumping.
- **Livecheck / bump:** dedicated workflows read the release API (Kilo-Org rejects authenticated GitHub API calls from GitHub-hosted runners, so strip `GH_TOKEN` there), select the amd64 `.deb` asset, verify `draft`/`prerelease` and asset digest, call `brew bump-formula-pr --write-only`, and open a PR only after the recomputed SHA-256 matches the release digest.
- **Tests:** check installed files only — `--version` launches the Electron app.
