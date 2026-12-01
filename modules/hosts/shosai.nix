# shosai (書斎, the study) — Dell Latitude 7440, the owner's personal workstation (nothing work-related).
# A host = its identity + the list of features it imports. Nothing else.
# Not a homelab node: no kekkai, no oroshi, no secrets yet. It must install and rebuild with the
# homelab off, so the `scorsi-*` inputs come from GitHub: `nu scripts/via-github.nu <command>`.
# Rebuilt on itself: `drs` (nixos-rebuild through scripts/via-github.nu, see below).
{ config, inputs, ... }:
let
  inherit (config.flake.modules) nixos homeManager;
  inherit (config.kiso) owner stateVersions;
  hostName = "shosai";
in
{
  flake.nixosConfigurations.${hostName} = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      # ─── System features ──────────────────────────────────────────────
      nixos.latitude-7440
      nixos.nix
      nixos.owner
      nixos.home-manager
      nixos.fish
      nixos.sway
      nixos.stylix # in place of kiso's homeManager.theme: both would theme the same programs
      nixos.plymouth
      nixos.desktop-apps
      nixos.claude-code

      # ─── User features ────────────────────────────────────────────────
      {
        home-manager.users.${owner.name}.imports = [
          homeManager.fish
          homeManager.nushell # runs scripts/via-github.nu
          homeManager.ssh
          homeManager.ssh-hosts
          homeManager.git
          homeManager.git-crypt
          homeManager.claude-code
          homeManager.cli
          homeManager.pay-respects
          homeManager.tmux
          homeManager.kanna
          homeManager.sway
          homeManager.live-wallpaper
          homeManager.desktop-apps
          homeManager.librewolf
        ];
      }

      # ─── Machine identity ─────────────────────────────────────────────
      (
        { lib, ... }:
        {
          nixpkgs.hostPlatform = "x86_64-linux";
          networking = { inherit hostName; };
          time.timeZone = "Europe/Paris";
          i18n.defaultLocale = "en_GB.UTF-8";
          services.xserver.xkb = {
            layout = "gb";
            # Dead keys, the way the owner types accents: `'` then e gives é, `'` then space a
            # literal apostrophe. Sway reads both back from here (modules/desktop/sway.nix), and
            # console.useXkbConfig gives the TTYs and the greeter the same thing.
            variant = "intl";
          };
          console.useXkbConfig = true;

          # The LUKS passphrase typed at boot is the only one: greetd opens the owner's session
          # straight after, once per boot. Logging out still lands on tuigreet.
          services.greetd.settings.initial_session = {
            user = owner.name;
            command = "/run/current-system/sw/bin/sway-session"; # modules/desktop/sway.nix
          };
          system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null;
          system.stateVersion = stateVersions.nixos;

          users.users.${owner.name}.extraGroups = [ "networkmanager" ];

          home-manager.users.${owner.name} = {
            # kiso's `drs` is darwin-rebuild; here the homelab may be off, so always via GitHub. Fetched
            # as the owner (the FIDO2 agent and the insteadOf rules don't cross sudo), activated with --sudo.
            programs.fish.shellAbbrs.drs = lib.mkForce "nu ~/${config.kiso.configDir}/scripts/via-github.nu nixos-rebuild switch --sudo --flake ~/${config.kiso.configDir}#${hostName}";

            # The stock compose table turns `'` then c into ć; the owner wants ç, as on us-intl.
            # xkbcommon (sway, foot, GTK, Qt) reads this file when an app starts.
            home.file.".XCompose".text = ''
              include "%L"
              <dead_acute> <c> : "ç" ccedilla
              <dead_acute> <C> : "Ç" Ccedilla
            '';
          };
        }
      )
    ];
  };
}
