# Sway desktop, kept light: greetd + tuigreet to log in, waybar, foot, fuzzel, mako, swaylock.
# The system side brings the session (PAM for swaylock, polkit, portals), audio and fonts; the user
# side brings the config. Colors come from kiso's `theme` (catppuccin themes every program here).
{
  flake.modules.nixos.sway =
    { pkgs, ... }:
    {
      programs.sway = {
        enable = true;
        wrapperFeatures.gtk = true;
        # Everything else is home-manager's: no foot/dmenu/swayidle from the NixOS module.
        extraPackages = [ ];
      };

      services.greetd = {
        enable = true;
        settings.default_session.command = "${pkgs.tuigreet}/bin/tuigreet --time --remember --asterisks --cmd sway";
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

      fonts.packages = with pkgs; [
        nerd-fonts.jetbrains-mono
        noto-fonts
        noto-fonts-cjk-sans
        noto-fonts-color-emoji
      ];
    };

  flake.modules.homeManager.sway =
    {
      pkgs,
      lib,
      osConfig,
      ...
    }:
    let
      mod = "Mod4";
      font = "JetBrainsMono Nerd Font";
      swaylock = "${pkgs.swaylock}/bin/swaylock -f";
      swaymsg = "${pkgs.sway}/bin/swaymsg";
      # Lock after 5 min, screen off after 10, and always before suspending.
      idle = lib.concatStringsSep " " [
        "${pkgs.swayidle}/bin/swayidle -w"
        "timeout 300 '${swaylock}'"
        "timeout 600 '${swaymsg} \"output * power off\"' resume '${swaymsg} \"output * power on\"'"
        "before-sleep '${swaylock}'"
      ];
    in
    {
      home.packages = with pkgs; [
        wl-clipboard
        grim
        slurp
        brightnessctl
        pavucontrol
        networkmanagerapplet
      ];

      wayland.windowManager.sway = {
        enable = true;
        # The system's sway (programs.sway): its wrapper and PAM setup.
        package = null;
        checkConfig = false;
        config = {
          modifier = mod;
          terminal = "foot";
          menu = "fuzzel";
          fonts = {
            names = [ font ];
            size = 10.0;
          };
          input = {
            "type:keyboard".xkb_layout = osConfig.services.xserver.xkb.layout;
            "type:touchpad" = {
              tap = "enabled";
              natural_scroll = "enabled";
              dwt = "enabled";
            };
          };
          gaps.inner = 6;
          window = {
            titlebar = false;
            border = 2;
          };
          # waybar runs as a systemd user unit (below), not as a sway bar.
          bars = [ ];
          startup = [
            { command = idle; }
            { command = "nm-applet --indicator"; }
          ];
          keybindings = lib.mkOptionDefault {
            "${mod}+Escape" = "exec ${swaylock}";
            "Print" = ''exec grim -g "$(slurp)" - | wl-copy'';
            "Shift+Print" = "exec grim - | wl-copy";
            "XF86AudioRaiseVolume" = "exec wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+";
            "XF86AudioLowerVolume" = "exec wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-";
            "XF86AudioMute" = "exec wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
            "XF86AudioMicMute" = "exec wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle";
            "XF86MonBrightnessUp" = "exec brightnessctl set 5%+";
            "XF86MonBrightnessDown" = "exec brightnessctl set 5%-";
          };
        };
      };

      programs.waybar = {
        enable = true;
        systemd.enable = true;
        settings.main = {
          layer = "top";
          position = "top";
          height = 26;
          modules-left = [
            "sway/workspaces"
            "sway/mode"
          ];
          modules-center = [ "clock" ];
          modules-right = [
            "pulseaudio"
            "network"
            "battery"
            "tray"
          ];
          clock.format = "{:%a %d %b  %H:%M}";
          battery = {
            format = "{icon} {capacity}%";
            format-charging = "󰂄 {capacity}%";
            format-icons = [
              "󰁺"
              "󰁼"
              "󰁾"
              "󰂀"
              "󰁹"
            ];
            states = {
              warning = 25;
              critical = 10;
            };
          };
          network = {
            format-wifi = "󰖩 {essid}";
            format-ethernet = "󰈀";
            format-disconnected = "󰖪";
            on-click = "foot nmtui";
          };
          pulseaudio = {
            format = "󰕾 {volume}%";
            format-muted = "󰖁";
            on-click = "pavucontrol";
          };
        };
      };

      programs.foot = {
        enable = true;
        settings.main.font = "${font}:size=11";
      };
      programs.fuzzel = {
        enable = true;
        settings.main.font = "${font}:size=11";
      };
      programs.swaylock.enable = true;
      services.mako.enable = true;
    };
}
