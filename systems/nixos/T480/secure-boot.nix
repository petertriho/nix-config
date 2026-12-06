# Secure Boot with Lanzaboote: the second stage of #25. Lanzaboote signs the
# boot files with a local db key. Key creation, firmware enrollment, and TPM
# enrollment stay manual.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  # On the encrypted root. The private keys never go to the Nix store or the ESP.
  pkiBundle = "/var/lib/sbctl";
  lzbt = inputs.lanzaboote.packages.${pkgs.stdenv.hostPlatform.system}.lzbt;
in
{
  imports = [
    # Every signed generation must have the safeguards of the first stage.
    ./encryption.nix
    inputs.lanzaboote.nixosModules.lanzaboote
  ];

  config = {
    boot.loader.systemd-boot.enable = lib.mkForce false;

    # Values at normal priority: a conflicting value elsewhere fails
    # evaluation instead of silently weakening the boot path.
    boot.lanzaboote = {
      enable = true;
      # The stub from the pinned v1.2.0 source, not a substitute package.
      package = lzbt;
      inherit pkiBundle;
      # Older generations stay in the Nix store but not on the ESP.
      configurationLimit = 3;
      allowUnsigned = false;
      autoGenerateKeys.enable = false;
      autoEnrollKeys.enable = false;
      # The pcrlock integration. It does not control the PCR 11 measurement of the stub.
      measuredBoot.enable = false;
      settings.editor = false;
    };

    # sbctl 0.18 uses /etc/secureboot (the Nixpkgs DatabasePath) when that
    # directory exists and this file does not. This file pins the key
    # directory to the one Lanzaboote signs with.
    environment.etc."sbctl/sbctl.conf".source = (pkgs.formats.yaml { }).generate "sbctl.conf" {
      keydir = "${pkiBundle}/keys";
      guid = "${pkiBundle}/GUID";
    };
    environment.systemPackages = [ pkgs.sbctl ];

    # sbctl writes the private keys with mode 0400, but it creates their
    # directories with the default mode.
    systemd.tmpfiles.settings."10-sbctl".${pkiBundle}.d = {
      mode = "0700";
      user = "root";
      group = "root";
    };

    # With fwupd enabled, Lanzaboote signs fwupd's EFI capsule loader with the
    # db key at each fwupd start. The loader would then run with the PCR 7
    # value of a normal boot. #25 keeps the loader unsigned and applies
    # capsule updates with Secure Boot temporarily disabled.
    systemd.services = lib.mkIf config.services.fwupd.enable {
      fwupd-efi.enable = false;
      fwupd.environment.FWUPD_EFIAPPDIR = lib.mkForce "${config.services.fwupd.package.fwupd-efi}/libexec/fwupd/efi";
    };

    # The owner PK rejects KEK updates signed by Lenovo's PK. New db
    # certificates widen what the firmware trusts and change PCR 7, and NixOS
    # boots only with the owner db key. dbx updates stay available and are
    # applied manually, followed by TPM re-enrollment.
    services.fwupd.daemonSettings.DisabledPlugins = [
      "uefi_db"
      "uefi_kek"
    ];
  };
}
