# nyx-packages

Nix packages for the Nyx applications, built for [NyxOS](https://github.com/design-nexus/nyxos).
The applications stay in their own repositories under
[design-nexus](https://github.com/design-nexus); this flake pins a revision of each,
builds it reproducibly and runs its tests.

## What's here

| Output | Source | Contents |
| --- | --- | --- |
| `packages.nyx-icons` | nyx-design | Nyx application icons (hicolor, scalable) |
| `packages.nyx-actions` | nyx-core | `nyx-actions`: `nyx apps` and `nyx APP …` on the apps' action manifests (installed with any Nyx app) |
| `packages.nyx-icon-tools` | nyx, nyx-design | `nyx-icons`: recolours Nyx icons for the Nyx theme |
| `packages.nyx-accounts` | nyx-accounts | `nyx-accountsd` session service (D-Bus activated) and `nyx-accountsctl` |
| `packages.nyx-fonts` | nyx-fonts | Nyx Fonts |
| `packages.nyx-notepad` | nyx-notepad | Nyx Notepad |
| `packages.nyx-calculator` | nyx-calculator | Nyx Calculator |
| `packages.nyx-archive` | nyx-archive | Nyx Archive, with 7-Zip |
| `packages.nyx-pdf` | nyx-pdf | Nyx PDF |
| `packages.nyx-news` | nyx-news | Nyx News and its Glimpse plugin |
| `packages.nyx-office` | nyx-office | Write, Sheets and Present (`nyx-write`, `nyx-sheets`, `nyx-present`) |
| `packages.nyx-git` | nyx-git | Nyx Git |
| `packages.nyx-music` | nyx-music | Nyx Music, with the GStreamer plugin sets |
| `packages.nyx-lyra` | nyx-lyra | Nyx Lyra, YouTube Music in WebKitGTK 6 with the GStreamer plugin sets |
| `packages.nyx-media-player` | nyx-media-player | Nyx Media Player (libmpv) |
| `packages.nyx-theater` | nyx-theater | Nyx Theater (libmpv) |
| `packages.nyx-photos` | nyx-photos | Nyx Photos and `nyx-viewer`; "Set as background" is hidden until NyxOS has a wallpaper command |
| `packages.nyx-share` | nyx-share | Share Sheet, CLI and D-Bus service; extensions unavailable (their sandbox expects `/usr`) |
| `packages.nyx-transfer` | nyx-transfer | Nyx Transfer and its background service |
| `packages.nyx-cloud` | nyx-cloud | Cloud storage service (rclone) |
| `packages.nyx-clipboard` | nyx-clipboard | Clipboard daemon, popup and Settings extension |
| `packages.nyx-home` | nyx-home | Nyx Home, its automation service and CLI |
| `packages.nyx-chat` | nyx-chat | Nyx Chat; its local models run in Nyx AI Core |
| `packages.nyx-agents` | nyx-agents | Nyx Agents: `nyx-agentd` and its user socket, the app and CLI, its Glimpse plugin and Settings page, and the AI Hub plugin (trusted) for Nyx Bar and the Control Center; libghostty-vt 1.0 built with Zig 0.17 from ziglang.org's release |
| `packages.nyx-ai` | nyx-ai | Nyx AI Core: `nyx-aid`, `nyx-ai`, and the user socket (also the OpenAI-compatible API on 127.0.0.1:8080) |
| `packages.llama-prism` | PrismML llama.cpp | Nyx AI Core's worker, built from source with Vulkan; `nyx.ai.acceleration = "cuda"` uses Prism's prebuilt CUDA release instead (unfree) |
| `packages.nyx-activity` | nyx-activity | Nyx Activity, with hwdata for GPU names |
| `packages.nyx-containers` | nyx-containers | Nyx Containers (Docker and Incus come from the system) |
| `packages.nyx-torrents` | nyx-torrents | Nyx Torrents on libtorrent 2.0 |
| `packages.nyx-weather` | nyx-weather | Nyx Weather (no Omarchy bar widget) |
| `packages.nyx-notes` | nyx-notes | Nyx Notes and its Glimpse plugin |
| `packages.nyx-files` | nyx-files | Nyx Files, its RAR helper and the `FileManager1` D-Bus service; the 81 tests the build sandbox can't run are skipped there and run in `checks.nyx-files-tests` (a NixOS VM) |
| `packages.nyx-contacts` | nyx-contacts | Nyx Contacts |
| `packages.nyx-calendar` | nyx-calendar | Nyx Calendar, its sync service and Glimpse plugin |
| `packages.nyx-reminders` | nyx-reminders | Nyx Reminders, its sync service and Glimpse plugin |
| `packages.nyx-backup` | nyx-backup | Nyx Backup, its background service, CLI and recovery tool |
| `packages.nyx-mail` | nyx-mail | Nyx Mail (WebKitGTK 6), its sync service and Glimpse plugin |
| `packages.nyx-capture` | nyx-capture | Nyx Capture with nixpkgs' ONNX Runtime; no scrolling capture (needs Omarchy's omasnap) |
| `packages.nyx-browser` | nyx-browser | Nyx Browser from the GitHub release tarball (Zen's engine with Nyx's chrome); not built from source |
| `packages.nyx-passwords` | nyx-passwords | Nyx Passwords, its vault service and browser bridge; with Nyx Biometrics turned on, the vault also unlocks through its TPM key service, after a polkit sign-in |
| `packages.nyx-pulse` | nyx-pulse | Nyx Pulse with TDLib 1.8.67 (built from source) and the NTgCalls 3.0.5 release build, and its Glimpse plugin |
| `packages.nyx-assistant` | nyx-assistant | Nyx Assistant: daemon, CLI, TUI, plugin worker, Canvas, Quickshell HUD and Aura, abilities, browser automation (Playwright with nixpkgs Chromium) and the DuckDuckGo search server; its language model runs in Nyx AI Core and its speech in Nyx Voice's engine |
| `packages.nyx-voice` | nyx-voice | Nyx Voice: `nyx-voiced`, `nyx-voice`, the streaming recognizer worker `nyx-voice-asr` and the user socket; models download at runtime |
| `packages.nyx-glimpse` | nyx-glimpse | Nyx Glimpse, its indexer and Settings, and its Quickshell panel (a Nyx Shell component) with the backend that serves it; search by meaning through Nyx AI Core |
| `packages.nyx-notification-center` | nyx-notification-center | Nyx Notification Center and nyx-notifyd, the session's notification server on NyxOS |
| `packages.nyx-dock` | nyx-dock | Nyx Dock |
| `packages.nyx-control-center` | nyx-control-center | Nyx Control Center; without Omarchy it uses nyx-notifyd, hyprsunset, bluetoothctl and brightnessctl, and Omarchy-only extras hide |
| `packages.nyx-switcher` | nyx-switcher | Nyx Switcher: Alt+Tab, Super+Tab and the overview of every window by workspace |
| `packages.nyx-welcome` | nyx-welcome | Nyx Welcome, NyxOS's setup after installation, opened at the first sign-in until finished |
| `packages.nyx-plymouth` | nyx-plymouth | The NyxOS boot splash, one Plymouth theme per Nyx theme |
| `packages.nyx-greeter` | nyx-greeter | Nyx Greeter, the NyxOS login screen for greetd (in a bare Hyprland session) |
| `packages.nyx-bar` | nyx-bar | Nyx Bar, `nyx-plugin` and the first-party bar plugins |
| `packages.nyx-biometrics` | nixosModules `nyx.biometrics` | Nyx Biometrics: the sign-in broker, the TPM key service, `nyx-authctl` and the root helper; PAM wiring for face, fingerprint and security keys from `nyx.biometrics.surfaces` |
| `packages.irlume`, `packages.gaze` | `nyx.biometrics.face` | Irlume (infrared cameras) and Gaze (webcams) from their own flakes, at v0.15.0 and v0.5.1 |
| `packages.nyx-settings` | nyx-settings | Nyx Settings built for NyxOS: every system change through the Nyx System Manager, no root helper |
| `packages.nyx-store` | nyx-store | Nyx Store: the NyxOS catalog and nixpkgs for everyone through the System Manager, Flathub for each user; system updates and rollback |
| `packages.nyx-system` | `nyx.system`, `nyx.themes` | The Nyx System Manager (root D-Bus service, started on demand), `nyx-system`, and the `nyx-themed` theme service |
| `packages.nyx-wallpapers` | `nyx.wallpapers` | The Nyx themes' wallpapers; the theme's default is shown until the theme service picks |
| `packages.nyx-maps` | nyx-maps | Nyx Maps (enabling it turns on GeoClue) |
| `packages.libical_4` | libical | libical 4.0.7 for the Nyx PIM apps (nixpkgs has 3.0) |
| `packages.libshumate_1_7` | libshumate | libshumate 1.7.0 for Nyx Maps (nixpkgs has 1.6) |
| `checks.nyx-core` | nyx-core | `cargo test --workspace` for the shared libraries |
| `checks.nyx-design` | nyx-design | `cargo test --workspace` for the design system |
| `nixosModules.default` | | `nyx.<app>.enable` for each app above, `nyx.accounts.enable`, `nyx.ai` (on with Chat; `acceleration`), `nyx.icons.followTheme` (the tool plus its user units), and `nyx.fastBuilds` (packages a development VM builds without tests or link-time optimization) |
| `overlays.default` | | `pkgs.nyx.<package>` |
| `lib` | | Toolchain and build helpers for Nyx Rust workspaces |

Every package is also a check, so `nix flake check` builds and tests everything.

nyx-core and nyx-design are libraries that the applications pull in as Cargo Git
dependencies at revisions pinned in their own `Cargo.lock`. They ship nothing on
their own; the checks make sure the pinned revisions build and pass their tests on
NixOS.

## Using it

```nix
{
  inputs.nyx-packages = {
    url = "github:design-nexus/nyx-packages";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  # in a NixOS configuration
  imports = [ inputs.nyx-packages.nixosModules.default ];
  nyx.fonts.enable = true;
}
```

```sh
nix build github:design-nexus/nyx-packages#nyx-fonts
nix flake check github:design-nexus/nyx-packages
```

## Builds

- Rust 1.99.1 from rust-overlay, matching `build-environment.json` in the Nyx
  repositories; nixpkgs 26.05 for everything else.
- Each package builds the release profile its repository ships (thin LTO, stripped)
  and runs its tests in the debug profile.
- Nyx crates fetched as Git dependencies come from the revisions in each
  `Cargo.lock`, fetched by hash (`lib/git-hashes.json`, written by `scripts/git-hashes`).
- Tests that need a session bus get a private one (`lib.privateBusPreCheck`).
- `lib.buildApp` is the common GTK application recipe: it wraps the programs for
  GTK, puts `runtimeInputs` on their `PATH`, and installs the repository's
  `io.github.design_nexus.nyx.*` desktop entries and icons.
- `userUnits` and `dbusServices` install a repository's systemd user units and D-Bus
  activation files with store paths. The module registers them, and starts the units
  a package lists in `passthru.autostart`, as the repository's `[Install]` does.
- `/etc/nyx/trusted-bin` lists the `bin` folder of every enabled package. Services
  that trust callers by program (Clipboard, Accounts) read it through nyx-core's
  `nyx-peer`, since each app has its own store folder.

## Versions and channels

`flake.lock` is the version record: it pins nixpkgs, the Rust toolchain and the commit
of every Nyx source. To move one application forward:

```sh
nix flake update nyx-fonts
nix flake check
```

- `main` is the testing channel: sources move forward as they're updated.
- `stable` is promoted from `main` once a set of revisions has been tested in NyxOS.

CI builds and tests every push to either branch and pushes the results to the Cachix
binary cache; `stable` requires a passing `ci` check, and moves only through nyxos'
`scripts/promote-stable`.

## Compatibility

Applications are added only after the audit in
[nyxos/docs/audit](https://github.com/design-nexus/nyxos/tree/main/docs/audit).
Known blockers are in [docs/compatibility.md](docs/compatibility.md).
