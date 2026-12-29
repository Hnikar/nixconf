{ self, inputs, ... }:
{
  flake.nixosModules.niri =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      system = pkgs.stdenv.hostPlatform.system;
      packageName = "myNiri-${config.networking.hostName}";
      niriNotifyFocus = self.packages.${system}.niri-notify-focus;
    in
    {
      programs.niri = {
        enable = true;
        package = self.packages.${system}.${packageName};
      };

      systemd.user.services.niri-notify-focus = {
        description = "Focus source window on notification activation";
        wantedBy = [ "graphical-session.target" ];
        partOf = [ "graphical-session.target" ];
        after = [ "graphical-session.target" ];
        serviceConfig = {
          ExecStart = lib.getExe niriNotifyFocus;
          Restart = "on-failure";
          RestartSec = 5;
        };
      };
    };

  perSystem =
    {
      pkgs,
      lib,
      self',
      system,
      ...
    }:
    let
      pkgs-unstable = import inputs.nixpkgs-unstable {
        inherit system;
        config.allowUnfree = true;
      };

      niriTablet = pkgs.niri.overrideAttrs (previousAttrs: {
        pname = "niri-tablet";
        postPatch = (previousAttrs.postPatch or "") + ''
          for patch_file in ${inputs.niri-tablet}/pkg/*.patch; do
            echo "Applying $patch_file"
            patch -Np1 < "$patch_file"
          done
        '';
      });

      niriTabletOsk = pkgs.writeShellScriptBin "niri-osk" "#!/bin/sh\nexec ${lib.getExe pkgs.wvkbd} \"$@\"\n";

      niriNotifyFocus =
        let
          python = pkgs.python3.withPackages (ps: [
            ps.dbus-python
            ps.pygobject3
          ]);
          source = pkgs.fetchFromGitHub {
            owner = "Oaklight";
            repo = "niri-notify-focus";
            rev = "v0.2.1";
            hash = "sha256-POaBIo5k4ukVTuDxaVqnc2Z+D1wk0DB6ny6U1CbaCB4=";
          };
        in
        pkgs.stdenvNoCC.mkDerivation {
          pname = "niri-notify-focus";
          version = "0.2.1";
          src = source;
          nativeBuildInputs = [ pkgs.makeWrapper ];
          dontBuild = true;
          installPhase = ''
            install -Dm755 niri-notify-focus $out/libexec/niri-notify-focus
            makeWrapper ${python}/bin/python $out/bin/niri-notify-focus --add-flags $out/libexec/niri-notify-focus
            install -Dm644 LICENSE $out/share/licenses/niri-notify-focus/LICENSE
            install -Dm644 config.toml.example $out/share/doc/niri-notify-focus/config.toml.example
          '';
          meta = {
            description = "Focus source window on notification activation in niri";
            homepage = "https://github.com/Oaklight/niri-notify-focus";
            license = lib.licenses.mit;
            mainProgram = "niri-notify-focus";
            platforms = lib.platforms.linux;
          };
        };

      braveSmartDelay = lib.getExe (
        pkgs.writeShellScriptBin "brave-smart-delay" ''
          count=0
          while ! busctl --user status org.freedesktop.Notifications >/dev/null 2>&1; do
            if [ $count -ge 20 ]; then
              break # Give up after 10 seconds and just launch anyway
            fi
            sleep 0.5
            count=$((count+1))
          done

          exec ${lib.getExe pkgs.brave}
        ''
      );

      vesktopDelay = lib.getExe (
        pkgs.writeShellScriptBin "vesktop-delay" ''
          sleep 5
          exec ${lib.getExe pkgs-unstable.vesktop}
        ''
      );

      tsukuyomiMuteInput = lib.getExe (
        pkgs.writeShellScriptBin "mute-input" ''
          state_dir="''${XDG_RUNTIME_DIR:-/tmp}"
          state_file="$state_dir/niri-mute-input.last"
          now="$(${pkgs.coreutils}/bin/date +%s%3N)"
          last="$(${pkgs.coreutils}/bin/cat "$state_file" 2>/dev/null || echo 0)"

          if [ $((now - last)) -lt 700 ]; then
            exit 0
          fi

          echo "$now" > "$state_file"

          ${pkgs.wireplumber}/bin/wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle

          if ${pkgs.wireplumber}/bin/wpctl get-volume @DEFAULT_AUDIO_SOURCE@ | ${pkgs.gnugrep}/bin/grep -q '\[MUTED\]'; then
            ${pkgs.alsa-utils}/bin/amixer -q set Capture nocap || true
            ${pkgs.alsa-utils}/bin/amixer -q set Mic mute || true
            ${pkgs.alsa-utils}/bin/amixer -q set "Internal Mic" mute || true
          else
            ${pkgs.alsa-utils}/bin/amixer -q set Capture cap || true
            ${pkgs.alsa-utils}/bin/amixer -q set Mic unmute || true
            ${pkgs.alsa-utils}/bin/amixer -q set "Internal Mic" unmute || true
          fi
        ''
      );
      # window-rule {
      #   on-xdg-activate "focus"
      # };
      commonExtraConfig = ''
        window-rule {
          match app-id="steam" title="^notificationtoasts_\\d+_desktop$"
          default-floating-position x=10 y=10 relative-to="bottom-right"
          open-focused false
        };
        window-rule {
          match app-id="steam"
          open-on-workspace "main"
          open-maximized true
        };

        window-rule {
          match app-id="code"
          open-on-workspace "main"
          open-maximized true
        };

        window-rule {
          match title="Picture in picture"

          default-floating-position x=10 y=10 relative-to="bottom-right"

          open-floating true
          open-focused false

          default-column-width { proportion 0.25; }
          default-window-height { proportion 0.25; }
        };

        window-rule {
          match app-id="brave-browser"
          open-on-workspace "web"
          open-maximized true
        };
        window-rule {
          match app-id="brave-browser" title="^Brave$|^Notification$"
          open-maximized false
        };

        window-rule {
          match app-id="vesktop"
          open-on-workspace "social"
          open-maximized true
        };
        window-rule {
          match app-id="org.telegram.desktop"
          open-on-workspace "social"
          open-maximized true
        };
        window-rule {
          match app-id="cinny"
          open-on-workspace "social"
          open-maximized true
        };

        window-rule {
          match app-id="org.gnome.Fractal"
          open-on-workspace "social"
          open-maximized true
        };

        window-rule {
          match app-id="^[sS]potify$|^com\\.spotify\\.Client$"
          open-on-workspace "music"
          open-maximized true
        };

        recent-windows {
          // Pre-select the "Output" scope when switching windows.i
          binds {
            Alt+Tab         { next-window     scope="workspace"; }
            Alt+Shift+Tab   { previous-window scope="workspace"; }
            Alt+grave       { next-window     scope="output"; }
            Alt+Shift+grave { previous-window scope="output"; }
          }
        }
      '';

      mkNiri =
        {
          spawn-at-startup,
          extraConfig,
          extraBinds ? { },
          inputSettings ? { },
          monitorBinds ? { },
          package ? null,
        }:
        inputs.wrapper-modules.wrappers.niri.wrap {
          inherit pkgs;
          package =
            if package == null then
              (pkgs.extend inputs.niri.overlays.niri).niri-unstable
            else
              package;

          settings = {
            inherit spawn-at-startup;

            xwayland-satellite.path = lib.getExe pkgs.xwayland-satellite;

            input = {
              keyboard = {
                xkb = {
                  layout = "us,ru";
                  options = "grp:alt_shift_toggle";
                };
                repeat-rate = 40;
                repeat-delay = 250;
              };
            }
            // inputSettings;

            layout.gaps = 5;

            layout.focus-ring = {
              width = 2;
              active-color = "#fe8019";
            };

            prefer-no-csd = true;
            extraConfig = extraConfig + commonExtraConfig;

            binds = {
              # Terminal
              "Mod+Return".spawn-sh = lib.getExe pkgs.ghostty;
              #"Mod+Return".spawn-sh = lib.getExe pkgs.kitty;

              # Apps
              "Mod+E".spawn-sh = lib.getExe pkgs.nautilus;
              "Mod+B".spawn-sh = lib.getExe pkgs.brave;

              # Core
              "Mod+S".spawn-sh = "${lib.getExe pkgs.noctalia-shell} ipc call launcher toggle";
              "Mod+Space".spawn-sh = "${lib.getExe pkgs.noctalia-shell} ipc call controlCenter toggle";
              "Mod+Comma".spawn-sh = "${lib.getExe pkgs.noctalia-shell} ipc call settings toggle";
              "Mod+Q".close-window = { };

              # Window & Column Navigation
              ## Using Arrows
              "Mod+Left".focus-column-left = { };
              "Mod+Right".focus-column-right = { };
              "Mod+Up".focus-window-up = { };
              "Mod+Down".focus-window-down = { };

              ## Using Vi-keys (HJKL)
              # "Mod+H".focus-column-left = {};
              # "Mod+L".focus-column-right = {};
              # "Mod+K".focus-window-up = {};
              # "Mod+J".focus-window-down = {};

              "Mod+Home".focus-column-first = { };
              "Mod+End".focus-column-last = { };

              # Window & Column Movement
              "Mod+Ctrl+Left".move-column-left = { };
              "Mod+Ctrl+Right".move-column-right = { };
              "Mod+Ctrl+Up".move-window-up = { };
              "Mod+Ctrl+Down".move-window-down = { };

              "Mod+Ctrl+Shift+Down".move-column-to-workspace-down = { };
              "Mod+Ctrl+Shift+Up".move-column-to-workspace-up = { };

              "Mod+R".switch-preset-column-width = { };

              "Mod+BracketLeft".consume-or-expel-window-left = { };
              "Mod+BracketRight".consume-or-expel-window-right = { };

              # "Mod+Ctrl+H".move-column-left = {};
              # "Mod+Ctrl+L".move-column-right = {};
              # "Mod+Ctrl+K".move-window-up = {};
              # "Mod+Ctrl+J".move-window-down = {};

              # Move to Workspace
              "Mod+Ctrl+1".move-column-to-workspace = 1;
              "Mod+Ctrl+2".move-column-to-workspace = 2;
              "Mod+Ctrl+3".move-column-to-workspace = 3;
              "Mod+Ctrl+4".move-column-to-workspace = 4;
              "Mod+Ctrl+5".move-column-to-workspace = 5;
              "Mod+Ctrl+6".move-column-to-workspace = 6;
              "Mod+Ctrl+7".move-column-to-workspace = 7;
              "Mod+Ctrl+8".move-column-to-workspace = 8;
              "Mod+Ctrl+9".move-column-to-workspace = 9;

              "Mod+Shift+1".move-window-to-workspace = 1;
              "Mod+Shift+2".move-window-to-workspace = 2;
              "Mod+Shift+3".move-window-to-workspace = 3;
              "Mod+Shift+4".move-window-to-workspace = 4;
              "Mod+Shift+5".move-window-to-workspace = 5;
              "Mod+Shift+6".move-window-to-workspace = 6;
              "Mod+Shift+7".move-window-to-workspace = 7;
              "Mod+Shift+8".move-window-to-workspace = 8;
              "Mod+Shift+9".move-window-to-workspace = 9;

              # Monitor Navigation
              "Mod+Shift+Left".focus-monitor-left = { };
              "Mod+Shift+Right".focus-monitor-right = { };
              #"Mod+Shift+Up".focus-monitor-up = {};
              #"Mod+Shift+Down".focus-monitor-down = {};

              "Mod+Shift+Ctrl+Left".move-column-to-monitor-left = { };
              "Mod+Shift+Ctrl+Right".move-column-to-monitor-right = { };

              #  Layout & Window Modes
              "Mod+F".maximize-column = { };
              "Mod+Shift+F".fullscreen-window = { };
              "Mod+M".maximize-window-to-edges = { };
              "Mod+C".center-column = { };
              "Mod+Minus".set-column-width = "-10%"; # # хз 25 или 10
              "Mod+Equal".set-column-width = "+10%";
              "Mod+Shift+Minus".set-window-height = "-10%";
              "Mod+Shift+Equal".set-window-height = "+10%";

              "Mod+T".toggle-window-floating = { };
              "Mod+W".toggle-column-tabbed-display = { };
              "Mod+O".toggle-overview = { };

              "Mod+Shift+T".switch-focus-between-floating-and-tiling = { };

              # Workspace Management
              "Mod+1".focus-workspace = 1;
              "Mod+2".focus-workspace = 2;
              "Mod+3".focus-workspace = 3;
              "Mod+4".focus-workspace = 4;
              "Mod+5".focus-workspace = 5;
              "Mod+6".focus-workspace = 6;
              "Mod+7".focus-workspace = 7;
              "Mod+8".focus-workspace = 8;
              "Mod+9".focus-workspace = 9;
              "Mod+Tab".focus-workspace-previous = { };

              "Mod+Shift+Up".focus-workspace-up = { };
              "Mod+Shift+Down".focus-workspace-down = { };

              # Scroll Navigation
              "Mod+Shift+WheelScrollDown".focus-column-left = { };
              "Mod+Shift+WheelScrollUp".focus-column-right = { };

              ## Horizontal Scroll Navigation
              "Mod+WheelScrollLeft".focus-column-left = { };
              "Mod+WheelScrollRight".focus-column-right = { };

              "Mod+Ctrl+WheelScrollLeft".focus-monitor-left = { };
              "Mod+Ctrl+WheelScrollRight".focus-monitor-right = { };

              "Mod+WheelScrollDown".focus-workspace-down = { };
              "Mod+WheelScrollUp".focus-workspace-up = { };

              # Screenshots
              "Print".screenshot = { };
              "Ctrl+Print".screenshot-screen = { };
              "Alt+Print".screenshot-window = { };

              # Misc
              "Mod+Shift+Escape".show-hotkey-overlay = { };
              #"Mod+Shift+P".power-off-monitors = {};
              "Ctrl+Alt+Delete".quit = { };
              "Super+Shift+Q".spawn-sh = "${lib.getExe pkgs.noctalia-shell} ipc call sessionMenu toggle";

              # Media
              "XF86AudioRaiseVolume".spawn-sh = "${lib.getExe pkgs.noctalia-shell} ipc call volume increase";
              "XF86AudioLowerVolume".spawn-sh = "${lib.getExe pkgs.noctalia-shell} ipc call volume decrease";
              "XF86AudioMute".spawn-sh = "${lib.getExe pkgs.noctalia-shell} ipc call volume muteOutput";

              # Media Player Controls
              "XF86AudioPlay".spawn-sh = "${lib.getExe pkgs.playerctl} play-pause";
              "XF86AudioNext".spawn-sh = "${lib.getExe pkgs.playerctl} next";
              "XF86AudioPrev".spawn-sh = "${lib.getExe pkgs.playerctl} previous";

              # Brightness
              #"XF86MonBrightnessUp".spawn-sh = "${lib.getExe pkgs.noctalia-shell} ipc call brightness increase";
              #"XF86MonBrightnessDown".spawn-sh = "${lib.getExe pkgs.noctalia-shell} ipc call brightness decrease";
            }
            // extraBinds
            // monitorBinds;
          };
        };
    in
    {
      packages.niri-notify-focus = niriNotifyFocus;

      packages.myNiri-Amaterasu = mkNiri {
        spawn-at-startup = [
          (lib.getExe pkgs.noctalia-shell)
          braveSmartDelay
          "spotify"
          vesktopDelay
          (lib.getExe pkgs.telegram-desktop)
          (lib.getExe pkgs.fractal)
        ];

        extraConfig = ''
          workspace "web" {
            open-on-output "DP-1"
          };
          workspace "main" {
            open-on-output "DP-1"
          };
          workspace "social" {
            open-on-output "DP-3"
          };
          workspace "music" {
            open-on-output "DP-3"
          };

          output "DP-1" {
            mode "2560x1440@164.999"
            position x=0 y=0
          };

          output "DP-3" {
            transform "90"
            position x=2560 y=-240
          };
        '';

        monitorBinds = {
          "Mod+Alt+1".focus-monitor = "DP-1";
          "Mod+Alt+2".focus-monitor = "DP-3";
        };
      };

      packages.myNiri-Tsukuyomi = mkNiri {
        package = niriTablet;

        spawn-at-startup = [
          (lib.getExe pkgs.noctalia-shell)
          braveSmartDelay
        ];

        extraConfig = ''
          workspace "web" {
            open-on-output "eDP-1"
          };

          output "eDP-1" {
            mode "1920x1080@60.001"
          };

          gestures {
            show-touch-points "gestures"

            touchscreen-swipe {
              fingers 3
              horizontal-swipe "move-view"

              tap { maximize-column; }
              tap-more { toggle-overview; }
              swipe-more-down { close-window; }
              swipe-more-up { fullscreen-window; }

              hold {
                left { move-column-left; }
                right { move-column-right; }
                up { move-window-to-workspace-up; }
                down { move-window-to-workspace-down; }
              }
            }

            touchscreen-edge-swipe {
              bottom { spawn "${lib.getExe niriTabletOsk}" "toggle"; }
              top { toggle-overview; }
              left { focus-column-left; }
              right { focus-column-right; }
            }
          }
        '';

        inputSettings = {
          touchpad = {
            natural-scroll = _: { };
            tap = _: { };
          };
        };

        extraBinds = {
          "XF86AudioMicMute".spawn-sh = tsukuyomiMuteInput;
          "XF86MonBrightnessUp".spawn-sh = "${lib.getExe pkgs.noctalia-shell} ipc call brightness increase";
          "XF86MonBrightnessDown".spawn-sh = "${lib.getExe pkgs.noctalia-shell} ipc call brightness decrease";
        };
      };
    };
}
