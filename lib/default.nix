# Shared build support for Nyx Rust workspaces.
{
  lib,
  rust-bin,
  makeRustPlatform,
  pkg-config,
  wrapGAppsHook4,
  gtk4,
  runtimeShell,
  coreutils,
  dbus,
  glib,
  json-glib,
  libxml2,
  callPackage,
  jq,
  inputs,
}:
let
  # Matches build-environment.json in the Nyx repositories.
  rustToolchain = rust-bin.stable."1.99.1".minimal;
in
rec {
  inherit rustToolchain;

  # The license the source's Cargo.toml declares (the workspace's or the package's), as
  # an SPDX id; a recipe's own meta.license wins (Passwords: GPL through bitwarden-crypto).
  cargoLicense =
    src: root:
    let
      toml = builtins.fromTOML (builtins.readFile "${src}/${root}Cargo.toml");
      id = toml.workspace.package.license or toml.package.license or null;
    in
    if id == null then
      throw "${toString src}: Cargo.toml declares no license"
    else
      lib.getLicenseFromSpdxId id;

  rustPlatform = makeRustPlatform {
    cargo = rustToolchain;
    rustc = rustToolchain;
  };

  # Newer libraries than nixpkgs 26.05 has, for the apps that need them.
  libical_4 = callPackage ../pkgs/libical_4.nix { };
  libshumate_1_7 = callPackage ../pkgs/libshumate_1_7.nix { };
  tdlib_1_8_70 = callPackage ../pkgs/tdlib_1_8_70.nix { };
  ntgcalls = callPackage ../pkgs/ntgcalls.nix { };
  sherpa-onnx_1_13_8 = callPackage ../pkgs/sherpa-onnx_1_13_8.nix { };
  pacman_7_1 = callPackage ../pkgs/pacman_7_1.nix { };

  # Libraries behind nyx-pim, which Contacts, Calendar and Reminders use.
  pimInputs = [
    glib
    json-glib
    libxml2
    libical_4
  ];

  # nyx-core's Evolution Data Server crates need EDS 3.62 (Arch); nixpkgs 26.05 has
  # 3.60, built against libical 3. Only the EDS migration uses them. See
  # docs/compatibility.md.
  blockedCoreCrates = [
    "nyx-eds"
    "nyx-pim-migrate"
    "nyx-edataserver-sys"
    "nyx-ecal-sys"
    "nyx-camel-sys"
  ];

  # Tests that talk to the session bus get a private one. The sandbox has neither
  # /etc/machine-id (so GLib can't autolaunch a bus) nor /etc/dbus-1/session.conf (the
  # default config of plain `dbus-run-session`, which some tests spawn themselves).
  privateBusPreCheck = ''
    mkdir -p "$TMPDIR/bin"
    cat > "$TMPDIR/bin/dbus-run-session" <<EOF
    #!${runtimeShell}
    exec ${dbus}/bin/dbus-run-session --dbus-daemon=${dbus}/bin/dbus-daemon \
      --config-file=${dbus}/share/dbus-1/session.conf "\$@"
    EOF
    chmod +x "$TMPDIR/bin/dbus-run-session"
    export PATH="$TMPDIR/bin:${dbus}/bin:$PATH"
    export DBUS_SESSION_BUS_ADDRESS=$(${dbus}/bin/dbus-daemon --fork --print-address \
      --config-file=${dbus}/share/dbus-1/session.conf)
  '';

  # "0.1.0-unstable-2026-11-02" from a source input's commit date.
  version =
    base: src:
    let
      d = src.lastModifiedDate;
    in
    "${base}-unstable-${builtins.substring 0 4 d}-${builtins.substring 4 2 d}-${builtins.substring 6 2 d}";

  # Nyx crates come from Git at revisions pinned in each Cargo.lock. Those revisions
  # are fixed, so fetching them at evaluation time is reproducible without hashes.
  # Git dependencies are fetched by hash (lib/git-hashes.json, from scripts/git-hashes),
  # never while evaluating: a store that has them builds without the network.
  cargoLock =
    src:
    let
      lockFile = "${src}/Cargo.lock";
      hashes = lib.importJSON ./git-hashes.json;
      git =
        lib.filter (p: lib.hasPrefix "git+" (p.source or ""))
          (builtins.fromTOML (builtins.readFile lockFile)).package;
    in
    {
      inherit lockFile;
      outputHashes = lib.listToAttrs (
        map (p: {
          name = "${p.name}-${p.version}";
          value =
            hashes.${p.source} or (throw "nyx-packages: no hash for ${p.source}; run scripts/git-hashes");
        }) git
      );
    };

  # The repositories' systemd user units and D-Bus activation files, pointed at the
  # package: they start programs from ~/.local/bin, @BINDIR@, @BIN@ or /usr/bin, and
  # activate through systemd with Exec=/usr/bin/false.
  installServices =
    { userUnits, dbusServices }:
    lib.optionalString (userUnits != [ ] || dbusServices != [ ]) ''
      for unit in ${lib.escapeShellArgs userUnits}; do
        install -Dm644 "$unit" -t $out/lib/systemd/user
      done
      for service in ${lib.escapeShellArgs dbusServices}; do
        install -Dm644 "$service" -t $out/share/dbus-1/services
      done
      for file in $out/lib/systemd/user/* $out/share/dbus-1/services/*; do
        [ -e "$file" ] || continue
        substituteInPlace "$file" \
          --replace-quiet '%h/.local/bin/' "$out/bin/" \
          --replace-quiet '@BINDIR@' "$out/bin" \
          --replace-quiet '@BIN@' "$out/bin" \
          --replace-quiet 'Exec=/usr/bin/false' 'Exec=${coreutils}/bin/false' \
          --replace-quiet 'Exec=/usr/bin/' "Exec=$out/bin/"
        if grep -qE '%h/\.local|/usr/' "$file"; then
          echo "$file still points outside the package" >&2
          exit 1
        fi
      done
    '';

  # What the apps' `actions` programs offer `nyx APP …`, Glimpse and Nyx Assistant
  # (nyx-actions' contract): each prints its manifest with --describe-actions, which goes
  # to share/nyx/actions/APP-ID.json, and an app D-Bus starts for a call (activation
  # "dbus", owning its own app ID) gets share/dbus-1/services/APP-ID.service running
  # the program with --gapplication-service, as the repositories' install.sh write them.
  installActions =
    actions:
    lib.optionalString (actions != [ ]) ''
      for program in ${lib.escapeShellArgs actions}; do
        manifest=$(mktemp)
        # The sandbox's home isn't writable; an app's start-up may want one.
        HOME=$TMPDIR XDG_CONFIG_HOME=$TMPDIR XDG_DATA_HOME=$TMPDIR XDG_STATE_HOME=$TMPDIR XDG_CACHE_HOME=$TMPDIR \
          $out/bin/$program --describe-actions > "$manifest"
        app=$(${jq}/bin/jq -er '.nyx.app' "$manifest")
        install -Dm644 "$manifest" $out/share/nyx/actions/$app.json
        if ${jq}/bin/jq -e '.nyx.activation == "dbus" and .nyx.bus_name == .nyx.app' "$manifest" >/dev/null; then
          mkdir -p $out/share/dbus-1/services
          printf '[D-BUS Service]\nName=%s\nExec=%s --gapplication-service\n' "$app" "$out/bin/$program" \
            > $out/share/dbus-1/services/$app.service
        fi
        rm -f "$manifest"
      done
    '';

  # A Rust workspace from a source input. Releases build in the "release" profile
  # the repositories ship (thin LTO), with line tables in a separate debug output. `userUnits` and `dbusServices` are
  # repository paths of service files to install (see installServices); `actions` names
  # programs whose action manifests to install (see installActions).
  buildWorkspace =
    {
      pname,
      src,
      baseVersion ? "0.1.0",
      userUnits ? [ ],
      dbusServices ? [ ],
      actions ? [ ],
      postInstall ? "",
      ...
    }@args:
    let
      # What starts with the session (unit name -> target), kept in the package too, for
      # an app in someone's Nix profile (the module's nyx-profile-units generator). One
      # file per package: a profile can't hold two packages with the same file.
      autostart = (args.passthru or { }).autostart or { };
      autostartFile = lib.optionalString (autostart != { }) ''
        mkdir -p $out/share/nyx/autostart.d
        printf '%s\n' ${
          lib.escapeShellArgs (lib.mapAttrsToList (unit: target: "${unit} ${target}") autostart)
        } > $out/share/nyx/autostart.d/${pname}
      '';
    in
    rustPlatform.buildRustPackage (
      {
        version = version baseVersion src;
        cargoLock = cargoLock src;
        checkType = "debug";
        # Line tables kept and moved into a separate `debug` output, so a crash's
        # backtrace (coredumpctl, nyx crash reports) names functions and lines. The
        # programs themselves stay as small; NyxOS installs the debug outputs
        # (environment.enableDebugInfo).
        separateDebugInfo = true;
        env = {
          CARGO_PROFILE_RELEASE_DEBUG = "line-tables-only";
          CARGO_PROFILE_RELEASE_STRIP = "none";
        }
        // (args.env or { });
        meta = {
          license = cargoLicense src (lib.optionalString (args ? cargoRoot) "${args.cargoRoot}/");
          platforms = [ "x86_64-linux" ];
        }
        // (args.meta or { });
        # Older pinned crates still name github.com/nyxos-project in nested
        # Cargo.toml files. Only rewrite when the design-nexus URL is already a
        # vendored source replacement (present in .cargo/config.toml); otherwise
        # leave nyxos-project alone so path-unified deps (e.g. nyx-config) keep working.
        postPatch = ''
          if [ -n "''${cargoDepsCopy:-}" ]; then
            cfg="$PWD/.cargo/config.toml"
            [ -f "$cfg" ] || cfg="$cargoDepsCopy/.cargo/config.toml"
            while IFS= read -r f; do
              [ -n "$f" ] || continue
              grep -q 'github.com/nyxos-project/' "$f" || continue
              # Collect nyxos-project git URLs in this manifest and rewrite only
              # those whose design-nexus twin is already vendored.
              changed=0
              while IFS= read -r url; do
                [ -n "$url" ] || continue
                twin="''${url/nyxos-project/design-nexus}"
                if [ -f "$cfg" ] && grep -Fq "$twin" "$cfg"; then
                  sed -i "s|$url|$twin|g" "$f"
                  changed=1
                fi
              done <<URLS
$(grep -oE 'https://github.com/nyxos-project/[^"]+' "$f" | sort -u)
URLS
              if [ "$changed" = 1 ]; then
                csum="$(dirname "$f")/.cargo-checksum.json"
                if [ -f "$csum" ]; then
                  sed -i -e 's/,"Cargo.toml":"[^"]*"//g' -e 's/"Cargo.toml":"[^"]*",//g' "$csum"
                fi
              fi
            done <<EOF
$(find "$cargoDepsCopy" -name Cargo.toml -print)
EOF
            # Symmetric fix for workspace Cargo.toml files whose Dec-1 ownership commit
            # switched URLs to design-nexus while Cargo.lock still vendors nyxos-project.
            while IFS= read -r f; do
              [ -n "$f" ] || continue
              grep -q 'github.com/design-nexus/' "$f" || continue
              while IFS= read -r url; do
                [ -n "$url" ] || continue
                twin="''${url/design-nexus/nyxos-project}"
                if [ -f "$cfg" ] && ! grep -Fq "$url" "$cfg" && grep -Fq "$twin" "$cfg"; then
                  sed -i "s|$url|$twin|g" "$f"
                fi
              done <<URLS
$(grep -oE 'https://github.com/design-nexus/[^"]+' "$f" | sort -u)
URLS
            done <<EOF
$(find . -path ./target -prune -o -name Cargo.toml -print)
EOF
          fi
        '' + (args.postPatch or "");
      }
      // removeAttrs args [
        "baseVersion"
        "meta"
        "env"
        "userUnits"
        "dbusServices"
        "actions"
        "postPatch"
      ]
      // {
        postInstall =
          postInstall
          + installServices { inherit userUnits dbusServices; }
          + installActions actions
          + autostartFile;
      }
    );

  # A GTK application. Installs the repository's io.github.design_nexus.nyx.* desktop
  # entries and scalable icons, and puts `runtimeInputs` on the programs' PATH.
  # `glimpsePlugin` installs the repository's Glimpse plugin (a plugin.toml whose exec is
  # "./BINARY") with its binary in share/PNAME/glimpse, where the install script puts it.
  buildApp =
    {
      runtimeInputs ? [ ],
      glimpsePlugin ? false,
      nativeBuildInputs ? [ ],
      buildInputs ? [ ],
      preFixup ? "",
      postInstall ? "",
      ...
    }@args:
    buildWorkspace (
      removeAttrs args [
        "runtimeInputs"
        "glimpsePlugin"
      ]
      // {
        nativeBuildInputs = [
          pkg-config
          wrapGAppsHook4
        ]
        ++ nativeBuildInputs;
        buildInputs = [ gtk4 ] ++ buildInputs;
        passthru = (args.passthru or { }) // lib.optionalAttrs glimpsePlugin { inherit glimpsePlugin; };
        preFixup =
          lib.optionalString (runtimeInputs != [ ]) ''
            gappsWrapperArgs+=(--prefix PATH : ${lib.makeBinPath runtimeInputs})
          ''
          + preFixup;
        # One install per file: some repositories carry the same icon in two places.
        postInstall = ''
          find . -path ./target -prune -o -name 'io.github.design_nexus.nyx.*.desktop' \
            -exec install -Dm644 -t $out/share/applications {} \;
          find . -path ./target -prune -o -name 'io.github.design_nexus.nyx.*.svg' \
            -exec install -Dm644 -t $out/share/icons/hicolor/scalable/apps {} \;
        ''
        + lib.optionalString glimpsePlugin ''
          manifest=$(find . -path ./target -prune -o -path '*glimpse/plugin.toml' -print | head -n 1)
          exe=$(sed -n 's|^exec = \["\./\([^"]*\)".*|\1|p' "$manifest")
          install -Dm644 "$manifest" $out/share/${args.pname}/glimpse/plugin.toml
          install -Dm755 $out/bin/$exe -t $out/share/${args.pname}/glimpse
        ''
        + postInstall;
      }
    );

  # A package as a development system builds it (nyx.fastBuilds): no tests and no
  # link-time optimization, a fraction of the release build's time. Packages that aren't
  # Rust builds are returned as they are.
  fast =
    package:
    if package ? cargoDeps then
      package.overrideAttrs (old: {
        doCheck = false;
        env = (old.env or { }) // {
          CARGO_PROFILE_RELEASE_LTO = "off";
          CARGO_PROFILE_RELEASE_CODEGEN_UNITS = "16";
        };
      })
    else
      package;

  # `cargo test --workspace`, as the repositories' own CI runs it.
  testWorkspace =
    args:
    buildWorkspace (
      {
        dontCargoBuild = true;
        dontCargoInstall = true;
        cargoTestFlags = [ "--workspace" ];
        installPhase = "touch $out";
      }
      // args
    );
}
