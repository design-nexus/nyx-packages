# The shared libraries have no programs to ship; these run their test suites against
# the pinned sources so every app built on them starts from a tested revision.
{
  pkgs,
  nyx,
  inputs,
  packages,
}:
{
  # The CUDA worker NVIDIA systems use (unfree, so no package here builds it): it builds
  # against nixpkgs' CUDA, every library it needs resolves, and it starts far enough to
  # print its version (libcuda comes from the driver, which a build has none of).
  llama-prism-cuda =
    let
      unfree = import inputs.nixpkgs {
        inherit (pkgs.stdenv.hostPlatform) system;
        config.allowUnfree = true;
      };
      cuda = unfree.callPackage ../pkgs/llama-prism-cuda.nix { };
    in
    pkgs.runCommand "llama-prism-cuda-starts" { } ''
      for exe in ${cuda}/lib/nyx-ai/llama.cpp/*; do
        if ${pkgs.binutils}/bin/readelf -h "$exe" >/dev/null 2>&1; then
          missing=$(${pkgs.glibc.bin}/bin/ldd "$exe" | grep 'not found' | grep -v libcuda.so || true)
          [ -z "$missing" ] || { echo "$exe: $missing" >&2; exit 1; }
        fi
      done
      ${cuda}/lib/nyx-ai/llama.cpp/llama-server --version 2>&1 | tee $out
      grep -q "version" $out
    '';

  # The compositor patch series' tests: Hyprland's gtests and its whole hyprtester suite
  # (the series adds gestures, virtual_monitors and fullscreenSpaces to it), in a NixOS
  # VM, on Hyprland built with the full series. Fails when either fails.
  hyprland-tests =
    let
      hyprland = packages.hyprland-with-tests;
    in
    pkgs.testers.runNixOSTest {
      name = "nyx-hyprland-tests";
      nodes.machine = {
        environment.systemPackages = with pkgs; [
          foot # the virtual-monitor tests (patch 0008) open foot
          jq
          kitty
          wl-clipboard
          xeyes
        ];
        services.speechd.enable = false;
        environment.variables = {
          XDG_RUNTIME_DIR = "/tmp";
          XDG_CACHE_HOME = "/tmp";
          KITTY_CONFIG_DIRECTORY = "/etc/kitty";
        };
        environment.etc."kitty/kitty.conf".text = ''
          confirm_os_window_close 0
          remember_window_size no
          initial_window_width  640
          initial_window_height 400
        '';
        programs.hyprland = {
          enable = true;
          package = hyprland;
        };
        environment.etc."test.lua".source = "${hyprland}/share/hypr/test.lua";
        xdg.portal.enable = pkgs.lib.mkForce false;
        services.getty.autologinUser = "alice";
        users.users.alice.isNormalUser = true;
        system.stateVersion = "26.05";
        virtualisation = {
          cores = 4;
          memorySize = 8192;
          resolution = {
            x = 1920;
            y = 1080;
          };
          qemu.options = [ "-vga none -device virtio-gpu-pci" ];
        };
      };
      testScript = ''
        machine.wait_for_unit("multi-user.target")
        status, out = machine.execute("su - alice -c 'hyprland_gtests 2>&1'")
        print(out)
        assert status == 0, f"hyprland_gtests failed ({status})"
        status, out = machine.execute(
            "su - alice -c 'hyprtester -b ${hyprland}/bin/Hyprland -c /etc/test.lua -p ${hyprland}/lib/hyprtestplugin.so 2>&1'"
        )
        print(out)
        assert status == 0, f"hyprtester failed ({status})"
      '';
    };

  # Fails once nixpkgs ships a version at least the one a package here is built at, so
  # the override is dropped (lib/overrides.nix, docs/compatibility.md).
  overrides =
    let
      caught = builtins.filter (o: builtins.compareVersions (o.nixpkgs pkgs) o.ours >= 0) (
        import ../lib/overrides.nix
      );
      lines = map (o: "${o.name}: nixpkgs has ${o.nixpkgs pkgs}, ours is ${o.ours}") caught;
    in
    pkgs.runCommand "nyx-overrides-ahead-of-nixpkgs" { } (
      if caught == [ ] then
        "touch $out"
      else
        ''
          echo "nixpkgs has caught up; drop these overrides:" >&2
          ${pkgs.lib.concatMapStrings (l: "echo ${pkgs.lib.escapeShellArg "  ${l}"} >&2\n") lines}
          exit 1
        ''
    );

  nyx-core = nyx.testWorkspace {
    pname = "nyx-core-tests";
    src = inputs.nyx-core;
    nativeBuildInputs = [ pkgs.pkg-config ];
    buildInputs = nyx.pimInputs ++ [ pkgs.gtk4 ];
    cargoTestFlags = [
      "--workspace"
      "--no-fail-fast"
    ]
    ++ map (crate: "--exclude=${crate}") nyx.blockedCoreCrates;
    # libical reads time zones from TZDIR; the build sandbox has no /etc/zoneinfo.
    preCheck = nyx.privateBusPreCheck + ''
      export TZDIR=${pkgs.tzdata}/share/zoneinfo
    '';
  };

  nyx-design = nyx.testWorkspace {
    pname = "nyx-design-tests";
    src = inputs.nyx-design;
    # The theme installer's tests make git repositories.
    nativeBuildInputs = [
      pkgs.pkg-config
      pkgs.git
    ];
    buildInputs = with pkgs; [
      gtk4
      mpv-unwrapped
      libGL
      # nyx-plugin-view draws plugin icons with librsvg.
      librsvg
    ];
  };
}
