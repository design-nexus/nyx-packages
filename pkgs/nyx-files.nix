# File manager (MIT): a Qt Quick app over a Rust backend process, with its document reader,
# preview renderer and RAR reader in libexec/nyx-files, the FileChooser portal and the
# org.freedesktop.FileManager1 D-Bus service. The RAR reader is RarLab's UnRAR code
# (crates/nyx-files-rar/LICENSE: free to use and redistribute), as legacy Files shipped it.
{
  lib,
  stdenv,
  nyx,
  src,
  cmake,
  ninja,
  pkg-config,
  qt6,
  kdePackages,
  glib,
  bubblewrap,
  poppler-utils,
  fontconfig,
  xdg-utils,
}:
stdenv.mkDerivation {
  pname = "nyx-files";
  version = nyx.version "0.1.0" src;
  inherit src;

  cargoDeps = nyx.rustPlatform.importCargoLock (nyx.cargoLock src);

  nativeBuildInputs = [
    nyx.rustPlatform.cargoSetupHook
    nyx.rustToolchain
    cmake
    ninja
    pkg-config
    qt6.wrapQtAppsHook
    # lrelease for the plural forms.
    qt6.qttools
  ];
  buildInputs = [
    qt6.qtbase
    qt6.qtdeclarative
    qt6.qtmultimedia
    qt6.qtsvg
    qt6.qtwayland
    qt6.qtimageformats
    kdePackages.syntax-highlighting
    # Network locations go through GIO and gvfs.
    glib
  ];

  # The app is app/CMakeLists.txt; cargo builds the helpers it installs.
  cmakeDir = "../app";
  cmakeFlags = [
    "-DNYX_FILES_BUILD_TESTS=OFF"
    "-DNYX_FILES_COMMIT=${src.shortRev or "dirty"}"
  ];
  postPatch = ''
    substituteInPlace app/src/main.cpp \
      --replace-fail 'QGuiApplication::setDesktopFileName(QStringLiteral("nyx-files"));' \
                     'QGuiApplication::setDesktopFileName(QStringLiteral("io.github.design_nexus.nyx.Files"));'
  '';

  # Its Cargo.toml asks for Rust 1.100; it builds with the Nyx toolchain (1.99.1) as it is.
  preConfigure = ''
    cargo build --release --offline --ignore-rust-version \
      -p nyx-files-backend -p nyx-files-docs -p nyx-files-rar
    cmakeFlagsArray+=("-DNYX_FILES_HELPERS_DIR=$PWD/target/release")
  '';

  postInstall = ''
    cmake --install . --component rar
    # Align desktop ID, icon and WM class with the rest of the Nyx desktop (nyx-icons + dock.toml).
    mv $out/share/applications/nyx-files.desktop \
      $out/share/applications/io.github.design_nexus.nyx.Files.desktop
    substituteInPlace $out/share/applications/io.github.design_nexus.nyx.Files.desktop \
      --replace-fail 'Icon=nyx-files' 'Icon=io.github.design_nexus.nyx.Files' \
      --replace-fail 'StartupWMClass=nyx-files' 'StartupWMClass=io.github.design_nexus.nyx.Files'
    rm -f $out/share/icons/hicolor/scalable/apps/nyx-files.svg
    # NyxOS ships Files as its file manager: "Show in folder" starts it.
    install -Dm644 $src/packaging/dbus/org.freedesktop.FileManager1.service \
      $out/share/dbus-1/services/io.github.design_nexus.nyx.Files.FileManager1.service
    substituteInPlace $out/share/dbus-1/services/io.github.design_nexus.nyx.Files.FileManager1.service \
      --replace-fail 'Exec=/usr/bin/nyx-files' "Exec=$out/bin/nyx-files"
  '';

  # Previews are read in bubblewrap (PDFs by pdftoppm); fc-list finds fonts for diagrams;
  # Settings › Integrations sets the folder handler with xdg-mime.
  qtWrapperArgs = [
    "--prefix PATH : ${
      lib.makeBinPath [
        bubblewrap
        poppler-utils
        fontconfig
        xdg-utils
      ]
    }"
  ];

  # qttools is only lrelease: its plugins and QML stay out of the wrapper (and the closure).
  preFixup = ''
    kept=()
    for ((i = 0; i < ''${#qtWrapperArgs[@]}; i++)); do
      if [[ ''${qtWrapperArgs[i]} == --prefix && ''${qtWrapperArgs[i + 3]-} == ${qt6.qttools}/* ]]; then
        i=$((i + 3))
        continue
      fi
      kept+=("''${qtWrapperArgs[i]}")
    done
    qtWrapperArgs=("''${kept[@]}")
  '';

  # The repository's CI runs its Rust and Qt tests (and the RPM build) on every push.
  doCheck = false;

  meta = {
    description = "File manager for the Nyx desktop";
    homepage = "https://github.com/design-nexus/nyx-files";
    license = lib.licenses.mit;
    mainProgram = "nyx-files";
    platforms = [ "x86_64-linux" ];
  };
}
