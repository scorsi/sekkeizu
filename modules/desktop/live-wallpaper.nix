# Animated shader wallpaper (shaderbg) in the Stylix palette, on top of the static one. Runs on the
# `bottom` layer: above the wallpaper, below windows, so stopping it reveals the static one. shaderbg
# only draws when sway asks for a frame, so a fully covered screen costs nothing; translucent
# windows over it do (SwayFX re-blurs every frame), hence the pause on battery. Super+Shift+W
# toggles it by hand.
{
  flake.modules.homeManager.live-wallpaper =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      col = config.lib.stylix.colors;
      target = config.wayland.systemd.target;
      unit = "live-wallpaper.service";

      # Shaders never hardcode colors: `const vec3 base00 … base0F` is prepended to them.
      palette = lib.concatMapStrings (
        b:
        let
          n = "base0${b}";
        in
        "const vec3 ${n} = vec3(${col."${n}-dec-r"}, ${col."${n}-dec-g"}, ${col."${n}-dec-b"});\n"
      ) (lib.stringToCharacters "0123456789ABCDEF");
      shader = pkgs.writeText "mesh.frag" (palette + builtins.readFile ./shaders/mesh.frag);

      toggle = pkgs.writeShellApplication {
        name = "live-wallpaper-toggle";
        runtimeInputs = [ pkgs.systemd ];
        text = ''
          if systemctl --user is-active --quiet ${unit}; then
            systemctl --user stop ${unit}
          else
            systemctl --user start ${unit}
          fi
        '';
      };

      # Acts only on plug/unplug transitions, so a manual toggle holds until the next one. Battery
      # counts only after a minute without mains: a flaky USB-C charger drops out for seconds at a
      # time, and the wallpaper would flicker off and on with it.
      # shortcut: polls /sys every 5 s, switch to a udev rule or upower signal if it ever matters.
      powerWatch = pkgs.writeShellApplication {
        name = "live-wallpaper-power";
        runtimeInputs = [
          pkgs.systemd
          pkgs.coreutils
        ];
        text = ''
          on_ac() {
            local found=0
            for ps in /sys/class/power_supply/*; do
              [ "$(cat "$ps/type" 2>/dev/null)" = "Mains" ] || continue
              found=1
              [ "$(cat "$ps/online" 2>/dev/null)" = "1" ] && return 0
            done
            # No mains adapter at all (a desktop): behave as plugged in.
            [ "$found" -eq 0 ]
          }

          last=""
          unplugged=0
          while true; do
            if on_ac; then
              unplugged=0
              state=ac
            else
              unplugged=$((unplugged + 5))
              # Until the minute is up, the previous state holds.
              if [ "$unplugged" -ge 60 ]; then state=battery; else state=$last; fi
            fi
            if [ -n "$state" ] && [ "$state" != "$last" ]; then
              if [ "$state" = ac ]; then
                systemctl --user start ${unit}
              else
                systemctl --user stop ${unit}
              fi
              last=$state
            fi
            sleep 5
          done
        '';
      };
    in
    {
      home.packages = [ toggle ];

      # No WantedBy: the power watcher decides when it runs.
      systemd.user.services.live-wallpaper = {
        Unit = {
          Description = "Animated shader wallpaper";
          PartOf = [ target ];
          After = [ target ];
        };
        Service = {
          # 12 fps and slowed down: plenty for slow motion, easy on the battery.
          ExecStart = "${lib.getExe pkgs.shaderbg} --fps 12 --speed 0.6 --layer bottom '*' ${shader}";
          Restart = "on-failure";
          RestartSec = 3;
          Nice = 10;
        };
      };

      systemd.user.services.live-wallpaper-power = {
        Unit = {
          Description = "Pause the animated wallpaper on battery";
          PartOf = [ target ];
          After = [ target ];
        };
        Service = {
          ExecStart = lib.getExe powerWatch;
          Restart = "on-failure";
        };
        Install.WantedBy = [ target ];
      };

      wayland.windowManager.sway.config.keybindings = lib.mkOptionDefault {
        "${config.wayland.windowManager.sway.config.modifier}+Shift+w" = "exec ${lib.getExe toggle}";
      };
    };
}
