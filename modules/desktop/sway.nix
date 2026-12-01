# Sway desktop (SwayFX: Sway plus rounded corners and dimmed inactive windows), opaque on
# a black background: greetd + tuigreet to log in, waybar, foot, fuzzel, swaync, swayosd,
# swaylock-effects. The system side brings the session (PAM for swaylock, polkit, portals), the
# greeter and audio; the user side brings the config. Colors and fonts come from Stylix
# (modules/desktop/stylix.nix), which both sides need: this file only adds shape and behaviour.
{
  flake.modules.nixos.sway =
    { lib, pkgs, ... }:
    let
      # ANSI names: Stylix maps them onto the palette on the console (blue is base0D, the accent).
      greeterTheme = "border=blue;title=blue;greet=gray;text=gray;prompt=blue;input=white;time=magenta;action=darkgray;button=blue";

      # How a login starts sway (the greeter's --cmd, a host's autologin): its output goes to the
      # journal (`journalctl -t sway`), not to a TTY nobody reads.
      swaySession = pkgs.writeShellApplication {
        name = "sway-session";
        runtimeInputs = [ pkgs.systemd ];
        text = "exec systemd-cat -t sway sway";
      };
    in
    {
      programs.sway = {
        enable = true;
        package = pkgs.swayfx;
        wrapperFeatures.gtk = true;
        # Everything else is home-manager's: no foot/dmenu/swayidle from the NixOS module.
        extraPackages = [ ];
      };

      environment.systemPackages = [ swaySession ];

      # Remembers the user, so a login is just the password.
      services.greetd = {
        enable = true;
        settings.default_session.command = lib.concatStringsSep " " [
          "${pkgs.tuigreet}/bin/tuigreet"
          "--remember --asterisks --time --time-format '%A %d %B  %H:%M'"
          "--width 60 --window-padding 2 --container-padding 2"
          "--theme '${greeterTheme}'"
          "--cmd ${lib.getExe swaySession}"
        ];
      };

      security.rtkit.enable = true;
      services.pipewire = {
        enable = true;
        alsa.enable = true;
        pulse.enable = true;
        wireplumber.enable = true;
      };

      # GTK apps read their settings from dconf.
      programs.dconf.enable = true;

      # USB drives mounted from the session (udiskie), Bluetooth pairing from the bar (blueman).
      services.udisks2.enable = true;
      services.blueman.enable = true;
    };

  flake.modules.homeManager.sway =
    {
      config,
      pkgs,
      lib,
      osConfig,
      ...
    }:
    let
      mod = "Mod4";
      xkb = osConfig.services.xserver.xkb;
      c = config.lib.stylix.colors.withHashtag;
      col = config.lib.stylix.colors; # hex without '#', for swaylock
      fonts = config.stylix.fonts;

      # Shape shared by windows, bar, launcher and notifications.
      gaps = {
        inner = 8;
        outer = 2;
      };
      edge = gaps.inner + gaps.outer; # screen edge to window edge, the bar lines up on it
      border = 2;
      radius = 16;
      r = toString radius;

      # Nerd Font icon from its code point: keeps this file ASCII-only. JSON spells code points past
      # U+FFFF (Material Design icons) as a UTF-16 surrogate pair.
      glyph =
        code:
        let
          n = lib.fromHexString code;
          hex = i: lib.toLower (lib.toHexString i);
        in
        builtins.fromJSON (
          if n < 65536 then
            ''"\u${code}"''
          else
            ''"\u${hex (55296 + (n - 65536) / 1024)}\u${hex (56320 + lib.mod (n - 65536) 1024)}"''
        );
      # Between an icon and its value: an em space. Plain spaces are narrow in Inter and Nerd Font
      # icons overflow to their right, so two of them still read as glued.
      gap = glyph "2003";
      # Half that after the narrow icons (bolt, plug), which do not overflow.
      gapNarrow = glyph "2002";

      # The Wi-Fi and Bluetooth menus: fuzzel as a small list in the top-right corner, placed exactly
      # like a window (the same gap below the bar and from the screen's edge), as tall as its
      # content, the menu's icon as prompt.
      # Named `fuzzel` because networkmanager_dmenu goes by the binary's name to add --password, and
      # drops any --prompt from its command: the prompt rides in BAR_MENU_PROMPT instead. The
      # y-margin counts from the bar's exclusive zone, not from the screen's top.
      barMenu = "${pkgs.writeShellScriptBin "fuzzel" ''
        exec ${lib.getExe pkgs.fuzzel} --dmenu --anchor top-right --width 32 --lines 12 \
          --minimal-lines --x-margin ${toString edge} --y-margin ${toString edge} \
          --prompt "''${BAR_MENU_PROMPT:-> }" "$@"
      ''}/bin/fuzzel";
      # Wi-Fi only: Bluetooth has its own menu, and this laptop has no WWAN modem.
      # Shaped like bzmenu's: the networks and a rescan on top, everything else in a Settings submenu.
      networkmanagerDmenu =
        let
          settingsSubmenu = pkgs.writeText "settings-submenu.py" (
            lib.concatMapStrings (line: "    ${line}\n") [
              ''rescan = [a for a in other_actions if a.name == "Rescan WiFi Networks"]''
              "settings = [a for a in other_actions if a not in rescan] + saved_actions"
              "for a in rescan: a.name = \"${glyph "f021"}    Scan for Networks\""
              ''other_actions = rescan + [Action("${glyph "f013"}    Settings", lambda: get_selection(settings)())]''
              "saved_actions = []"
            ]
          );
        in
        pkgs.networkmanager_dmenu.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            substituteInPlace networkmanager_dmenu \
              --replace-fail "    if bluetooth_enabled is not None:" "    if False:" \
              --replace-fail 'return [Action(f"{wwan_action} WWAN", toggle_wwan, not wwan_enabled)]' "return []" \
              --replace-fail "    actions = combine_actions(" "$(cat ${settingsSubmenu})"$'\n'"    actions = combine_actions("
          '';
        });
      wifiMenu = "BAR_MENU_PROMPT='${glyph "f1eb"}${gap}' ${lib.getExe networkmanagerDmenu}";
      bluetoothMenu = lib.concatStringsSep " " [
        "BAR_MENU_PROMPT='${glyph "f293"}${gap}' ${lib.getExe pkgs.bzmenu}"
        "--launcher custom --launcher-command \"${barMenu} --placeholder '{hint}'\""
        "--spaces 4 --interactive"
      ];

      swaymsg = "${osConfig.programs.sway.package}/bin/swaymsg";
      swayosd = "${config.services.swayosd.package}/bin/swayosd-client";
      brightnessctl = lib.getExe pkgs.brightnessctl;
      playerctl = lib.getExe pkgs.playerctl;
      swaync-client = "${config.services.swaync.package}/bin/swaync-client";
      # Idle, sleep and the keys can all ask for a lock: a second swaylock would only fail.
      lockCmd = "${pkgs.procps}/bin/pgrep -x swaylock >/dev/null || ${lib.getExe config.programs.swaylock.package} -f";

      screenshot = pkgs.writeShellApplication {
        name = "screenshot";
        runtimeInputs = with pkgs; [
          grim
          slurp
          wl-clipboard
          libnotify
          swappy
          coreutils
        ];
        text = ''
          dir="''${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
          mkdir -p "$dir"
          file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"

          case "''${1:-region}" in
            region)
              grim -g "$(slurp -d)" - | wl-copy --type image/png
              notify-send -a Screenshot -t 2000 "Screenshot" "Region copied to clipboard"
              ;;
            screen)
              grim "$file"
              wl-copy --type image/png < "$file"
              notify-send -a Screenshot -t 3000 -i "$file" "Screenshot" "Saved to $file"
              ;;
            edit)
              grim -g "$(slurp -d)" - | swappy -f -
              ;;
            *)
              echo "usage: screenshot [region|screen|edit]" >&2
              exit 1
              ;;
          esac
        '';
      };

      clipboard = pkgs.writeShellApplication {
        name = "clipboard-picker";
        runtimeInputs = with pkgs; [
          cliphist
          fuzzel
          wl-clipboard
        ];
        text = ''
          cliphist list | fuzzel --dmenu --prompt "Clipboard > " | cliphist decode | wl-copy
        '';
      };

      # GPU load for waybar, root-free: i915 counts the time the GPU spends in RC6 (power-gated idle),
      # load is the rest of the interval. One JSON line every 2 s for a continuous custom module.
      # shortcut: "awake" is not "fully busy", so it reads high on light work; intel_gpu_top would be
      # exact but needs CAP_PERFMON.
      gpuLoad = pkgs.writeShellApplication {
        name = "waybar-gpu-load";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          rc6=$(echo /sys/class/drm/card*/gt/gt0/rc6_residency_ms)
          [ -r "$rc6" ] || { echo "{\"text\": \"n/a\"}"; exit 0; }
          read -r idle0 < "$rc6"; t0=$(date +%s%3N)
          while sleep 2; do
            read -r idle1 < "$rc6"; t1=$(date +%s%3N)
            load=$(( 100 - 100 * (idle1 - idle0) / (t1 - t0) ))
            [ "$load" -lt 0 ] && load=0
            echo "{\"text\": \"$load%\", \"tooltip\": \"GPU awake $load% of the time\", \"percentage\": $load}"
            idle0=$idle1; t0=$t1
          done
        '';
      };

      powermenu = pkgs.writeShellApplication {
        name = "powermenu";
        runtimeInputs = [ pkgs.fuzzel ];
        text = ''
          choice=$(printf '%s\n' \
            "${glyph "f023"}   Lock" \
            "${glyph "f186"}   Suspend" \
            "${glyph "f08b"}   Logout" \
            "${glyph "f021"}   Reboot" \
            "${glyph "f011"}   Shutdown" \
            | fuzzel --dmenu --prompt "Power > " --lines 5 --width 22) || exit 0

          case "$choice" in
            *Lock)     ${lockCmd} ;;
            *Suspend)  systemctl suspend ;;
            *Logout)   ${swaymsg} exit ;;
            *Reboot)   systemctl reboot ;;
            *Shutdown) systemctl poweroff ;;
          esac
        '';
      };

      # SwayFX-only directives: stock sway would refuse them, hence extraConfig and checkConfig off.
      # No blur, no shadows: everything is opaque on pure black, they would have nothing to show.
      swayfxConfig = ''
        corner_radius ${r}

        default_dim_inactive 0.25
        dim_inactive_colors.unfocused #000000FF
        dim_inactive_colors.urgent ${c.base08}FF

        titlebar_separator disable
      '';
    in
    {
      home.packages = [
        pkgs.wl-clipboard
        pkgs.pavucontrol
        pkgs.networkmanagerapplet
        screenshot
        clipboard
        powermenu
      ];

      stylix.icons = {
        enable = true;
        package = pkgs.papirus-icon-theme;
        dark = "Papirus-Dark";
        light = "Papirus-Light";
      };

      wayland.windowManager.sway = {
        enable = true;
        # The system's sway (programs.sway): its wrapper and PAM setup.
        package = null;
        checkConfig = false;
        config = {
          modifier = mod;
          terminal = "foot";
          menu = "fuzzel";
          input = {
            # The keyboard is the host's (modules/hosts/*.nix): layout and, where it sets one,
            # variant. An empty variant has to stay absent, sway refuses `xkb_variant ""`.
            "type:keyboard" = {
              xkb_layout = xkb.layout;
              repeat_delay = "280";
              repeat_rate = "40";
            }
            // lib.optionalAttrs (xkb.variant != "") { xkb_variant = xkb.variant; };
            "type:touchpad" = {
              tap = "enabled";
              natural_scroll = "enabled";
              dwt = "enabled";
              middle_emulation = "enabled";
            };
          };
          gaps = gaps // {
            smartGaps = false;
          };
          window = {
            titlebar = false;
            inherit border;
            commands = [
              {
                criteria.app_id = ".*";
                command = "inhibit_idle fullscreen";
              }
            ];
          };
          floating = {
            titlebar = false;
            inherit border;
            criteria = [
              { app_id = "org.pulseaudio.pavucontrol"; }
              { app_id = "nm-connection-editor"; }
              { app_id = "swappy"; }
              { app_id = ".blueman-manager-wrapped"; }
              { title = "Picture-in-Picture"; }
            ];
          };
          workspaceAutoBackAndForth = true;
          # Sway opens on the first workspace its bindings name, and home-manager sorts them: Mod4+0
          # (workspace 10) comes first. Must match the binding's command exactly.
          defaultWorkspace = "workspace number 1";
          # waybar runs as a systemd user unit (below), not as a sway bar.
          bars = [ ];
          # No wallpaper: a plain black background, and every surface opaque.
          output."*".bg = "#000000 solid_color";
          startup = [ { command = "nm-applet --indicator"; } ];
          keybindings = lib.mkOptionDefault {
            "${mod}+Escape" = "exec ${lockCmd}";
            "${mod}+Shift+e" = "exec ${lib.getExe powermenu}";
            "${mod}+c" = "exec ${lib.getExe clipboard}";
            "${mod}+n" = "exec ${swaync-client} -t -sw";
            "${mod}+Tab" = "workspace back_and_forth";

            "Print" = "exec ${lib.getExe screenshot} region";
            "Shift+Print" = "exec ${lib.getExe screenshot} screen";
            "${mod}+Print" = "exec ${lib.getExe screenshot} edit";

            # On-screen display for volume and brightness; --locked keeps them on the lock screen.
            "--locked XF86AudioRaiseVolume" = "exec ${swayosd} --output-volume raise";
            "--locked XF86AudioLowerVolume" = "exec ${swayosd} --output-volume lower";
            "--locked XF86AudioMute" = "exec ${swayosd} --output-volume mute-toggle";
            "--locked XF86AudioMicMute" = "exec ${swayosd} --input-volume mute-toggle";
            "--locked XF86MonBrightnessUp" = "exec ${swayosd} --brightness raise";
            "--locked XF86MonBrightnessDown" = "exec ${swayosd} --brightness lower";
            "--locked XF86AudioPlay" = "exec ${playerctl} play-pause";
            "--locked XF86AudioNext" = "exec ${playerctl} next";
            "--locked XF86AudioPrev" = "exec ${playerctl} previous";
          };
        };
        extraConfig = ''
          bindgesture swipe:3:right workspace prev
          bindgesture swipe:3:left workspace next

          ${swayfxConfig}
        '';
      };

      # Dim, lock 1 min later, screen off, always lock before suspending.
      services.swayidle = {
        enable = true;
        timeouts = [
          {
            # Relative, with a floor: an absolute value would brighten an already dim screen.
            timeout = 240;
            command = "${brightnessctl} -s -n 1 set 60%-";
            resumeCommand = "${brightnessctl} -r";
          }
          {
            timeout = 300;
            command = lockCmd;
          }
          {
            timeout = 330;
            command = "${swaymsg} 'output * power off'";
            resumeCommand = "${swaymsg} 'output * power on'";
          }
        ];
        events = {
          before-sleep = lockCmd;
          lock = lockCmd;
        };
      };

      # Blurred screenshot of the desktop, clock and ring in the palette. Stylix's target is
      # written for plain swaylock, these keys are swaylock-effects'.
      stylix.targets.swaylock.enable = false;
      programs.swaylock = {
        enable = true;
        package = pkgs.swaylock-effects;
        settings =
          let
            transparent = "00000000";
          in
          {
            screenshots = true;
            effect-blur = "12x5";
            effect-vignette = "0.3:0.6";
            fade-in = 0.2;

            clock = true;
            timestr = "%H:%M";
            datestr = "%A %d %B";
            font = fonts.sansSerif.name;
            font-size = 28;

            indicator = true;
            indicator-radius = 120;
            indicator-thickness = 6;
            # Enter on an empty field is how the fingerprint is asked for (PAM, where fprintd is on).
            ignore-empty-password = false;
            show-failed-attempts = true;

            color = col.base00;
            inside-color = "${col.base00}aa";
            inside-clear-color = "${col.base00}aa";
            inside-ver-color = "${col.base00}aa";
            inside-wrong-color = "${col.base00}aa";
            ring-color = "${col.base02}dd";
            ring-clear-color = col.base0A;
            ring-ver-color = col.base0D;
            ring-wrong-color = col.base08;
            key-hl-color = col.base0D;
            bs-hl-color = col.base08;
            text-color = col.base05;
            text-clear-color = col.base05;
            text-ver-color = col.base05;
            text-wrong-color = col.base08;
            line-color = transparent;
            line-clear-color = transparent;
            line-ver-color = transparent;
            line-wrong-color = transparent;
            separator-color = transparent;
          };
      };

      services.swayosd.enable = true;
      # Asks for the password when an app needs privileges (mounting, fprintd-enroll…): without an
      # agent in the session, such actions just fail.
      services.polkit-gnome.enable = true;
      xdg.configFile."networkmanager-dmenu/config.ini".text = lib.generators.toINI { } {
        dmenu = {
          dmenu_command = barMenu;
          active_chars = "${glyph "f00c"}${gapNarrow}";
          # Signal from none to full.
          wifi_icons = lib.concatMapStrings glyph [
            "f092f"
            "f091f"
            "f0922"
            "f0925"
            "f0928"
          ];
          format = "{icon}${gap}{name}";
          compact = true;
        };
        dmenu_passphrase.obscure = true;
      };

      services.udiskie = {
        enable = true;
        tray = "never";
      };
      # Warmer screen after sunset, at Paris's.
      services.wlsunset = {
        enable = true;
        latitude = 48.9;
        longitude = 2.3;
      };
      services.cliphist.enable = true;

      programs.foot = {
        enable = true;
        settings = {
          main.pad = "14x12 center";
          cursor = {
            style = "beam";
            blink = "yes";
          };
          mouse.hide-when-typing = "yes";
          # Alt sits where Cmd does on a Mac keyboard: Alt+C/V copy and paste, as the owner's hands
          # expect (fish's own Alt+V gives way).
          key-bindings = {
            clipboard-copy = "Control+Shift+c Mod1+c";
            clipboard-paste = "Control+Shift+v Mod1+v";
          };
        };
      };

      programs.fuzzel = {
        enable = true;
        settings = {
          main = {
            terminal = "foot -e";
            layer = "overlay";
            icon-theme = config.stylix.icons.dark;
            width = 42;
            lines = 9;
            horizontal-pad = 20;
            vertical-pad = 14;
            inner-pad = 8;
          };
          border = {
            width = border;
            inherit radius;
          };
        };
      };

      # Notifications with a history panel and do-not-disturb (waybar bell, Mod+n), styled by Stylix.
      services.swaync = {
        enable = true;
        settings = {
          positionX = "right";
          positionY = "top";
          layer = "overlay";
          control-center-layer = "top";
          control-center-margin-top = edge;
          control-center-margin-right = edge;
          control-center-margin-bottom = edge;
          notification-window-width = 380;
          timeout = 5;
          timeout-low = 3;
          timeout-critical = 0;
          fit-to-screen = true;
          widgets = [
            "title"
            "dnd"
            "notifications"
          ];
        };
      };

      # Floating "pills" over a transparent bar. Styled here
      # rather than by Stylix's target, with the same palette.
      stylix.targets.waybar.enable = false;
      programs.waybar = {
        enable = true;
        systemd.enable = true;
        settings.main = {
          layer = "top";
          position = "top";
          height = 34;
          margin-top = edge;
          margin-left = edge;
          margin-right = edge;
          spacing = 0;

          modules-left = [
            "sway/workspaces"
            "sway/mode"
          ];
          modules-center = [ "clock" ];
          # One small pill per category, styled like the left and centre ones.
          modules-right = [
            "group/system"
            "group/connection"
            "group/hardware"
            "group/session"
          ];
          # Groups stack vertically unless told otherwise.
          "group/system" = {
            orientation = "horizontal";
            modules = [
              "cpu"
              "memory"
              "custom/gpu"
            ];
          };
          "group/connection" = {
            orientation = "horizontal";
            modules = [
              "network"
              "bluetooth"
            ];
          };
          "group/hardware" = {
            orientation = "horizontal";
            modules = [
              "wireplumber"
              "backlight"
              "power-profiles-daemon"
              "battery"
            ];
          };
          "group/session" = {
            orientation = "horizontal";
            modules = [
              "tray"
              "idle_inhibitor"
              "custom/notification"
              "custom/power"
            ];
          };

          "sway/workspaces" = {
            all-outputs = true;
            format = "{name}";
          };

          # A permanent mini top; a click opens the real one.
          cpu = {
            interval = 2;
            format = "${glyph "f4bc"}${gap}{usage}%";
            on-click = "foot -e btop";
          };
          memory = {
            interval = 5;
            format = "${glyph "efc5"}${gap}{percentage}%";
            tooltip-format = "{used:0.1f} / {total:0.1f} GiB";
            on-click = "foot -e btop";
          };
          "custom/gpu" = {
            exec = lib.getExe gpuLoad;
            return-type = "json";
            format = "${glyph "f1b2"}${gap}{}";
            on-click = "foot -e btop";
          };

          "custom/notification" = {
            format = "{icon}";
            format-icons = {
              notification = "${glyph "f0f3"}<sup>${glyph "f111"}</sup>";
              none = glyph "f0f3";
              dnd-notification = "${glyph "f1f6"}<sup>${glyph "f111"}</sup>";
              dnd-none = glyph "f1f6";
              inhibited-notification = "${glyph "f0f3"}<sup>${glyph "f111"}</sup>";
              inhibited-none = glyph "f0f3";
              dnd-inhibited-notification = "${glyph "f1f6"}<sup>${glyph "f111"}</sup>";
              dnd-inhibited-none = glyph "f1f6";
            };
            return-type = "json";
            exec = "${swaync-client} -swb";
            on-click = "${swaync-client} -t -sw";
            on-click-right = "${swaync-client} -d -sw";
            escape = true;
            tooltip = false;
          };

          clock = {
            format = "{:%H:%M}";
            format-alt = "{:%A %d %B  %H:%M}";
            tooltip-format = "<tt><small>{calendar}</small></tt>";
            calendar = {
              mode = "month";
              on-scroll = 1;
              format.today = "<span color='${c.base0D}'><b><u>{}</u></b></span>";
            };
          };

          tray = {
            icon-size = 15;
            spacing = 10;
          };

          idle_inhibitor = {
            format = "{icon}";
            format-icons = {
              activated = glyph "f06e";
              deactivated = glyph "f070";
            };
            tooltip-format-activated = "Staying awake";
            tooltip-format-deactivated = "Idle allowed";
          };

          network = {
            format-wifi = glyph "f1eb";
            format-ethernet = glyph "f0e8";
            format-disconnected = glyph "f127";
            format-disabled = glyph "f127";
            tooltip-format-wifi = "{essid} · {signalStrength}%\n{ipaddr}";
            tooltip-format-ethernet = "{ifname}\n{ipaddr}";
            tooltip-format-disconnected = "Disconnected";
            # Wi-Fi and Bluetooth pick from fuzzel, like the launcher; the full tools on right click.
            on-click = wifiMenu;
            on-click-right = "foot -e nmtui";
          };

          power-profiles-daemon = {
            format = "{icon}";
            tooltip-format = "{profile}";
            format-icons = {
              power-saver = glyph "f06c";
              balanced = glyph "f24e";
              performance = glyph "f0e7";
            };
          };

          bluetooth = {
            format = glyph "f293";
            format-connected = "${glyph "f293"} {num_connections}";
            format-off = "";
            format-disabled = "";
            tooltip-format-connected = "{device_enumerate}";
            tooltip-format-enumerate-connected = "{device_alias}";
            on-click = bluetoothMenu;
            on-click-right = "blueman-manager";
          };

          wireplumber = {
            format = "{icon}${gap}{volume}%";
            format-muted = "${glyph "f026"}${gap}muted";
            format-icons = [
              (glyph "f027")
              (glyph "f028")
            ];
            scroll-step = 5;
            on-click = "pavucontrol";
            on-click-right = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
          };

          backlight = {
            format = "{icon}${gap}{percent}%";
            format-icons = [ (glyph "f185") ];
          };

          battery = {
            states = {
              warning = 25;
              critical = 10;
            };
            format = "{icon}${gap}{capacity}%";
            format-charging = "${glyph "f0e7"}${gapNarrow}{capacity}%";
            format-plugged = "${glyph "f1e6"}${gapNarrow}{capacity}%";
            format-icons = map glyph [
              "f244"
              "f243"
              "f242"
              "f241"
              "f240"
            ];
            tooltip-format = "{timeTo}";
          };

          "custom/power" = {
            format = glyph "f011";
            tooltip = false;
            on-click = lib.getExe powermenu;
          };
        };

        style = ''
          @define-color bg      ${c.base00};
          @define-color muted   ${c.base03};
          @define-color fg      ${c.base05};
          @define-color accent  ${c.base0D};
          @define-color red     ${c.base08};
          @define-color yellow  ${c.base0A};

          * {
            font-family: "${fonts.sansSerif.name}", "${fonts.monospace.name}";
            font-size: 13px;
            font-weight: 500;
            min-height: 0;
            border: none;
            border-radius: 0;
          }

          window#waybar {
            background: transparent;
            color: @fg;
          }

          .modules-left,
          .modules-center,
          #system,
          #connection,
          #hardware,
          #session {
            background: @bg;
            border: 1px solid alpha(@fg, 0.08);
            border-radius: ${r}px;
            padding: 0 6px;
          }
          #connection, #hardware, #session { margin-left: 6px; }

          tooltip {
            background: @bg;
            border: 1px solid alpha(@accent, 0.35);
            border-radius: ${r}px;
          }
          tooltip label {
            color: @fg;
            padding: 4px 6px;
          }

          #workspaces button {
            padding: 0 9px;
            margin: 5px 1px;
            border-radius: ${r}px;
            color: @muted;
            background: transparent;
            box-shadow: none;
            text-shadow: none;
            transition: color 150ms ease, background 150ms ease;
          }
          #workspaces button.focused { color: @bg; background: @accent; font-weight: 700; }
          #workspaces button.urgent  { color: @red; }
          #workspaces button:hover   { color: @fg; background: transparent; }

          #mode {
            color: @bg;
            background: @accent;
            border-radius: ${r}px;
            padding: 0 10px;
            margin: 5px 4px;
          }

          #clock { padding: 0 12px; font-weight: 600; }

          #tray, #idle_inhibitor, #network, #bluetooth,
          #wireplumber, #backlight, #battery, #custom-notification,
          #power-profiles-daemon {
            padding: 0 9px;
          }

          /* The mini top: a little more air. */
          #cpu, #memory, #custom-gpu { padding: 0 12px; }

          #idle_inhibitor.activated { color: @yellow; }
          #network.disconnected,
          #network.disabled,
          #wireplumber.muted        { color: @muted; }
          #battery.charging         { color: @accent; }
          #battery.warning:not(.charging)  { color: @yellow; }
          #battery.critical:not(.charging) { color: @red; }

          #custom-power {
            color: @red;
            padding: 0 10px 0 9px;
          }
          #custom-power:hover { color: @fg; }
        '';
      };
    };
}
