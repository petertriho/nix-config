# VM test for secure-boot.nix (#25) with an emulated TPM. It follows the T480
# procedure: create owner keys with sbctl, sign with lzbt, enroll the keys in
# Setup Mode, boot under enforced Secure Boot, and enroll a TPM2 token with a
# PIN. It does not show T480 firmware behavior.
# Run it with `nix build .#checks.x86_64-linux.t480-secure-boot`.
{ lib, ... }:
let
  luksUuid = "2b7e1516-28ae-4d2a-a6f7-15880913cf4f";
  # The same fixed volume key and volume key ID as in encryption-test.nix.
  volumeKeyHex = lib.concatMapStrings (
    i: lib.fixedWidthString 2 "0" (lib.toLower (lib.toHexString i))
  ) (lib.range 0 63);
  volumeKeyId = "9b08d08c9abd0531e61685b63a132dfc232b2dcd1ee03bf1a79262804981aebf";
  passphrase = "supersecret";
  pin = "246810";
  zeroPcr = lib.strings.replicate 64 "0";

  # The encrypted Secure Boot system, as a specialisation of the base VM so
  # that its toplevel is in the host store.
  secureBootSystem = extraConfig: {
    imports = [
      ./secure-boot.nix
      extraConfig
    ];
    t480.encryption = { inherit luksUuid volumeKeyId; };
    virtualisation.useDefaultFilesystems = false;
    virtualisation.fileSystems."/" = {
      device = "/dev/mapper/cryptroot";
      fsType = "ext4";
    };
    # Show initrd messages on the serial console, where the test reads them.
    boot.kernelParams = [ "systemd.journald.forward_to_console=1" ];
  };
in
{
  name = "t480-secure-boot";
  # Each console wait has its own timeout. This limit covers the whole test.
  globalTimeout = 1800;

  nodes.machine =
    { pkgs, ... }:
    {
      virtualisation = {
        emptyDiskImages = [ 512 ];
        memorySize = 2048;
        # The base system boots with systemd-boot, like the passphrase stage on
        # the T480. Its OVMF variable store starts empty, so the firmware is in
        # Setup Mode.
        useBootLoader = true;
        useEFIBoot = true;
        # The encrypted root starts empty. The system closures come from the host store.
        mountHostNixStore = true;
        tpm.enable = true;
      };
      boot.loader.systemd-boot.enable = true;
      boot.initrd.availableKernelModules = [ "tpm_tis" ];
      environment.systemPackages = with pkgs; [
        cryptsetup
        sbctl
      ];

      specialisation.generation1.configuration = secureBootSystem { };
      # A routine update that also changes the initrd.
      specialisation.generation2.configuration = secureBootSystem {
        boot.initrd.systemd.contents."/etc/t480-test-generation".text = "2";
        environment.etc."t480-test-generation".text = "2";
      };
    };

  testScript =
    { nodes, ... }:
    let
      toplevel = name: nodes.machine.specialisation.${name}.configuration.system.build.toplevel;
    in
    # python
    ''
      import base64
      import datetime
      import json

      luks_uuid = "${luksUuid}"
      volume_key_b64 = base64.b64encode(bytes.fromhex("${volumeKeyHex}")).decode()
      generation1 = "${toplevel "generation1"}"
      generation2 = "${toplevel "generation2"}"
      profiles = "/nix/var/nix/profiles"
      pin_prompt = "Please enter TPM2 PIN"
      passphrase_prompt = "Please enter passphrase for disk cryptroot"
      # Without a timeout, a wait for a message that never comes blocks until
      # the global timeout.
      timeout = datetime.timedelta(minutes=3)


      def reboot(*answers):
          """Power-cycle the VM and answer the unlock prompts in order."""
          machine.succeed("sync")
          machine.crash()
          machine.start()
          for prompt, answer in answers:
              machine.wait_for_console_text(prompt, timeout=timeout)
              machine.send_console(answer + "\n")
          machine.wait_for_unit("multi-user.target", timeout=timeout)


      def current_system():
          return machine.succeed("readlink -f /run/current-system").strip()


      def sbctl_status():
          return json.loads(machine.succeed("sbctl status --json"))


      with subtest("install the signed first generation and enroll the owner keys in Setup Mode"):
          machine.start()
          machine.wait_for_unit("multi-user.target")
          assert sbctl_status()["setup_mode"]
          machine.succeed("sbctl create-keys")

          machine.succeed(f"echo {volume_key_b64} | base64 -d > /tmp/vk")
          machine.succeed(
              "echo -n ${passphrase} | cryptsetup luksFormat -q --type luks2 --iter-time 1 "
              f"--uuid {luks_uuid} --key-size 512 --volume-key-file /tmp/vk /dev/vdb -"
          )
          machine.succeed("echo -n ${passphrase} | cryptsetup open -q /dev/vdb cryptroot -")
          machine.succeed("mkfs.ext4 -q /dev/mapper/cryptroot")
          # On the T480, the keys are created on the encrypted root. Here the
          # base system creates them, so copy them there for later installs.
          machine.succeed("mkdir -p /mnt && mount /dev/mapper/cryptroot /mnt")
          machine.succeed("mkdir -p /mnt/var/lib && cp -a /var/lib/sbctl /mnt/var/lib/")
          machine.succeed("umount /mnt && cryptsetup close cryptroot")

          # lzbt signs the generations in the system profile, not the
          # toplevel that switch-to-configuration passes to it.
          machine.succeed(f"rm -f {profiles}/system {profiles}/system-*-link")
          machine.succeed(f"ln -s {generation1} {profiles}/system-1-link")
          machine.succeed(f"ln -s system-1-link {profiles}/system")
          machine.succeed(f"{generation1}/bin/switch-to-configuration boot")
          print(machine.succeed("find /boot -type f | sort"))

          # #25 enrolls only the owner keys. sbctl refuses when the TPM event
          # log has any EV_EFI_BOOT_SERVICES_DRIVER event, also one from a
          # firmware volume, so the T480 needs the override too.
          machine.succeed("sbctl enroll-keys --yes-this-might-brick-my-machine")
          status = sbctl_status()
          assert status["installed"] and not status["setup_mode"], status
          enrolled = json.loads(machine.succeed("sbctl list-enrolled-keys --json"))
          names = {v: [c["Subject"]["CommonName"] for c in enrolled[v]] for v in ("PK", "KEK", "DB")}
          assert names == {"PK": ["Platform Key"], "KEK": ["Key Exchange Key"], "DB": ["Database Key"]}, names

      with subtest("enforced Secure Boot boots the signed generation with passphrase unlock"):
          reboot((passphrase_prompt, "${passphrase}"))
          assert "Secure Boot: enabled (user)" in machine.succeed("bootctl status")
          assert current_system() == generation1
          # sbctl finds the keys through /etc/sbctl/sbctl.conf.
          status = sbctl_status()
          assert status["installed"] and status["secure_boot"], status
          assert machine.succeed("stat -c %a /var/lib/sbctl").strip() == "700"
          print(machine.succeed("find /boot -type f | sort"))
          print(machine.succeed("sbctl verify 2>&1 || true"))

      with subtest("enroll a TPM2 token bound to PCR 7, a zero PCR 15, and a PIN"):
          machine.succeed(
              "PASSWORD=${passphrase} NEWPIN=${pin} systemd-cryptenroll --tpm2-device=auto "
              "--tpm2-pcrs=7+15:sha256=${zeroPcr} --tpm2-with-pin=yes /dev/vdb"
          )
          metadata = json.loads(machine.succeed("cryptsetup luksDump --dump-json-metadata /dev/vdb"))
          tokens = [t for t in metadata["tokens"].values() if t["type"] == "systemd-tpm2"]
          assert len(tokens) == 1, tokens
          token = tokens[0]
          assert token["tpm2-pcrs"] == [7, 15], token
          assert token["tpm2-pcr-bank"] == "sha256", token
          assert token["tpm2-pin"] is True, token

      with subtest("a wrong PIN is refused, and the correct PIN unlocks"):
          reboot((pin_prompt, "000000"), (pin_prompt, "${pin}"))
          assert current_system() == generation1
          print(machine.succeed("journalctl -b -o cat --no-pager -u systemd-cryptsetup@cryptroot.service"))

      with subtest("after unlock, PCR 15 stops a second unseal, even with the correct PIN"):
          out = machine.fail("PIN=${pin} systemd-cryptenroll --unlock-tpm2-device=auto --recovery-key /dev/vdb 2>&1")
          assert "TPM policy does not match current system state" in out, out

      with subtest("a routine update with a new initrd still unlocks with the PIN"):
          initrd1 = machine.succeed(f"readlink -f {generation1}/initrd")
          initrd2 = machine.succeed(f"readlink -f {generation2}/initrd")
          assert initrd1 != initrd2
          machine.succeed(f"mkdir -p {profiles}")
          machine.succeed(f"ln -sfn {generation1} {profiles}/system-1-link")
          machine.succeed(f"ln -sfn {generation2} {profiles}/system-2-link")
          machine.succeed(f"ln -sfn system-2-link {profiles}/system")
          machine.succeed(f"{generation2}/bin/switch-to-configuration boot")
          reboot((pin_prompt, "${pin}"))
          assert current_system() == generation2
          assert machine.succeed("cat /etc/t480-test-generation").strip() == "2"

      with subtest("a rollback to the first generation unlocks with the PIN"):
          entries = machine.succeed("ls /boot/EFI/Linux").split()
          first = [e for e in entries if e.startswith("nixos-generation-1-")]
          assert len(first) == 1, entries
          machine.succeed(f"bootctl set-oneshot {first[0]}")
          reboot((pin_prompt, "${pin}"))
          assert current_system() == generation1

      with subtest("with Secure Boot off, TPM unlock fails even with the correct PIN"):
          # sbctl reset removes the owner PK, so the firmware returns to Setup
          # Mode and stops enforcing Secure Boot. This changes PCR 7.
          machine.succeed("sbctl reset")
          reboot((pin_prompt, "${pin}"), (passphrase_prompt, "${passphrase}"))
          assert "Secure Boot: disabled (setup)" in machine.succeed("bootctl status")
          print(machine.succeed("journalctl -b -o cat --no-pager -u systemd-cryptsetup@cryptroot.service"))
    '';
}
