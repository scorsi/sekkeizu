# Graphical, quiet boot: Plymouth (themed by Stylix when the host imports it) from the bootloader to
# the greeter, the LUKS passphrase included, with no kernel or systemd text scrolling past. Needs a
# systemd initrd (boot.initrd.systemd.enable) for the passphrase prompt to go through Plymouth.
# Esc during boot shows the log again.
{
  flake.modules.nixos.plymouth = {
    boot = {
      plymouth.enable = true;
      consoleLogLevel = 3;
      initrd.verbose = false;
      kernelParams = [
        "quiet"
        "splash"
        "udev.log_level=3"
        "rd.systemd.show_status=auto"
      ];
    };
  };
}
