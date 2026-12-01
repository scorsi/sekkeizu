# LibreWolf, the browser of the Sway desktop, and the system's link handler. A Firefox build because
# Proton Pass passkeys only reach a browser through its extension, and on Linux only a WebExtension
# browser has one. Extensions are pinned by policy (installed and kept on every start); colors and
# fonts are Stylix's, its Firefox Color theme included.
{
  flake.modules.homeManager.librewolf =
    let
      desktopFile = "librewolf.desktop";
      profile = "default";
      # Always the latest from addons.mozilla.org, updated by the browser itself.
      extension = id: slug: {
        name = id;
        value = {
          installation_mode = "force_installed";
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";
        };
      };
    in
    {
      programs.librewolf = {
        enable = true;
        policies.ExtensionSettings = builtins.listToAttrs [
          (extension "uBlock0@raymondhill.net" "ublock-origin")
          (extension "78272b6fa58f4a1abaac99321d503a20@proton.me" "proton-pass")
          (extension "{d7742d87-e61d-4b78-b8a1-b469842139fa}" "vimium-ff")
        ];
        settings = {
          # LibreWolf wipes cookies and history on exit: every site, Proton included, would log out
          # each time the browser closes.
          "privacy.sanitize.sanitizeOnShutdown" = false;
          # resistFingerprinting forces light pages and a UTC clock; Firefox's lighter
          # fingerprinting protection stays on.
          "privacy.resistFingerprinting" = false;
        };
        profiles.${profile} = {
          id = 0;
          isDefault = true;
          # Stylix writes Firefox Color's theme; only that extension's stored settings get replaced.
          extensions.settings."FirefoxColor@mozilla.com".force = true;

          # qutebrowser-like chrome: one thin tab strip, the address bar only on hover or focus
          # (Ctrl+L). Vimium covers the rest from the keyboard (o: open, T: find a tab).
          settings = {
            "toolkit.legacyUserProfileCustomizations.stylesheets" = true;
            "browser.compactmode.show" = true;
            "browser.uidensity" = 1;
            # Tabs in a titlebar of their own: no window buttons, sway manages the window.
            "browser.tabs.inTitlebar" = 0;
            "browser.toolbars.bookmarks.visibility" = "never";
            # LibreWolf disables extensions dropped in the profile, Stylix's Firefox Color included.
            "extensions.autoDisableScopes" = 0;
          };
          # Collapsed rather than moved: still focusable for Ctrl+L, and its results popup is not
          # clipped once open.
          userChrome = ''
            #nav-bar:not([customizing]) {
              min-height: 0 !important;
              max-height: 0 !important;
              overflow: hidden;
              opacity: 0;
              transition: max-height 120ms ease, opacity 120ms ease;
            }
            #navigator-toolbox:is(:hover, :focus-within) #nav-bar {
              max-height: 60px !important;
              overflow: visible;
              opacity: 1;
            }
            #firefox-view-button,
            #alltabs-button,
            .titlebar-buttonbox-container,
            .titlebar-spacer {
              display: none !important;
            }
          '';
        };
      };

      stylix.targets.librewolf = {
        profileNames = [ profile ];
        colorTheme.enable = true;
      };

      home.sessionVariables.BROWSER = "librewolf";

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
