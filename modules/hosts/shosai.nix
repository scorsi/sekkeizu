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

      # ─── User features ────────────────────────────────────────────────
      {
        home-manager.users.${owner.name}.imports = [
          homeManager.fish
          homeManager.nushell # runs scripts/via-github.nu
          homeManager.ssh
          homeManager.ssh-hosts
          homeManager.git
          homeManager.cli
          homeManager.pay-respects
          homeManager.tmux
          homeManager.theme
          homeManager.kanna
          homeManager.sway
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
          services.xserver.xkb.layout = "gb";
          console.useXkbConfig = true;
          system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null;
          system.stateVersion = stateVersions.nixos;

          users.users.${owner.name}.extraGroups = [ "networkmanager" ];

          # kiso's `drs` is darwin-rebuild; here the homelab may be off, so always via GitHub. Fetched
          # as the owner (the FIDO2 agent and the insteadOf rules don't cross sudo), activated with --sudo.
          home-manager.users.${owner.name}.programs.fish.shellAbbrs.drs = lib.mkForce "nu ~/${config.kiso.configDir}/scripts/via-github.nu nixos-rebuild switch --sudo --flake ~/${config.kiso.configDir}#${hostName}";
        }
      )
    ];
  };
}
