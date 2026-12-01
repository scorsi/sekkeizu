# qutebrowser, the browser of the Sway desktop: keyboard-driven, Qt/WebEngine. Colors are kiso's
# `theme` business (catppuccin), like every other program here; this file only brings the program
# and makes it the system's link handler, so anything opening a URL lands in it.
{
  flake.modules.homeManager.qutebrowser =
    let
      desktopFile = "org.qutebrowser.qutebrowser.desktop";
    in
    {
      programs.qutebrowser = {
        enable = true;
        settings.fonts.default_family = "JetBrainsMono Nerd Font";
      };

      home.sessionVariables.BROWSER = "qutebrowser";

      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          "text/html" = desktopFile;
          "x-scheme-handler/http" = desktopFile;
          "x-scheme-handler/https" = desktopFile;
        };
      };
    };
}
