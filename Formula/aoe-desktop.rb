class AoeDesktop < Formula
  desc "Desktop app for the Agent of Empires web UI"
  homepage "https://github.com/agent-of-empires/agent-of-empires"
  url "https://github.com/agent-of-empires/agent-of-empires/archive/refs/tags/v1.26.0.tar.gz"
  sha256 "561416b072a06c6ab907bbe04fb23d2f47fc1af1972bc30ac044ef945d6785b9"
  license "MIT"

  livecheck do
    url "https://github.com/agent-of-empires/agent-of-empires/releases/latest"
    strategy :github_latest
  end

  depends_on "pake" => :build
  depends_on "rust" => :build
  depends_on "aoe"
  depends_on :linux
  depends_on "node"

  RUST_MIN_VERSION = "1.77".freeze
  REAL_HOME = Dir.home.freeze
  WEB_PORT = 64760
  APP_NAME = "Agent of Empires".freeze

  def system_pkg_config
    @system_pkg_config ||= %w[/usr/bin/pkg-config /bin/pkg-config].find { |p| File.executable?(p) }
  end

  def install
    ENV["PKG_CONFIG"] = system_pkg_config
    ENV["PKG_CONFIG_PATH"] = ""
    odie "pkg-config not found." if system_pkg_config.nil?
    missing = %w[gtk+-3.0 javascriptcoregtk-4.1 libsoup-3.0 librsvg-2.0 openssl webkit2gtk-4.1].reject do |m|
      quiet_system(system_pkg_config, "--exists", m)
    end
    odie "Missing pkg-config modules: #{missing.join(", ")}" unless missing.empty?
    odie "Rust toolchain not found." if which("cargo").nil? || which("rustc").nil?

    ENV["CARGO_TARGET_DIR"] = (buildpath/"pake-target").to_s
    # Pake shells out to `rustc`/`cargo`. Rust is declared as a build dependency
    # (`depends_on "rust" => :build`), so `which("cargo")` resolves to Homebrew's
    # Rust bin dir — a real binary, not a rustup proxy, so it works under the
    # Linux sandbox. Keep pake's Cargo target out of the installed `pake` keg.
    ENV.prepend_path "PATH", which("cargo").dirname.to_s

    # Linker ordering: Homebrew's newer pango/libsecret/glib (installed as a
    # transitive dep of `aoe` -> vips -> imagemagick) mixes into the Tauri
    # binary. Homebrew's libpangoft2-1.0.so.0 (1.58) is picked up, but its
    # companion libpango-1.0 is not emitted on the link line, leaving symbols
    # like pango_font_description_get_features and g_variant_builder_init_static
    # unresolved. Resolve the whole GTK/pango/glib stack consistently from
    # Homebrew (all 1.58) by searching Homebrew's pkgconfig first; webkit2gtk-4.1
    # is only in the system path, so both are searched. Explicitly link the
    # companion libraries with --no-as-needed so Ubuntu's default --as-needed
    # doesn't drop them.
    ENV["PKG_CONFIG_LIBDIR"] = "#{HOMEBREW_PREFIX}/lib/pkgconfig:" \
                               "/usr/lib/x86_64-linux-gnu/pkgconfig:" \
                               "/usr/lib/pkgconfig:/usr/share/pkgconfig"
    ENV["LIBRARY_PATH"] = "#{HOMEBREW_PREFIX}/lib:/usr/lib/x86_64-linux-gnu:/usr/lib:/lib"
    ENV["RUSTFLAGS"] = "-C link-arg=-Wl,--no-as-needed " \
                       "-C link-arg=-lpango-1.0 " \
                       "-C link-arg=-lgobject-2.0 " \
                       "-C link-arg=-lglib-2.0 " \
                       "-C link-arg=-lsecret-1 " \
                       "-C link-arg=-Wl,--as-needed"

    system "pake", "http://127.0.0.1:#{WEB_PORT}/",
           "--name", APP_NAME,
           "--identifier", "com.aoe.desktop",
           "--width", "1280", "--height", "800",
           "--multi-window", "--no-restore-last-url", "--no-bundle"

    pake_binary = Pathname.glob(buildpath/"*-binary").first
    odie "Pake did not produce a standalone binary" if pake_binary.nil?
    libexec.install pake_binary => "aoe-desktop-app"

    (bin/"aoe-desktop").write <<~SH
      #!/usr/bin/env bash
      set -euo pipefail
      export PATH="#{formula_opt_bin("node")}:${PATH}"

      APP_BIN="#{opt_libexec}/aoe-desktop-app"
      AOE_BIN="#{formula_opt_bin("aoe")}/aoe"

      lock_dir="${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}"
      exec 9>"${lock_dir}/aoe-desktop-${UID}.lock"
      if ! flock -n 9; then echo "Agent of Empires Desktop is already running." >&2; exit 1; fi

      "${AOE_BIN}" serve --host 127.0.0.1 --port #{WEB_PORT} --auth none >/tmp/aoe-desktop.log 2>&1 &
      aoe_pid=$!
      for _ in $(seq 1 100); do
        if (exec 3<>/dev/tcp/127.0.0.1/#{WEB_PORT}) 2>/dev/null; then break; fi
        sleep 0.2
      done

      "${APP_BIN}" "$@" &
      app_pid=$!
      wait "${app_pid}"
      kill "${aoe_pid}" 2>/dev/null || true
    SH
    chmod 0755, bin/"aoe-desktop"

    pkgshare.install "README.md" if File.exist?("README.md")

    (share/"applications").mkpath
    (share/"applications/aoe-desktop.desktop").write <<~EOS
      [Desktop Entry]
      Type=Application
      Name=Agent of Empires
      Comment=Agent of Empires web UI in an isolated desktop window
      Exec=#{opt_bin}/aoe-desktop %U
      Terminal=false
      Categories=Development;Network;
      StartupWMClass=aoe
    EOS
  end

  post_install_steps do
    mkdir_p ".local/share/applications", base: :home
    symlink "share/applications/aoe-desktop.desktop",
            ".local/share/applications/aoe-desktop.desktop",
            source_base: :prefix, target_base: :home, overwrite: true
  end

  def caveats
    <<~EOS
      Start the desktop app (starts aoe on port #{WEB_PORT}):

        aoe-desktop
    EOS
  end

  test do
    assert_predicate libexec/"aoe-desktop-app", :executable?
    assert_predicate bin/"aoe-desktop", :executable?
  end
end
