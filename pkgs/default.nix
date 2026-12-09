{
  pkgs,
  nyx,
  inputs,
}:
let
  # Prism's llama.cpp with Vulkan, Nyx AI Core's worker. The CUDA build
  # (llama-prism-cuda.nix) is unfree, so the NixOS module builds it with the system's
  # nixpkgs instead.
  llama-prism = pkgs.callPackage ./llama-prism.nix { };

  # Packages named after their source input: pkgs/<name>.nix built from inputs.<name>.
  fromSource =
    names:
    pkgs.lib.genAttrs names (
      name:
      pkgs.callPackage ./${name}.nix {
        inherit nyx;
        src = inputs.${name};
      }
    );
  # The patch series for the Hyprland the flake pins: patches/<its version>. Bumping the
  # tag without a series for it fails here instead of applying an old series.
  hyprlandUpstream = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland;
  hyprlandVersion = pkgs.lib.head (pkgs.lib.splitString "+" hyprlandUpstream.version);
  hyprlandSeries =
    let
      dir = "${inputs.nyx-hyprland}/patches/${hyprlandVersion}";
    in
    if builtins.pathExists dir then
      dir
    else
      throw "nyx-hyprland has no patch series for Hyprland ${hyprlandVersion} (patches/${hyprlandVersion})";
  nyxHyprland = pkgs.callPackage ./hyprland.nix {
    hyprland = hyprlandUpstream;
    patchSeries = hyprlandSeries;
  };
  # The same with Hyprland's tests built (hyprland_gtests, hyprtester and its plugin).
  nyxHyprlandWithTests = pkgs.callPackage ./hyprland.nix {
    hyprland = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland-with-tests;
    patchSeries = hyprlandSeries;
    withTests = true;
  };
  # grim and wf-recorder of their own for Capture and the Assistant: NyxOS lets only
  # these store paths (and the portal) capture the screen, so another program running
  # nixpkgs' grim gets nothing.
  screenGrim = pkgs.grim.overrideAttrs { pname = "nyx-screen-grim"; };
  screenRecorder = pkgs.wf-recorder.overrideAttrs { pname = "nyx-screen-wf-recorder"; };
  # Nyx Agents needs libghostty-vt 1.0, built with Zig 0.17 (newer than nixpkgs has).
  zig_0_17 = pkgs.callPackage ./zig_0_17.nix { };
  libghostty-vt = pkgs.callPackage ./libghostty-vt.nix { zig = zig_0_17; };
  nyxTheme = pkgs.callPackage ./nyx-theme.nix {
    inherit nyx;
    src = inputs.nyx-design;
  };
in
fromSource [
  "nyx-accounts"
  "nyx-fonts"
  "nyx-notepad"
  "nyx-calculator"
  "nyx-archive"
  "nyx-pdf"
  "nyx-news"
  "nyx-office"
  "nyx-git"
  "nyx-music"
  "nyx-lyra"
  "nyx-media-player"
  "nyx-theater"
  "nyx-photos"
  "nyx-share"
  "nyx-transfer"
  "nyx-cloud"
  "nyx-clipboard"
  "nyx-home"
  "nyx-activity"
  "nyx-containers"
  "nyx-torrents"
  "nyx-weather"
  "nyx-notes"
  "nyx-files"
  "nyx-contacts"
  "nyx-calendar"
  "nyx-reminders"
  "nyx-backup"
  "nyx-maps"
  "nyx-mail"
  "nyx-passwords"
  "nyx-pulse"
  "nyx-voice"
  "nyx-notification-center"
  "nyx-dock"
  "nyx-control-center"
  "nyx-bar"
  "nyx-biometrics"
  "nyx-settings"
  "nyx-store"
  "nyx-system"
  "nyx-switcher"
  "nyx-shell"
  "nyx-desktop-widgets"
  "nyx-welcome"
  "nyx-installer"
]
// {
  inherit llama-prism;
  nyx-screen-grim = screenGrim;
  nyx-screen-wf-recorder = screenRecorder;
  nyx-capture = pkgs.callPackage ./nyx-capture.nix {
    inherit nyx;
    src = inputs.nyx-capture;
    grim = screenGrim;
    wf-recorder = screenRecorder;
  };
  nyx-assistant = pkgs.callPackage ./nyx-assistant.nix {
    inherit nyx;
    src = inputs.nyx-assistant;
    grim = screenGrim;
  };
  nyx-chat = pkgs.callPackage ./nyx-chat.nix {
    inherit nyx;
    src = inputs.nyx-chat;
    grim = screenGrim;
  };
  nyx-glimpse = pkgs.callPackage ./nyx-glimpse.nix {
    inherit nyx;
    src = inputs.nyx-glimpse;
    grim = screenGrim;
  };
  nyx-actions = pkgs.callPackage ./nyx-actions.nix {
    inherit nyx;
    src = inputs.nyx-core;
  };
  nyx-platform = pkgs.callPackage ./nyx-platform.nix {
    inherit nyx;
    src = inputs.nyx-core;
  };
  nyx-ai = pkgs.callPackage ./nyx-ai.nix {
    inherit nyx;
    src = inputs.nyx-ai;
    llama = llama-prism;
  };

  inherit zig_0_17 libghostty-vt;
  nyx-agents = pkgs.callPackage ./nyx-agents.nix {
    inherit nyx libghostty-vt;
    src = inputs.nyx-agents;
  };

  nyx-wallpapers = pkgs.callPackage ./nyx-wallpapers.nix { src = inputs.nyx-wallpapers; };

  # Browser's engine is too large to build here; the release tarball holds the
  # binary and the native host. Update version and hash when UPDATING.md says to.
  nyx-browser = pkgs.callPackage ./nyx-browser.nix { };

  flux = pkgs.callPackage ./flux.nix { src = inputs.flux; };

  hyprland = nyxHyprland;

  nyx-decor = pkgs.callPackage ./nyx-decor.nix {
    src = inputs.nyx-hyprland;
    hyprland = nyxHyprland;
  };

  nyx-dock-swipe = pkgs.callPackage ./nyx-dock-swipe.nix {
    src = inputs.nyx-dock;
    hyprland = nyxHyprland;
  };

  nyx-greeter = pkgs.callPackage ./nyx-greeter.nix {
    inherit nyx;
    src = inputs.nyx-greeter;
    hyprland = nyxHyprland;
  };

  nyx-locker = pkgs.callPackage ./nyx-locker.nix {
    inherit nyx;
    src = inputs.nyx-greeter;
  };

  umbra-icons = pkgs.callPackage ./umbra-icons.nix {
    inherit nyx;
    src = inputs.umbra-icons;
  };

  nyx-prompt = pkgs.callPackage ./nyx-prompt.nix {
    inherit nyx;
    src = inputs.nyx-greeter;
  };

  # The Nyx mark unless NyxOS overrides `logo` with the system logo.
  nyx-plymouth = pkgs.callPackage ./nyx-plymouth.nix {
    src = inputs.nyx-plymouth;
    nyx-theme = nyxTheme;
  };

  nyx-icons = pkgs.callPackage ./nyx-icons.nix {
    inherit nyx;
    src = inputs.nyx-design;
  };

  nyx-theme = nyxTheme;

  pam-oo7 = pkgs.callPackage ./pam-oo7.nix { };

  inherit (nyx)
    libical_4
    libshumate_1_7
    tdlib_1_8_70
    ntgcalls
    sherpa-onnx_1_13_8
    pacman_7_1
    ;

  hyprland-with-tests = nyxHyprlandWithTests;

  # Hyprland's screen-sharing and screenshot portal from the same flake as the compositor,
  # as Hyprland's own NixOS module pairs them.
  xdg-desktop-portal-hyprland =
    inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.xdg-desktop-portal-hyprland;

  # Face sign-in for Nyx Biometrics, from their own flakes.
  irlume = inputs.irlume.packages.${pkgs.stdenv.hostPlatform.system}.default;
  # Gaze's recipe with the Nyx Rust toolchain: its locked crates need Rust 1.96, and
  # nixpkgs 26.05 has 1.95.
  gaze = pkgs.callPackage "${inputs.gaze}/packaging/nix/gaze.nix" { inherit (nyx) rustPlatform; };

  nyx-icon-tools = pkgs.callPackage ./nyx-icon-tools.nix {
    inherit nyx;
    src = inputs.nyx;
    design = inputs.nyx-design;
  };
}
