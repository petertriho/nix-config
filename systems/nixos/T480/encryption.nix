# LUKS2 root with passphrase unlock: the first stage of #25. Secure Boot and
# TPM enrollment build on this stage, so every safeguard that runs before the
# root mount is already here.
{
  config,
  lib,
  ...
}:
let
  cfg = config.t480.encryption;
  rootDevice = "/dev/mapper/cryptroot";
  # In the initrd, systemd-fstab-generator checks /sysroot with this unit,
  # not with a systemd-fsck@ instance (generator_write_fsck_deps in v262).
  rootFsckUnit = "systemd-fsck-root.service";
in
{
  options.t480.encryption = {
    luksUuid = lib.mkOption {
      type = lib.types.strMatching "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}";
      description = ''
        UUID of the outer LUKS2 header, as `cryptsetup luksUUID` prints it.
        Not the UUID of the ext4 filesystem inside the mapping.
      '';
    };

    volumeKeyId = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "[0-9a-f]{64}");
      default = null;
      description = ''
        Expected value for `fixate-volume-key=`: the SHA-256 digest of the
        PCR 15 volume-key record in `/run/log/systemd/tpm2-measure.log`.
        Read it after the first measured passphrase unlock. Leave it null only
        until then, and set it again after the volume is reformatted.
      '';
    };
  };

  config = {
    assertions = [
      {
        # A filesystem label or inner UUID can be copied to another volume.
        assertion = config.fileSystems."/".device == rootDevice;
        message = "T480 encryption: mount / from ${rootDevice}, not from a label or a filesystem UUID.";
      }
    ];

    boot.initrd.luks.devices.cryptroot = {
      device = "/dev/disk/by-uuid/${cfg.luksUuid}";
      # Discards show which blocks are free. Keep them off until #25 decides otherwise.
      allowDiscards = false;
      crypttabExtraOpts = [
        "tpm2-device=auto"
        "tpm2-measure-pcr=yes"
      ]
      ++ lib.optional (cfg.volumeKeyId != null) "fixate-volume-key=${cfg.volumeKeyId}";
    };

    boot.initrd.systemd = {
      # These match the NixOS defaults. Setting them here turns a conflicting
      # value elsewhere into an evaluation error.
      root = "fstab";
      emergencyAccess = false;
      tpm2.enable = true;

      # systemd skips the PCR 15 extension without an error when it cannot
      # tell that the OS is measured. With PCR 15 still zero, code from a
      # substitute root volume could unseal the TPM secret. Stop the boot
      # before anything reads the root volume.
      services.pcr15-guard = {
        description = "Require a nonzero PCR 15 after root unlock";
        after = [ "systemd-cryptsetup@cryptroot.service" ];
        before = [
          "sysroot.mount"
          rootFsckUnit
        ];
        requiredBy = [
          "sysroot.mount"
          rootFsckUnit
        ];
        unitConfig.DefaultDependencies = false;
        serviceConfig.Type = "oneshot";
        script = ''
          pcr=$(< /sys/class/tpm/tpm0/pcr-sha256/15) || exit 1
          if [ -z "$pcr" ] || [ -z "''${pcr//0/}" ]; then
            echo "SHA-256 PCR 15 is missing or zero after root unlock" >&2
            exit 1
          fi
        '';
      };
    };

    # The guard ordering was checked against initrd-nixos-activation.service,
    # which nixos-init replaces. Check the ordering again before enabling it.
    system.nixos-init.enable = false;

    boot.kernelParams = [
      # Measure the volume key into PCR 15 even when the stub does not report
      # its PCR 11 measurement.
      "systemd.tpm2_measured_os=yes"
      # Credentials from the stub, SMBIOS, and the command line are not authenticated.
      "systemd.import_credentials=no"
      # The T480 kernel does not turn on DMA remapping by default.
      "intel_iommu=on"
      # The HibernateLocation EFI variable is not authenticated, and a resumed
      # image runs while PCR 15 is still zero.
      "noresume"
      "nohibernate"
    ];

    # zram is the only swap. This also drops any disk swap that
    # hardware-configuration.nix declares.
    swapDevices = lib.mkForce [ ];
    zramSwap = {
      enable = true;
      algorithm = "zstd";
      memoryPercent = 50;
      writebackDevice = null;
    };

    # Stage-2 emergency mode asks for the root password while the volume is
    # unlocked. A locked root account gives no shell there. With
    # users.mutableUsers, this applies only when the account is created, so
    # also install with `nixos-install --no-root-passwd`.
    users.users.root = {
      hashedPassword = "!";
      # With users.mutableUsers, these options take precedence over
      # hashedPassword. A value at normal priority elsewhere fails evaluation,
      # and a lower-priority value is overridden. Only mkForce gets past this.
      password = null;
      hashedPasswordFile = null;
    };
  };
}
