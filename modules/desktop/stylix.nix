# Stylix: one base16 palette, fonts and cursor applied to the whole Sway desktop (GTK, Qt, foot,
# fuzzel, swaync, btop, LibreWolf, the console…). Its home-manager half is imported into every user
# automatically and follows these values. Replaces kiso's `theme` (catppuccin/nix), which only
# knows catppuccin flavors: a host importing this one must drop homeManager.theme, or both would
# theme the same programs.
{ inputs, ... }:
{
  flake.modules.nixos.stylix =
    { config, pkgs, ... }:
    {
      imports = [ inputs.stylix.nixosModules.stylix ];

      stylix = {
        enable = true;
        # The palette: any pkgs.base16-schemes theme, or an attrset { base00 = "1e1e2e"; … base0F }.
        base16Scheme = "${pkgs.base16-schemes}/share/themes/catppuccin-mocha.yaml";
        polarity = "dark";

        # Soft radial gradient drawn from the palette, so it follows any scheme. Colors come from
        # base16Scheme, not from the image, so there is no cycle. Swap for a file to use a picture.
        image =
          let
            c = config.lib.stylix.colors.withHashtag;
          in
          pkgs.runCommand "gradient-wallpaper.png" { nativeBuildInputs = [ pkgs.imagemagick ]; } ''
            magick -size 2560x1600 radial-gradient:"${c.base02}"-"${c.base00}" "$out"
          '';

        fonts = {
          sansSerif = {
            package = pkgs.inter;
            name = "Inter";
          };
          serif = config.stylix.fonts.sansSerif;
          monospace = {
            package = pkgs.nerd-fonts.jetbrains-mono;
            name = "JetBrainsMono Nerd Font";
          };
          emoji = {
            package = pkgs.noto-fonts-color-emoji;
            name = "Noto Color Emoji";
          };
          sizes = {
            applications = 11;
            desktop = 10;
            popups = 11;
            terminal = 11;
          };
        };

        cursor = {
          package = pkgs.bibata-cursors;
          name = "Bibata-Modern-Ice";
          size = 24;
        };

        # Translucent surfaces, blurred behind by SwayFX (modules/desktop/sway.nix).
        opacity = {
          terminal = 0.85;
          popups = 0.88;
        };
      };

      # Stylix ships the four fonts above; these cover the scripts they lack.
      fonts.packages = with pkgs; [
        noto-fonts
        noto-fonts-cjk-sans
      ];
    };
}
