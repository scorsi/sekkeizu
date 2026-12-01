# Everyday apps of the Sway desktop: files (yazi in the terminal, Thunar when a window helps, e.g. to
# drag into the browser), PDFs (zathura), images (imv), video (mpv). All keyboard-first, themed by
# Stylix, and the system's default for their file types.
{
  flake.modules.nixos.desktop-apps =
    { pkgs, ... }:
    {
      programs.thunar = {
        enable = true;
        plugins = with pkgs; [
          thunar-archive-plugin
          thunar-volman
        ];
      };
      # Trash, mounts and network places in Thunar; thumbnails.
      services.gvfs.enable = true;
      services.tumbler.enable = true;
    };

  flake.modules.homeManager.desktop-apps = {
    programs.yazi = {
      enable = true;
      # `y` opens yazi and leaves the shell in the directory yazi was in.
      enableFishIntegration = true;
    };
    programs.zathura.enable = true;
    programs.imv.enable = true;
    programs.mpv.enable = true;

    xdg.mimeApps = {
      enable = true;
      defaultApplications = {
        "inode/directory" = "thunar.desktop";
        "application/pdf" = "org.pwmt.zathura.desktop";
        "image/png" = "imv.desktop";
        "image/jpeg" = "imv.desktop";
        "image/gif" = "imv.desktop";
        "image/webp" = "imv.desktop";
        "image/svg+xml" = "imv.desktop";
        "video/mp4" = "mpv.desktop";
        "video/webm" = "mpv.desktop";
        "video/x-matroska" = "mpv.desktop";
        "audio/mpeg" = "mpv.desktop";
        "audio/flac" = "mpv.desktop";
      };
    };
  };
}
