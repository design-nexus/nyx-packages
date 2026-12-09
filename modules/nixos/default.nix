self:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.nyx;
  nyxPkgs = lib.mapAttrs (
    name: package: if lib.elem name cfg.fastBuilds then self.lib.fast package else package
  ) self.packages.${pkgs.stdenv.hostPlatform.system};
  iconTools = nyxPkgs.nyx-icon-tools;

  # nyx.<app>.enable installs nyx-<app>.
  apps = {
    fonts = "Nyx Fonts";
    notepad = "Nyx Notepad";
    calculator = "Nyx Calculator";
    archive = "Nyx Archive";
    pdf = "Nyx PDF";
    news = "Nyx News";
    office = "Nyx Office (Write, Sheets and Present)";
    git = "Nyx Git";
    music = "Nyx Music";
    lyra = "Nyx Lyra (YouTube Music)";
    media-player = "Nyx Media Player";
    theater = "Nyx Theater";
    photos = "Nyx Photos and the photo viewer";
    share = "Nyx Share (Share Sheet and service)";
    transfer = "Nyx Transfer and its background service";
    cloud = "the Nyx Cloud storage service";
    clipboard = "Nyx Clipboard history";
    home = "Nyx Home and its automation service";
    chat = "Nyx Chat";
    activity = "Nyx Activity";
    containers = "Nyx Containers";
    torrents = "Nyx Torrents";
    weather = "Nyx Weather";
    notes = "Nyx Notes";
    files = "Nyx Files";
    contacts = "Nyx Contacts";
    calendar = "Nyx Calendar and its sync service";
    reminders = "Nyx Reminders and its sync service";
    backup = "Nyx Backup and its background service";
    maps = "Nyx Maps";
    mail = "Nyx Mail and its sync service";
    capture = "Nyx Capture";
    passwords = "Nyx Passwords and its vault service";
    pulse = "Nyx Pulse";
    assistant = "Nyx Assistant, its HUD, Canvas and speech services";
    glimpse = "Nyx Glimpse, the launcher and local search";
    notification-center = "Nyx Notification Center and its notification service";
    dock = "Nyx Dock";
    control-center = "Nyx Control Center";
    desktop-widgets = "Nyx Desktop Widgets, plugin widgets on the desktop (drawn by Nyx Shell's nyx-shell-qs)";
    bar = "Nyx Bar and its plugins";
    settings = "Nyx Settings and its root helper";
    store = "Nyx Store, with the NyxOS catalog, nixpkgs and Flathub";
    switcher = "Nyx Switcher, its window and app switching and the overview";
    shell = "Nyx Shell Core (the shell's coordinator) and the Nyx.Shell Quickshell module";
    welcome = "Nyx Welcome, the setup after installation";
    agents = "Nyx Agents, its session manager and the AI Hub for Nyx Bar and the Control Center";
    browser = "Nyx Browser (Zen's engine with Nyx's chrome, theme and integrations)";
  };

  # Nyx AI Core with the worker for this machine's acceleration. The CUDA build is
  # unfree, so it comes from the system's nixpkgs (and its allowed-unfree list).
  aiLlama = {
    vulkan = nyxPkgs.llama-prism;
    cpu = nyxPkgs.llama-prism.override { vulkanSupport = false; };
    cuda = pkgs.callPackage ../../pkgs/llama-prism-cuda.nix { };
  };
  aiPackage =
    if cfg.ai.acceleration == "vulkan" then
      nyxPkgs.nyx-ai
    else
      nyxPkgs.nyx-ai.override { llama = aiLlama.${cfg.ai.acceleration}; };

  # An app's user units and D-Bus activation files, plus the units its repository
  # starts with the session (passthru.autostart: unit name -> target).
  enabledPackages =
    map (name: nyxPkgs."nyx-${name}") (lib.filter (name: cfg.${name}.enable) (lib.attrNames apps))
    ++ lib.optional cfg.accounts.enable nyxPkgs.nyx-accounts
    ++ lib.optional cfg.ai.enable aiPackage;

  # Nyx apps in someone's Nix profile (installed per user): their user units, with the
  # PATH and condition the module's `services` gives the system's, and the units they
  # start with the session (share/nyx/autostart.d). The system's copy of a unit wins.
  # `systemctl --user daemon-reload` (done after each profile change) runs it again.
  profileUnits = pkgs.writeShellScript "nyx-profile-units" ''
    export PATH=${
      lib.makeBinPath [
        pkgs.coreutils
        pkgs.getent
      ]
    }
    normal=$1
    home=''${HOME:-$(getent passwd "$(id -u)" | cut -d: -f6)}
    [ -n "$home" ] || exit 0
    seen=" "
    for profile in "$home/.nix-profile" "''${XDG_STATE_HOME:-$home/.local/state}/nix/profile"; do
      [ -d "$profile/lib/systemd/user" ] || continue
      real=$(readlink -f "$profile")
      case "$seen" in *" $real "*) continue ;; esac
      seen="$seen$real "
      for unit in "$profile"/lib/systemd/user/*; do
        [ -e "$unit" ] || continue
        name=''${unit##*/}
        [ -e "/etc/systemd/user/$name" ] && continue
        [ -e "$normal/$name" ] || ln -s "$unit" "$normal/$name"
        case $name in
          *.service)
            mkdir -p "$normal/$name.d"
            printf '%s\n' '[Unit]' 'ConditionUser=!@system' '[Service]' \
              "Environment=\"PATH=/run/wrappers/bin:$profile/bin:/etc/profiles/per-user/%u/bin:/run/current-system/sw/bin\"" \
              > "$normal/$name.d/nyx-profile.conf"
            ;;
        esac
      done
      # share/nyx/autostart is the single file packages had before autostart.d.
      for list in "$profile"/share/nyx/autostart.d/* "$profile/share/nyx/autostart"; do
        [ -f "$list" ] || continue
        while read -r unit target; do
          [ -n "$unit" ] && [ -n "$target" ] || continue
          case $unit in *.*) ;; *) unit=$unit.service ;; esac
          [ -e "$normal/$unit" ] || continue
          mkdir -p "$normal/$target.wants"
          ln -sfn "$normal/$unit" "$normal/$target.wants/$unit"
        done < "$list"
      done
    done
  '';

  services = package: {
    systemd.packages = [ package ];
    # A NixOS drop-in also sets PATH, to a minimal one by default; these services
    # start apps and system tools, so they get the setuid wrappers and the user's and
    # system's profiles, as a login shell has.
    systemd.user.services = lib.mapAttrs (_: target: {
      overrideStrategy = "asDropin";
      wantedBy = [ target ];
      # People's sessions only, not the greeter's or another system account's.
      unitConfig.ConditionUser = "!@system";
      # The person's own Nix profile (`nix profile`, where Welcome, the Store and `nyx
      # install` put apps for them) too: GLib leaves out a launcher entry whose program
      # isn't on PATH, so without it the dock and Glimpse didn't list those apps.
      path = [
        "/run/wrappers"
        "%h/.nix-profile"
        "%h/.local/state/nix/profile"
        "/etc/profiles/per-user/%u"
        "/run/current-system/sw"
      ];
    }) (package.passthru.autostart or { });
    # Its D-Bus services and policies need no services.dbus.packages: NixOS reads the
    # system profile's share/dbus-1, and listing the package too made D-Bus find each
    # file twice and log an error for every one.
  };
in
{
  imports = [
    (import ./biometrics.nix self)
    ./nordvpn.nix
  ];

  options.nyx = lib.mapAttrs (_: description: { enable = lib.mkEnableOption description; }) apps // {
    fastBuilds = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "nyx-welcome" ];
      description = ''
        Nyx packages to build as a development system does: no tests and no link-time
        optimization. For a development VM building local checkouts; the binary cache
        doesn't have these builds.
      '';
    };
    packages = lib.mkOption {
      type = lib.types.lazyAttrsOf lib.types.raw;
      readOnly = true;
      internal = true;
      default = nyxPkgs;
      description = "The Nyx packages this system uses, with `nyx.fastBuilds` applied.";
    };
    trustedNetworkPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [ ];
      internal = true;
      description = ''
        Ports (TCP and UDP) the firewall opens only on network connections in
        NetworkManager's home, work or trusted zone, for features such as Nyx Connect
        that shouldn't be reachable on a café's Wi-Fi.
      '';
    };
    icons = {
      enable = lib.mkEnableOption "the Nyx application icons";
      followTheme = lib.mkEnableOption ''
        recolouring Nyx icons for each user's Nyx theme (`nyx-icons`), whenever the
        theme changes or an app is installed
      '';
    };
    accounts.enable = lib.mkEnableOption "the Nyx Online Accounts service";
    voice.enable = lib.mkOption {
      type = lib.types.bool;
      default = cfg.assistant.enable;
      defaultText = lib.literalExpression "config.nyx.assistant.enable";
      description = ''
        Nyx Voice: dictation, listening and speaking for Nyx apps, started on first use.
        On by default with the Assistant, which listens through its recognizer worker.
      '';
    };
    ai = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = cfg.chat.enable || cfg.assistant.enable;
        defaultText = lib.literalExpression "config.nyx.chat.enable || config.nyx.assistant.enable";
        description = ''
          Nyx AI Core: the shared local model runtime (PrismML's llama.cpp) that Nyx apps
          use, started on first use. Its OpenAI-compatible API for coding tools
          (127.0.0.1:8080, with an API key) stays off until each user turns it on in
          Settings > AI. On by default with Chat and the Assistant, whose language
          models run there.
        '';
      };
      acceleration = lib.mkOption {
        type = lib.types.enum [
          "vulkan"
          "cuda"
          "cpu"
        ];
        default = "vulkan";
        description = ''
          How the worker runs models: Vulkan (any GPU, and the processor), CUDA
          (Prism's prebuilt build for NVIDIA's own driver; unfree, so the system must
          allow `nyx.ai.unfree`) or the processor alone.
        '';
      };
      unfree = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        readOnly = true;
        default = lib.optionals (cfg.ai.acceleration == "cuda") aiLlama.cuda.passthru.unfree;
        description = "Unfree packages the chosen acceleration needs.";
      };
    };
    secrets.enable = lib.mkOption {
      type = lib.types.bool;
      default = cfg.passwords.enable || cfg.pulse.enable || cfg.accounts.enable;
      description = "Enable the oo7 Secret Service daemon and Secret portal.";
    };
    debugInfo.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install debug symbols (.debug) for enabled Nyx applications.";
    };
    system = {
      enable = lib.mkEnableOption ''
        the Nyx System Manager: validated, polkit-authorized changes to this system's
        NixOS configuration (settings, packages, services), updates and rollback
      '';
      flake = lib.mkOption {
        type = lib.types.str;
        default = "/etc/nyxos/flake";
        description = "The system's flake, which reads the overrides layer as its `nyxos-overrides` input.";
      };
      host = lib.mkOption {
        type = lib.types.str;
        description = "This machine's attribute in the flake's nixosConfigurations.";
      };
    };
    themes.enable = lib.mkEnableOption ''
      Nyx Theme Engine: nyx-themed (io.github.design_nexus.nyx.Theme on the session bus,
      which announces theme changes and carries each user's theme to Hyprland, Foot,
      GTK and the wallpaper), the nyx-theme command and the Nyx.Theme QML module
    '';
    connect.enable = lib.mkEnableOption ''
      Nyx Connect's backend: upstream Flux's fluxd and flux-cli, with Avahi for
      discovery. fluxd starts with the session once a phone is paired (or while one is
      being paired in Settings › Devices), and its port (12100, TCP and UDP) opens only
      on networks marked trusted (NetworkManager's home, work or trusted zone), which
      Settings › Devices offers when pairing
    '';
    locker.enable = lib.mkEnableOption ''
      Nyx Locker, the lock screen on the Wayland session-lock protocol: the password,
      and the methods in `nyx.biometrics.surfaces.lock`, each its own PAM service at once
    '';
    prompt.enable = lib.mkEnableOption ''
      Nyx Administrator Prompt, the graphical session's polkit authentication agent (in
      place of any other agent)
    '';
    wallpapers = {
      enable = lib.mkEnableOption "the Nyx wallpapers, with the theme's default shown on every output";
      theme = lib.mkOption {
        type = lib.types.str;
        default = "catppuccin-mocha";
        description = "The theme whose default wallpaper is shown (a table in wallpapers.toml).";
      };
    };
  };

  config = lib.mkMerge (
    lib.mapAttrsToList (
      name: _:
      lib.mkIf cfg.${name}.enable (
        lib.mkMerge [
          { environment.systemPackages = [ nyxPkgs."nyx-${name}" ]; }
          (services nyxPkgs."nyx-${name}")
        ]
      )
    ) apps
    ++ [
      # Services that trust callers by program (Clipboard, Accounts) read the folders
      # of installed Nyx apps from /etc/nyx/trusted-bin; each app has its own store
      # folder (nyx-peer). It's this list and the Nyx apps people installed for
      # themselves that NyxOS's cache built (the System Manager's TrustApps), put
      # together here and by the manager. nyx-actions (`nyx APP …`) is there too: Clipboard
      # and Passwords answer it only as a program they trust.
      # The Nyx apps' line tables (their `debug` outputs), so a crash's backtrace in
      # coredumpctl and the crash reports names functions and lines. Only theirs: the
      # whole system's debug outputs (environment.enableDebugInfo) would be gigabytes.
      (lib.mkIf (enabledPackages != [ ] && cfg.debugInfo.enable) {
        environment.systemPackages = map (p: p.debug) (lib.filter (p: p ? debug) enabledPackages);
        environment.pathsToLink = [ "/lib/debug" ];
        environment.variables.NIX_DEBUG_INFO_DIRS = [ "/run/current-system/sw/lib/debug" ];
        # systemd-coredump writes the backtrace when the crash happens.
        systemd.services."systemd-coredump@".environment.NIX_DEBUG_INFO_DIRS =
          "/run/current-system/sw/lib/debug";
      })

      (lib.mkIf (enabledPackages != [ ]) {
        environment.pathsToLink = [
          "/share/nyx"
          "/share/nyx-settings"
          "/share/nyx-platform"
        ];
        environment.systemPackages = [
          nyxPkgs.nyx-actions
          nyxPkgs.nyx-platform
        ];
      })

      (lib.mkIf (enabledPackages != [ ] || cfg.biometrics.enable) {
        environment.etc."nyx/trusted-bin.system".text = lib.concatMapStrings (p: "${p}/bin\n") (
          enabledPackages ++ [ nyxPkgs.nyx-actions ]
        );
        system.activationScripts.nyx-trusted-bin = {
          deps = [ "etc" ];
          text = ''
            mkdir -p /etc/nyx
            {
              cat /etc/nyx/trusted-bin.system
              if [ -r /var/lib/nyx-system/trusted-profile-bin ]; then
                while read -r _ dir; do
                  if [ -d "$dir" ]; then printf '%s\n' "$dir"; fi
                done < /var/lib/nyx-system/trusted-profile-bin
              fi
            } | ${pkgs.gawk}/bin/awk '!seen[$0]++' > /etc/nyx/trusted-bin.new
            chmod 0644 /etc/nyx/trusted-bin.new
            mv /etc/nyx/trusted-bin.new /etc/nyx/trusted-bin
          '';
        };
        # Apps' Glimpse plugins, at /run/current-system/sw/share/nyx-APP/glimpse.
        environment.pathsToLink = map (p: "/share/${p.pname}/glimpse") (
          lib.filter (p: p.passthru.glimpsePlugin or false) enabledPackages
        );
      })

      (lib.mkIf cfg.icons.enable {
        environment.systemPackages = [ nyxPkgs.nyx-icons ];
      })

      # Nyx Shell Core's NyxOS defaults: the distribution layer of the `shell` domain.
      (lib.mkIf cfg.shell.enable {
        environment.etc."nyxos/defaults/shell.toml".source =
          "${nyxPkgs.nyx-shell}/share/nyx-shell/shell.toml";
        # Hyprland plugins load from a path that stays the same across updates: Hyprland
        # reads its plugin permission rules only when it starts.
        environment.etc."nyxos/hyprland-plugins/nyx-decor.so".source =
          "${nyxPkgs.nyx-decor}/lib/nyx-decor.so";
        # nyx-shell-qs finds the components (its OSD and window menu, the Control
        # Center's panel, Desktop Widgets) in the system profile.
        environment.pathsToLink = [ "/share/nyx-shell/components" ];

        # Past its start limit the shell (bar, dock, launcher) stays down; say so and offer
        # to start it again. The Notification Center draws the pop-up, not the shell.
        systemd.user.services.nyx-shell-core = {
          unitConfig.OnFailure = [ "nyx-shell-failed.service" ];
          serviceConfig = {
            OOMScoreAdjust = -500;
            ManagedOOMPreference = "avoid";
          };
        };
        systemd.user.services.nyx-shell-qs = {
          unitConfig.OnFailure = [ "nyx-shell-failed.service" ];
          serviceConfig = {
            OOMScoreAdjust = -500;
            ManagedOOMPreference = "avoid";
          };
        };
        systemd.user.services.nyx-shell-failed = {
          description = "Offer to restart Nyx Shell after it stopped";
          serviceConfig.Type = "oneshot";
          # Each crash triggers this, also one systemd restarts at once (the old shell
          # during a switch); only a shell that stayed down is news.
          script = ''
            sleep 5
            if systemctl --user is-active --quiet nyx-shell-core.service nyx-shell-qs.service; then
              exit 0
            fi
            choice=$(${pkgs.libnotify}/bin/notify-send --app-name="Nyx Shell" --icon=dialog-warning \
              --urgency=critical --action=restart="Restart the shell" --wait \
              "The shell stopped" \
              "The bar, dock and launcher kept crashing, so they were stopped. Super+Return still opens a terminal.")
            if [ "$choice" = restart ]; then
              systemctl --user reset-failed nyx-shell-core.service nyx-shell-qs.service
              systemctl --user restart nyx-shell-core.service nyx-shell-qs.service
            fi
          '';
        };
      })

      (lib.mkIf cfg.icons.followTheme {
        environment.systemPackages = [ iconTools ];

        systemd.user.services.nyx-icons = {
          description = "Recolour Nyx icons for the current theme";
          # Bursts (clicking through swatches, a switch adding several apps) must not
          # hit the start limit; the pause lets one sync cover the whole burst.
          unitConfig.StartLimitIntervalSec = 0;
          serviceConfig = {
            Type = "oneshot";
            ExecStartPre = "${pkgs.coreutils}/bin/sleep 1";
            ExecStart = "${lib.getExe iconTools} sync --quiet";
            # Apps in the person's own Nix profile too (installed per user).
            Environment = "XDG_DATA_DIRS=%h/.nix-profile/share:%h/.local/state/nix/profile/share:/etc/profiles/per-user/%u/share:/run/current-system/sw/share";
          };
        };

        systemd.user.paths.nyx-icons = {
          description = "Recolour Nyx icons when the Nyx theme changes or an app installs its icon";
          wantedBy = [ "default.target" ];
          unitConfig.ConditionUser = "!@system";
          # Folders, not theme.toml itself: apps replace it by rename, which a file
          # watch misses.
          pathConfig = {
            PathChanged = [
              "%h/.config/nyx"
              "%h/.config/nyx/themes"
              "%h/.local/share/icons/hicolor/scalable/apps"
              # The resolved theme every app reads, written after theme.toml changes.
              "%t/nyx/theme"
            ];
            Unit = "nyx-icons.service";
          };
        };

        # A watch on a missing folder stops systemd seeing changes beside it.
        systemd.user.tmpfiles.rules = [
          "d %h/.config/nyx/themes - - - -"
          "d %h/.local/share/icons/hicolor/scalable/apps - - - -"
          "d %t/nyx/theme - - - -"
        ];

        # Apps installed by a system switch put their icons in the system profile,
        # which the path unit can't watch. Runs at login and after every switch.
        system.userActivationScripts.nyx-icons = ''
          ${config.systemd.package}/bin/systemctl --user start --no-block nyx-icons.service || true
        '';
      })

      # The browsers find the Passwords bridge through these manifests, and Browser installs
      # Passwords' extension from the system's data folders.
      (lib.mkIf cfg.passwords.enable {
        environment.pathsToLink = [ "/share/nyx-passwords/browser" ];
        programs.firefox.nativeMessagingHosts.packages = [ nyxPkgs.nyx-passwords ];
        environment.etc."chromium/native-messaging-hosts/io.github.design_nexus.nyx.passwords.json".source =
          "${nyxPkgs.nyx-passwords}/etc/chromium/native-messaging-hosts/io.github.design_nexus.nyx.passwords.json";
      })

      # Browser reads MOZ_SYSTEM_DIR for its own host, and ~/.mozilla for others (Passwords).
      # Keep the user folder in sync so a Passwords update reaches Browser without a rebuild.
      (lib.mkIf cfg.browser.enable {
        system.userActivationScripts.nyx-browser-native-hosts = ''
          mkdir -p "$HOME/.mozilla/native-messaging-hosts"
          ln -sfn ${nyxPkgs.nyx-browser}/lib/mozilla/native-messaging-hosts/io.github.design_nexus.nyx.browser.json \
            "$HOME/.mozilla/native-messaging-hosts/io.github.design_nexus.nyx.browser.json"
          ${lib.optionalString cfg.passwords.enable ''
            ln -sfn ${nyxPkgs.nyx-passwords}/lib/mozilla/native-messaging-hosts/io.github.design_nexus.nyx.passwords.json \
              "$HOME/.mozilla/native-messaging-hosts/io.github.design_nexus.nyx.passwords.json"
          ''}
        '';
      })

      # Nearby sharing (LocalSend's protocol): transfers on TCP 53317, discovery on UDP
      # 53317 multicast. Share asks before receiving from a device it doesn't trust.
      (lib.mkIf cfg.share.enable {
        networking.firewall = {
          allowedTCPPorts = [ 53317 ];
          allowedUDPPorts = [ 53317 ];
        };
      })

      # Trusted-network ports: a chain of their own, filled for the interfaces whose
      # connection is in a trusted zone whenever a connection comes up, goes down or
      # changes (Settings › Devices reapplies one after marking it trusted).
      (lib.mkIf (cfg.trustedNetworkPorts != [ ]) (
        let
          ports = lib.unique cfg.trustedNetworkPorts;
          portList = lib.concatMapStringsSep ", " toString ports;
          nftables = config.networking.nftables.enable;
          # The interfaces whose connection is in a trusted zone.
          trustedDevices = ''
            trusted_devices() {
            nmcli -t -f UUID,DEVICE connection show --active 2>/dev/null | while IFS=: read -r uuid dev; do
              [ -n "$dev" ] && [ "$dev" != lo ] || continue
              case "$(nmcli -g connection.zone connection show "$uuid" 2>/dev/null)" in
                home | work | trusted) echo "$dev" ;;
              esac
            done
            }
          '';
          update = pkgs.writeShellScript "nyx-trusted-net" (
            if nftables then
              ''
                export PATH=${
                  lib.makeBinPath [
                    pkgs.networkmanager
                    pkgs.nftables
                    pkgs.coreutils
                  ]
                }
                nft list set inet nyx-trusted-net trusted_ifs >/dev/null 2>&1 || exit 0
                nft flush set inet nyx-trusted-net trusted_ifs
                ${trustedDevices}
                trusted_devices | while read -r dev; do
                  nft add element inet nyx-trusted-net trusted_ifs "{ \"$dev\" }"
                done
              ''
            else
              ''
                export PATH=${
                  lib.makeBinPath [
                    pkgs.networkmanager
                    pkgs.iptables
                    pkgs.coreutils
                  ]
                }
                chain=nyx-trusted-net
                iptables -w -n -L "$chain" >/dev/null 2>&1 || exit 0
                iptables -w -F "$chain"
                ip6tables -w -F "$chain"
                ${trustedDevices}
                trusted_devices | while read -r dev; do
                  for ipt in iptables ip6tables; do
                    for port in ${lib.concatMapStringsSep " " toString ports}; do
                      "$ipt" -w -A "$chain" -i "$dev" -p tcp --dport "$port" -j nixos-fw-accept
                      "$ipt" -w -A "$chain" -i "$dev" -p udp --dport "$port" -j nixos-fw-accept
                    done
                  done
                done
              ''
          );
          # The bit a trusted-network packet carries from our table to NixOS's firewall.
          mark = "0x00400000";
        in
        lib.mkMerge [
          {
            networking.networkmanager.dispatcherScripts = [
              {
                type = "basic";
                source = pkgs.writeShellScript "nyx-trusted-net-dispatch" ''
                  case "$2" in
                    up | down | reapply | dhcp4-change | dhcp6-change) exec ${update} ;;
                  esac
                '';
              }
            ];
          }
          # iptables: a chain of their own in NixOS's, filled for the interfaces whose
          # connection is in a trusted zone whenever a connection comes up, goes down or
          # changes (Settings › Devices reapplies one after marking it trusted).
          (lib.mkIf (!nftables) {
            networking.firewall.extraCommands = ''
              ip46tables -N nyx-trusted-net 2>/dev/null || ip46tables -F nyx-trusted-net
              ip46tables -A nixos-fw -j nyx-trusted-net
              ${update} || true
            '';
            networking.firewall.extraStopCommands = ''
              ip46tables -F nyx-trusted-net 2>/dev/null || true
            '';
          })
          # nftables (Incus turns it on): a table of our own marks what arrives on a trusted
          # interface for these ports, and NixOS's firewall accepts what's marked. Its set
          # of interfaces is filled the same way, and again whenever the rules reload.
          # `devices` and `mark` are nft keywords, so the set and chain can't use them.
          (lib.mkIf nftables {
            networking.nftables.tables.nyx-trusted-net = {
              family = "inet";
              content = ''
                set trusted_ifs {
                  type ifname
                }
                chain mark_trusted {
                  type filter hook input priority -10; policy accept;
                  iifname @trusted_ifs tcp dport { ${portList} } meta mark set meta mark | ${mark}
                  iifname @trusted_ifs udp dport { ${portList} } meta mark set meta mark | ${mark}
                }
              '';
            };
            networking.firewall.extraInputRules = "meta mark & ${mark} == ${mark} accept";
            systemd.services.nyx-trusted-net = {
              description = "Trusted-network ports: the interfaces in a trusted zone";
              after = [ "nftables.service" ];
              partOf = [ "nftables.service" ];
              wantedBy = [ "nftables.service" ];
              serviceConfig = {
                Type = "oneshot";
                ExecStart = update;
              };
            };
          })
        ]
      ))

      # Maps finds "my location" through GeoClue.
      (lib.mkIf cfg.connect.enable (
        lib.mkMerge [
          (services nyxPkgs.flux)
          {
            environment.systemPackages = [ nyxPkgs.flux ];
            nyx.trustedNetworkPorts = [ 12100 ];
            # Not before a phone is paired or Settings starts pairing.
            systemd.user.services.fluxd.unitConfig.ConditionPathExists = [
              "|%h/.local/share/flux/devices.json"
              "|%t/nyx-connect/pairing"
            ];
            # fluxd publishes and browses _flux._udp through Avahi's D-Bus API.
            services.avahi = {
              enable = lib.mkDefault true;
              publish = {
                enable = lib.mkDefault true;
                userServices = lib.mkDefault true;
              };
            };
          }
        ]
      ))

      (lib.mkIf cfg.maps.enable {
        services.geoclue2.enable = lib.mkDefault true;
      })

      # Files is every app's Open and Save dialog (its FileChooser portal); GTK's stays
      # for the rest and as the fallback.
      (lib.mkIf cfg.files.enable {
        xdg.portal.extraPortals = [ nyxPkgs.nyx-files ];
        xdg.portal.config.hyprland = {
          default = lib.mkDefault [
            "hyprland"
            "gtk"
          ];
          "org.freedesktop.impl.portal.FileChooser" = [
            "nyx_files"
            "hyprland"
            "gtk"
          ];
        };
      })

      # Pulse shares live locations through GeoClue and keeps its database key in the
      # Secret Service.
      (lib.mkIf cfg.pulse.enable {
        services.geoclue2.enable = lib.mkDefault true;
      })

      # At login the Assistant's settings, abilities and browser, search and voice assets are
      # set up in the user's folders, as its install script does. The daemon starts once
      # the user enables it (`systemctl --user enable --now nyx-assistantd`); its language
      # model is Nyx AI Core's and its listening Nyx Voice's (`nyx-voice models fetch asr`).
      (lib.mkIf cfg.assistant.enable {
        systemd.user.services.nyx-assistant-setup = {
          description = "Set up Nyx Assistant's settings and abilities";
          wantedBy = [ "default.target" ];
          unitConfig.ConditionUser = "!@system";
          before = [ "nyx-assistantd.service" ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${nyxPkgs.nyx-assistant}/libexec/nyx-assistant-setup";
          };
        };
        systemd.user.services.nyx-assistantd = {
          overrideStrategy = "asDropin";
          wants = [ "nyx-assistant-setup.service" ];
          after = [ "nyx-assistant-setup.service" ];
        };
      })

      # Glimpse searches by meaning through Nyx AI Core now; the link to its old helper in
      # ~/.local/share/nyx-glimpse/runtime goes. Its panel reaches nyx-shell-qs through
      # share/nyx-shell/components in the system profile (nyx.shell).
      (lib.mkIf cfg.glimpse.enable {
        systemd.user.tmpfiles.rules = [ "r %h/.local/share/nyx-glimpse/runtime - - - - -" ];
      })

      # nyx-notifyd answers as the session's notification server and the Notification
      # Center shows the pop-ups (Nyx mode); there is no Omarchy shell to hand them to.
      (lib.mkIf cfg.notification-center.enable {
        systemd.user.services.nyx-notifyd.environment.NYX_NOTIFYD_MODE = "nyx";
      })

      # Settings asks polkit through the System Manager and cups-pk-helper. Its Sound page
      # talks to PipeWire through pactl, Sign-in & Security enrolls and reports through
      # nyx-authctl (the ways to sign in stay off until chosen there, through nyx.biometrics)
      # and Wi-Fi draws the network's QR code with qrencode.
      (lib.mkIf cfg.settings.enable {
        security.polkit.enable = true;
        environment.systemPackages = [
          # Only the command: PulseAudio's own daemon and autostart entry stay out.
          (pkgs.runCommand "pactl" { } "mkdir -p $out/bin; ln -s ${pkgs.pulseaudio}/bin/pactl $out/bin/pactl")
          nyxPkgs.nyx-biometrics
          # The QR code a phone scans to join the Wi-Fi network (Settings › Wi-Fi).
          pkgs.qrencode
        ];
      })

      # Settings adds and removes printers through cups-pk-helper, CUPS's polkit D-Bus service.
      (lib.mkIf (cfg.settings.enable && config.services.printing.enable) {
        environment.systemPackages = [ pkgs.cups-pk-helper ];
      })

      # Until the theme service picks wallpapers, the theme's default is shown.
      (lib.mkIf cfg.wallpapers.enable {
        environment.systemPackages = [ nyxPkgs.nyx-wallpapers ];
        environment.pathsToLink = [ "/share/backgrounds" ];
        systemd.user.services.nyx-wallpaper = {
          description = "Nyx wallpaper";
          partOf = [ "graphical-session.target" ];
          after = [ "graphical-session.target" ];
          wantedBy = [ "graphical-session.target" ];
          unitConfig.ConditionUser = "!@system";
          serviceConfig = {
            # The theme service's choice (the user's own, or the theme's default), else this.
            ExecStart = pkgs.writeShellScript "nyx-wallpaper" ''
              image=${nyxPkgs.nyx-wallpapers.defaults.${cfg.wallpapers.theme}}
              state=''${XDG_STATE_HOME:-$HOME/.local/state}/nyx/wallpaper
              if [ -r "$state" ]; then
                read -r chosen < "$state" || true
                [ -r "$chosen" ] && image=$chosen
              fi
              exec ${pkgs.swaybg}/bin/swaybg --mode fill --image "$image"
            '';
            Restart = "on-failure";
          };
        };
      })

      # The System Manager starts on its first call (D-Bus activation) and exits when idle.
      (lib.mkIf cfg.system.enable {
        environment.systemPackages = [ nyxPkgs.nyx-system ];
        security.polkit.enable = true;
        environment.etc."nyxos/system.toml".text = ''
          flake = "${cfg.system.flake}"
          host = "${cfg.system.host}"
        '';
        systemd.tmpfiles.rules = [ "d /etc/nyxos/overrides 0755 root root -" ];
        # The catalog, and the Nyx apps this system has, for Welcome, the Store and nyx-system.
        environment.pathsToLink = [ "/share/nyx" ];
        environment.etc."nyx/apps".text = lib.concatLines (
          lib.filter (name: cfg.${name}.enable) (lib.attrNames apps)
        );
        # Nyx apps people install for themselves: their session services, and trusted
        # like the system's once NyxOS's cache built them (checked at each sign-in and
        # after each profile change).
        systemd.user.generators.nyx-profile-units = profileUnits;
        systemd.user.services.nyx-trust-apps = {
          description = "Trust the Nyx apps in your Nix profile";
          wantedBy = [ "default.target" ];
          unitConfig = {
            ConditionUser = "!@system";
            ConditionPathExistsGlob = "%h/.nix-profile/share/applications/io.github.design_nexus.nyx.*|%h/.local/state/nix/profile/share/applications/io.github.design_nexus.nyx.*";
          };
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${pkgs.systemd}/bin/busctl --system call io.github.nyxos_project.System /io/github/nyxos_project/System io.github.nyxos_project.System1 TrustApps";
          };
        };
        systemd.services.nyx-system-manager = {
          description = "Nyx System Manager";
          # It runs the switch itself: stopping it mid-switch would cut the switch's
          # output and fail it halfway. A new version starts after it goes idle.
          restartIfChanged = false;
          path = [
            config.system.build.nixos-rebuild
            config.nix.package
            pkgs.curl
            # git and ssh-keygen check a stable update's release signature.
            pkgs.git
            pkgs.openssh
            # chpasswd, for passwords (they never go into the configuration).
            pkgs.shadow
            # Snapshots before and after a change, where NyxOS has them on.
            pkgs.snapper
          ];
          serviceConfig = {
            Type = "dbus";
            BusName = "io.github.nyxos_project.System";
            ExecStart = "${nyxPkgs.nyx-system}/bin/nyx-system-manager";
            StateDirectory = "nyx-system";
          };
        };
        # The daily run: what each person's update settings say (updates.system, .apps,
        # .tools, .firmware: off, check, notify or auto). Their own apps and tools
        # (profile, Flatpaks, mise, uv) install themselves when set to auto, the default,
        # at updates.install-at if set; the system and firmware only ever notify, once per
        # set of updates. It waits out metered connections unless allowed
        # (updates.check-on-metered) and does nothing when checks are off (updates.check).
        systemd.user.services.nyx-update-check = {
          description = "Check for NyxOS updates and install your own";
          unitConfig.ConditionUser = "!@system";
          # nix, flatpak, mise, uv and fwupdmgr, as the system and the person have them.
          path = [
            "%h/.nix-profile"
            "%h/.local/state/nix/profile"
            "/etc/profiles/per-user/%u"
            "/run/current-system/sw"
          ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${nyxPkgs.nyx-system}/bin/nyx-system update auto";
            Nice = 10;
            IOSchedulingClass = "idle";
          };
        };
        systemd.user.timers.nyx-update-check = {
          description = "Check for NyxOS updates daily";
          wantedBy = [ "timers.target" ];
          unitConfig.ConditionUser = "!@system";
          timerConfig = {
            OnStartupSec = "15min";
            OnUnitActiveSec = "1d";
            RandomizedDelaySec = "1h";
            Persistent = true;
          };
        };
        systemd.user.services.nyx-syncd = {
          description = "NyxOS encrypted Settings Sync";
          unitConfig.ConditionUser = "!@system";
          serviceConfig = {
            Type = "dbus";
            BusName = "io.github.design_nexus.nyx.SettingsSync1";
            ExecStart = "${nyxPkgs.nyx-system}/bin/nyx-syncd";
            NoNewPrivileges = true;
            PrivateTmp = true;
          };
        };
        systemd.user.services.nyx-automationd = {
          description = "NyxOS declarative workflow automation";
          wantedBy = [ "graphical-session.target" ];
          partOf = [ "graphical-session.target" ];
          after = [ "graphical-session.target" ];
          unitConfig.ConditionUser = "!@system";
          path = [ "/run/current-system/sw" ];
          serviceConfig = {
            Type = "dbus";
            BusName = "io.github.design_nexus.nyx.Automation1";
            ExecStart = "${nyxPkgs.nyx-system}/bin/nyx-automationd";
            Restart = "on-failure";
            RestartSec = 5;
          };
        };
        systemd.user.services."nyx-automation@" = {
          description = "Run NyxOS automation workflow %i";
          unitConfig.ConditionUser = "!@system";
          path = [
            "/run/current-system/sw"
            "%h/.nix-profile"
            "%h/.local/state/nix/profile"
          ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${nyxPkgs.nyx-system}/bin/nyx-system automation run %i --calendar --yes";
          };
        };
        systemd.user.services.nyx-powerd = {
          description = "NyxOS power profile, low-battery, and ambient-light monitor";
          wantedBy = [ "graphical-session.target" ];
          partOf = [ "graphical-session.target" ];
          after = [ "graphical-session.target" ];
          unitConfig.ConditionUser = "!@system";
          serviceConfig = {
            ExecStart = "${nyxPkgs.nyx-system}/bin/nyx-powerd";
            Restart = "on-failure";
            RestartSec = 5;
            NoNewPrivileges = true;
            PrivateTmp = true;
          };
        };
        systemd.user.services.nyx-configd = {
          description = "NyxOS unified Config1 settings coordinator";
          wantedBy = [ "graphical-session.target" ];
          partOf = [ "graphical-session.target" ];
          after = [ "graphical-session.target" ];
          unitConfig.ConditionUser = "!@system";
          path = [ "/run/current-system/sw" ];
          serviceConfig = {
            Type = "dbus";
            BusName = "io.github.design_nexus.nyx.Config1";
            ExecStart = "${nyxPkgs.nyx-system}/bin/nyx-configd";
            Restart = "on-failure";
            RestartSec = 5;
            NoNewPrivileges = true;
            PrivateTmp = true;
          };
        };
        systemd.user.services.nyx-sysinfod = {
          description = "NyxOS system telemetry, health, diagnostics and desktop-page service";
          unitConfig.ConditionUser = "!@system";
          path = [
            "/run/wrappers"
            "%h/.nix-profile"
            "%h/.local/state/nix/profile"
            "/etc/profiles/per-user/%u"
            "/run/current-system/sw"
          ];
          serviceConfig = {
            Type = "dbus";
            BusName = "io.github.design_nexus.nyx.SystemInfo1";
            ExecStart = "${nyxPkgs.nyx-system}/bin/nyx-sysinfod";
            Restart = "on-failure";
            RestartSec = 5;
            NoNewPrivileges = true;
            PrivateTmp = true;
          };
        };
        systemd.user.services.nyx-keep-awake = {
          description = "Keep NyxOS awake (inhibit idle sleep)";
          partOf = [ "graphical-session.target" ];
          unitConfig.ConditionUser = "!@system";
          serviceConfig = {
            ExecStart = "${config.systemd.package}/bin/systemd-inhibit --what=idle --who=NyxOS --why=Keep-awake ${pkgs.coreutils}/bin/sleep infinity";
          };
        };
        systemd.user.services.nyx-tailscale-receive = {
          description = "Receive files sent over Taildrop into ~/Downloads";
          partOf = [ "graphical-session.target" ];
          unitConfig = {
            ConditionUser = "!@system";
            ConditionPathExists = "/run/current-system/sw/bin/tailscale";
          };
          path = [ "/run/current-system/sw" ];
          serviceConfig = {
            ExecStart = "/run/current-system/sw/bin/tailscale file get --loop %h/Downloads";
            Restart = "on-failure";
            RestartSec = 10;
          };
        };
      })

      (lib.mkIf cfg.locker.enable {
        environment.systemPackages = [ nyxPkgs.nyx-locker ];
        # The password on its own: the other methods are their own services.
        security.pam.services.nyx-lock-password = {
          fprintAuth = false;
          u2fAuth = false;
        };
        environment.etc."nyx-locker/config.toml".text = ''
          methods = [${
            lib.concatMapStringsSep ", " (m: ''"${m}"'') (
              lib.optionals cfg.biometrics.enable (cfg.biometrics.surfaces.lock or [ ])
            )
          }]
        '';
      })

      (lib.mkIf cfg.prompt.enable {
        security.polkit.enable = true;
        services.dbus.packages = [ nyxPkgs.nyx-prompt ];
        systemd.user.services.nyx-prompt = {
          description = "Nyx Administrator Prompt (polkit agent)";
          wantedBy = [ "graphical-session.target" ];
          partOf = [ "graphical-session.target" ];
          after = [ "graphical-session.target" ];
          unitConfig.ConditionUser = "!@system";
          serviceConfig = {
            ExecStart = "${nyxPkgs.nyx-prompt}/bin/nyx-prompt";
            Restart = "on-failure";
            RestartSec = 2;
          };
        };
      })

      (lib.mkIf cfg.themes.enable {
        environment.systemPackages = [
          nyxPkgs.nyx-system
          nyxPkgs.nyx-theme
        ];
        # `import Nyx.Theme` in Quickshell components.
        environment.sessionVariables.QML_IMPORT_PATH = [ "/run/current-system/sw/share/nyx/qml" ];
        # io.github.design_nexus.nyx.Theme starts nyx-themed when a client calls it first
        # (its service file comes with nyx-system, from the system profile).
        programs.dconf.enable = true;
        systemd.user.services.nyx-themed = {
          description = "Nyx theme service (io.github.design_nexus.nyx.Theme)";
          partOf = [ "graphical-session.target" ];
          after = [ "graphical-session.target" ];
          wantedBy = [ "graphical-session.target" ];
          unitConfig.ConditionUser = "!@system";
          path = [
            config.programs.hyprland.package
            pkgs.dconf
            config.systemd.package
            # Redraws Umbra in the theme's colours.
            nyxPkgs.umbra-icons
          ];
          serviceConfig = {
            Type = "dbus";
            BusName = "io.github.design_nexus.nyx.Theme";
            ExecStart = "${nyxPkgs.nyx-system}/bin/nyx-themed";
            Restart = "on-failure";
            NoNewPrivileges = true;
            PrivateTmp = true;
          };
        };
      })

      # Switcher writes its shortcuts (~/.config/hypr/nyx-switcher.lua) as it starts; they
      # take over Alt+Tab and Super+Tab.
      (lib.mkIf cfg.switcher.enable {
        systemd.user.services.nyx-switcher.serviceConfig.ExecStartPre =
          "${nyxPkgs.nyx-switcher}/bin/nyx-switcher --integrate --force";
      })

      # Store installs Flathub apps with the user's flatpak.
      (lib.mkIf cfg.store.enable {
        services.flatpak.enable = true;
        xdg.portal.enable = lib.mkDefault true;
      })

      # The socket starts nyx-voiced on the first request.
      (lib.mkIf cfg.voice.enable {
        environment.systemPackages = [ nyxPkgs.nyx-voice ];
        systemd.packages = [ nyxPkgs.nyx-voice ];
        systemd.user.sockets.nyx-voiced = {
          overrideStrategy = "asDropin";
          wantedBy = [ "sockets.target" ];
          unitConfig.ConditionUser = "!@system";
        };
      })

      # The socket starts nyx-aid on the first request from an app. nyx-aid-openai.socket
      # (coding tools) is left to each user: Settings > AI enables it.
      (lib.mkIf cfg.ai.enable {
        environment.systemPackages = [ aiPackage ];
        systemd.packages = [ aiPackage ];
        systemd.user.sockets.nyx-aid = {
          overrideStrategy = "asDropin";
          wantedBy = [ "sockets.target" ];
          unitConfig.ConditionUser = "!@system";
        };
        # nvidia-smi and the like, for reading GPU memory.
        systemd.user.services.nyx-aid = {
          overrideStrategy = "asDropin";
          path = [
            "/run/wrappers"
            "/etc/profiles/per-user/%u"
            "/run/current-system/sw"
          ];
          serviceConfig = {
            OOMScoreAdjust = 300;
            ManagedOOMMemoryPressure = "kill";
          };
        };
        hardware.graphics.enable = lib.mkDefault true;
      })

      # The socket starts nyx-agentd on the first request (the app, the CLI, the AI Hub).
      # Agents run under holders in their own sessions: restarting the manager keeps them.
      (lib.mkIf cfg.agents.enable {
        systemd.user.sockets.nyx-agentd = {
          overrideStrategy = "asDropin";
          wantedBy = [ "sockets.target" ];
          unitConfig.ConditionUser = "!@system";
        };
        systemd.user.services.nyx-agentd = {
          overrideStrategy = "asDropin";
          path = [
            "/run/wrappers"
            "/etc/profiles/per-user/%u"
            "/run/current-system/sw"
          ];
        };
      })

      # The dock's swipe plugin, built for this Hyprland; the backend loads it.
      (lib.mkIf cfg.dock.enable {
        environment.etc."nyxos/hyprland-plugins/nyx-dock-swipe.so".source =
          "${nyxPkgs.nyx-dock-swipe}/lib/nyx-dock-swipe.so";
        systemd.user.services.nyx-dock-backend.environment.NYX_DOCK_SWIPE_PLUGIN =
          "/etc/nyxos/hyprland-plugins/nyx-dock-swipe.so";
      })

      (lib.mkIf cfg.accounts.enable {
        environment.systemPackages = [ nyxPkgs.nyx-accounts ];
      })

      # Passwords, Pulse and Online Accounts keep credentials in the Secret Service (oo7).
      (lib.mkIf cfg.secrets.enable {
        environment.systemPackages = [
          pkgs.oo7
          pkgs.oo7-server
        ];
        systemd.packages = [
          pkgs.oo7-server
          pkgs.oo7-portal
        ];
        systemd.user.services.oo7-daemon = {
          overrideStrategy = lib.mkDefault "asDropin";
          wantedBy = [ "default.target" ];
          partOf = [ "graphical-session.target" ];
          unitConfig.ConditionUser = lib.mkDefault "!@system";
        };
        xdg.portal.extraPortals = [ pkgs.oo7-portal ];
        xdg.portal.config.common."org.freedesktop.impl.portal.Secret" = lib.mkDefault [ "oo7-portal" ];
      })
    ]
  );
}
