# qutebrowser, the browser of the Sway desktop: keyboard-driven, Qt/WebEngine. Colors and fonts are
# Stylix's business (modules/desktop/stylix.nix), like every other program here; this file only
# brings the program and makes it the system's link handler, so anything opening a URL lands in it.
{
  flake.modules.homeManager.qutebrowser =
    let
      desktopFile = "org.qutebrowser.qutebrowser.desktop";
    in
    {
      programs.qutebrowser.enable = true;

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
