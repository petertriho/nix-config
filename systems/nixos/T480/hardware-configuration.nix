{
  config,
  lib,
  modulesPath,
  ...
}:
{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot.initrd.availableKernelModules = [
    "xhci_pci"
    "thunderbolt"
    "nvme"
    "usb_storage"
    "sd_mod"
  ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ "kvm-intel" ];
  boot.kernelParams = [
    "psmouse.synaptics_intertouch=0"
    "nmi_watchdog=0"
  ];
  boot.extraModulePackages = [ ];

  # The root filesystem is inside the LUKS2 volume from encryption.nix.
  fileSystems."/" = {
    device = "/dev/mapper/cryptroot";
    fsType = "ext4";
  };

  # The install sets this volume ID with `mkfs.vfat -i 94f882e8` (#25).
  fileSystems."/boot" = {
    device = "/dev/disk/by-uuid/94F8-82E8";
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };

  # Enables DHCP on each ethernet and wireless interface. In case of scripted networking
  # (the default) this is the recommended approach. When using systemd-networkd it's
  # still possible to use this option, but it's recommended to use it in conjunction
  # with explicit per-interface declarations with `networking.interfaces.<interface>.useDHCP`.
  networking.useDHCP = lib.mkDefault true;
  # networking.interfaces.enp0s31f6.useDHCP = lib.mkDefault true;
  # networking.interfaces.wlp3s0.useDHCP = lib.mkDefault true;

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

  powerManagement.enable = true;
  services = {
    thermald.enable = false;
    power-profiles-daemon.enable = false;
    tlp = {
      enable = true;
      settings = {
        CPU_SCALING_GOVERNOR_ON_AC = "powersave";
        CPU_SCALING_GOVERNOR_ON_BAT = "powersave";

        CPU_ENERGY_PERF_POLICY_ON_AC = "balance_performance";
        CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_power";

        CPU_MIN_PERF_ON_AC = "0";
        CPU_MAX_PERF_ON_AC = "100";
        CPU_MIN_PERF_ON_BAT = "0";
        # 80 percent of the 4.2GHz peak lands near the previous 3.4GHz cap.
        CPU_MAX_PERF_ON_BAT = "80";

        CPU_BOOST_ON_AC = "1";
        CPU_BOOST_ON_BAT = "1";

        CPU_HWP_DYN_BOOST_ON_AC = "1";
        CPU_HWP_DYN_BOOST_ON_BAT = "1";

        # No ACPI platform profile on this generation, TLP skips it.
        # PLATFORM_PROFILE_ON_AC = "balanced";
        # PLATFORM_PROFILE_ON_BAT = "low-power";

        WIFI_PWR_ON_AC = "off";
        WIFI_PWR_ON_BAT = "on";

        SOUND_POWER_SAVE_ON_AC = "0";
        SOUND_POWER_SAVE_ON_BAT = "1";

        NMI_WATCHDOG = "0";

        START_CHARGE_THRESH_BAT0 = "75";
        STOP_CHARGE_THRESH_BAT0 = "80";

        START_CHARGE_THRESH_BAT1 = "75";
        STOP_CHARGE_THRESH_BAT1 = "80";
      };
    };

    # auto-cpufreq retired in favor of TLP. Kept for reference.
    # auto-cpufreq = {
    #   enable = true;
    #   settings = {
    #     charger = {
    #       governor = "powersave";
    #       energy_performance_preference = "balance_performance";
    #       energy_perf_bias = "balance_performance";
    #       scaling_max_freq = 4200000;
    #       turbo = "auto";
    #     };
    #
    #     battery = {
    #       governor = "powersave";
    #       energy_performance_preference = "power";
    #       energy_perf_bias = "power";
    #       scaling_max_freq = 3400000;
    #       turbo = "auto";
    #       enable_thresholds = true;
    #       start_threshold = 75;
    #       stop_threshold = 80;
    #     };
    #   };
    # };
    libinput = {
      enable = true;
      touchpad = {
        naturalScrolling = true;
      };
    };
  };

  services.udev.extraRules = ''
    # Intel iGPU (00:02.0) - create symlink /dev/dri/intel-igpu
    SUBSYSTEM=="drm", KERNEL=="card*", ATTRS{vendor}=="0x8086", ATTRS{device}=="0x5917", SYMLINK+="dri/intel-igpu"
  '';
}
