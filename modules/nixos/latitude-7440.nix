# NixOS on a Dell Latitude 7440 (Intel 13th gen, Iris Xe, NVMe, Wi-Fi, UEFI): a laptop, so the disk
# is unlocked by a passphrase typed at boot, not by the TPM alone (a stolen laptop would otherwise
# boot straight to the login screen). TPM2 + PIN can come later as a new keyslot, no reinstall.
# Installed from the NixOS installer USB stick, on the machine itself (see the host file):
#   disko formats from the flake, with the passphrase in /tmp/luks.key, then nixos-install.
{ inputs, ... }:
{
  flake.modules.nixos.latitude-7440 =
    {
      config,
      lib,
      modulesPath,
      pkgs,
      ...
    }:
    let
      # nixpkgs packages 5.15.285 (firmware 5.15.10.0), which predates Dell's ReVault fixes. Same
      # package, newer release from Ubuntu's OEM repo: its fetchgit argument is the only way in, as
      # the driver and the firmware path it bakes in both come from that one source.
      broadcomDriver = pkgs.libfprint-2-tod1-broadcom.override {
        fetchgit =
          _:
          pkgs.fetchgit {
            url = "https://git.launchpad.net/~oem-solutions-engineers/libfprint-2-tod1-broadcom";
            rev = "82932a7dfad6ab50f661964c2e02c2b39d01fb3e"; # 5.15.377-5.15.021.0-0ubuntu1~oem1
            hash = "sha256-dTNLpyxFUfF506IoI+q5I/eTseiO6B5gF7CTYD/mUKg=";
          };
      };
      # Pinned to the commit that was read before trusting it inside fprintd (runs as root).
      hostEventShim = pkgs.stdenv.mkDerivation {
        pname = "bcm-cv-host-event-shim";
        version = "0-unstable-2026-09-06";
        src = pkgs.fetchFromGitHub {
          owner = "GrecAndrei";
          repo = "controlvault-fingerprint-passkey-toolkit";
          rev = "ea81ae2839c2be006dd7c00a29e8dd99a3f2d75b";
          hash = "sha256-idDWxDOtP7vv0F80yYQ+ExdsNA1ATELMhP0BtW3lzcI=";
        };
        sourceRoot = "source/broadcom-host-event-shim";
        # Its fallback lookup of the driver assumes an FHS path; give it the one fprintd loads.
        postPatch = ''
          substituteInPlace bcm_cv_host_event_shim.c \
            --replace-fail /usr/lib/libfprint-2/tod-1/libfprint-2-tod-1-broadcom.so \
              ${broadcomDriver}${broadcomDriver.driverPath}/libfprint-2-tod-1-broadcom.so
        '';
        # Fortify flags the ignored write() results; -Werror would make that fatal.
        env.CFLAGS = "-O2 -g -Wall -Wextra -Werror -Wno-unused-result -fPIC";
        doCheck = true;
        checkTarget = "check";
        installPhase = "install -D -m 444 libbcm-cv-host-event-shim.so -t $out/lib";
      };
    in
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

      # Mostly plugged in: charging stops at 80 % and resumes below 75 %, which wears the battery far
      # less than Dell's Adaptive mode. Start before end: the kernel refuses a start above the end. On "add"
      # only: the battery sends a "change" event at every percent.
      services.udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="power_supply", KERNEL=="BAT0", ATTR{charge_control_start_threshold}="75", ATTR{charge_control_end_threshold}="80", ATTR{charge_types}="Custom"
      '';

      # Fingerprint reader: Broadcom 58200 in the ControlVault 3 (0a5c:5843), Dell's proprietary
      # libfprint TOD driver. Enroll with `fprintd-enroll`; the LUKS passphrase stays a passphrase.
      services.fprintd = {
        enable = true;
        tod = {
          enable = true;
          driver = broadcomDriver;
        };
      };
      # Before committing a template the chip asks the host for the time (interrupt 5 on endpoint
      # 0x85). Dell's Windows driver answers; Broadcom's Linux blob never does, so enrollment dies with
      # "Device status = (11)". The shim, preloaded into fprintd only, answers that one event.
      systemd.services.fprintd.environment.LD_PRELOAD =
        "${hostEventShim}/lib/libbcm-cv-host-event-shim.so";
      nixpkgs.config.allowUnfreePackages = [ "libfprint-2-tod1-broadcom" ];
      # By default fprintd comes first and a typed password waits for the finger to time out. Password
      # first instead: typed, it is checked at once; Enter on an empty field hands over to the finger.
      security.pam.services = lib.genAttrs [ "sudo" "swaylock" "polkit-1" ] (service: {
        rules.auth.fprintd.order = config.security.pam.services.${service}.rules.auth.unix.order + 10;
      });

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
