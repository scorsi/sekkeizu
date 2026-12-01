# NixOS on a Dell Latitude 7440 (Intel 13th gen, Iris Xe, NVMe, Wi-Fi, UEFI): a laptop, so the disk
# is unlocked by a passphrase typed at boot, not by the TPM alone (a stolen laptop would otherwise
# boot straight to the login screen). TPM2 + PIN can come later as a new keyslot, no reinstall.
# Installed from the NixOS installer USB stick, on the machine itself (see the host file):
#   disko formats from the flake, with the passphrase in /tmp/luks.key, then nixos-install.
{ inputs, ... }:
{
  flake.modules.nixos.latitude-7440 =
    { modulesPath, pkgs, ... }:
    {
      imports = [
        (modulesPath + "/installer/scan/not-detected.nix")
        inputs.disko.nixosModules.disko
      ];

      boot.initrd.availableKernelModules = [
        "xhci_pci"
        "thunderbolt"
        "nvme"
        "usb_storage"
        "sd_mod"
      ];
      boot.kernelModules = [ "kvm-intel" ];
      # Early KMS: loaded after the LUKS prompt, i915 came up seconds before greetd, and the greeter or
      # sway started against a GPU udev had not finished setting up ("no GPU", the login loop). It also
      # gives Plymouth the native mode from the start.
      boot.initrd.kernelModules = [ "i915" ];
      # The IPU6 webcam (ov02c10 behind the IVSC/LJCA bridge) is barely supported, and its stack
      # holds the boot in deferred probing until the kernel gives up (~23 s); logind would not hand
      # out the GPU before that. Off: no webcam, a login that works on first try.
      boot.blacklistedKernelModules = [
        "intel_ipu6"
        "intel_ipu6_isys"
        "ipu_bridge"
        "ov02c10"
        "ivsc_csi"
        "ivsc_ace"
        "mei_vsc"
        "mei_vsc_hw"
        "intel_skl_int3472_discrete"
        "intel_skl_int3472_tps68470"
        "usb_ljca"
        "gpio_ljca"
        "i2c_ljca"
        "spi_ljca"
      ];
      hardware.cpu.intel.updateMicrocode = true;
      # Wi-Fi (iwlwifi) and Bluetooth firmware.
      hardware.enableRedistributableFirmware = true;
      hardware.graphics = {
        enable = true;
        extraPackages = [ pkgs.intel-media-driver ]; # VA-API video decoding on Iris Xe
      };
      hardware.bluetooth.enable = true;

      # Dell ships BIOS and dock firmware through LVFS.
      services.fwupd.enable = true;
      services.thermald.enable = true;
      services.power-profiles-daemon.enable = true;

      networking.networkmanager.enable = true;

      # The only disk: its kernel name is stable, no need for a by-id path.
      disko.devices.disk.main = {
        type = "disk";
        device = "/dev/nvme0n1";
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              size = "1G";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                extraArgs = [
                  "-n"
                  "ESP"
                ];
                mountpoint = "/boot";
                mountOptions = [ "umask=0077" ];
              };
            };
            nixos = {
              size = "100%";
              content = {
                type = "luks";
                name = "cryptroot";
                # Read at install time only; the passphrase itself is typed at every boot.
                passwordFile = "/tmp/luks.key";
                settings.allowDiscards = true;
                content = {
                  type = "filesystem";
                  format = "ext4";
                  extraArgs = [
                    "-L"
                    "nixos"
                  ];
                  mountpoint = "/";
                };
              };
            };
          };
        };
      };

      # No swap partition (no hibernation for now): zram covers a build's peak.
      zramSwap.enable = true;

      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;
      boot.initrd.systemd.enable = true;
    };
}
