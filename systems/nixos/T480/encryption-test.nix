# VM test for encryption.nix (#25) with an emulated TPM. It checks the
# safeguards that run before the root mount, not the T480 hardware.
# Run it with `nix build .#checks.x86_64-linux.t480-encryption`.
{ lib, ... }:
let
  luksUuid = "2b7e1516-28ae-4d2a-a6f7-15880913cf4f";
  # A fixed volume key makes the fixate-volume-key= value known in advance:
  # HMAC-SHA256 of "cryptsetup:cryptroot:<luksUuid>", keyed with this key.
  volumeKeyHex = lib.concatMapStrings (
    i: lib.fixedWidthString 2 "0" (lib.toLower (lib.toHexString i))
  ) (lib.range 0 63);
  volumeKeyId = "9b08d08c9abd0531e61685b63a132dfc232b2dcd1ee03bf1a79262804981aebf";
  passphrase = "supersecret";

  mkMachine =
    extraConfig:
    { pkgs, ... }:
    {
      virtualisation = {
        emptyDiskImages = [ 512 ];
        memorySize = 2048;
        useBootLoader = true;
        # The encrypted root starts empty. The system closure comes from the host store.
        mountHostNixStore = true;
        # Only OVMFFull has the TCG measurements that the TPM tests need.
        efi.OVMF = pkgs.OVMFFull;
        useEFIBoot = true;
        tpm.enable = true;
      };
      boot.loader.systemd-boot.enable = true;
      boot.initrd.availableKernelModules = [ "tpm_tis" ];
      environment.systemPackages = with pkgs; [
        cryptsetup
        dosfstools
        tpm2-tools
      ];

      specialisation.encrypted.configuration = {
        imports = [
          ./encryption.nix
          extraConfig
        ];
        t480.encryption = { inherit luksUuid volumeKeyId; };
        # With the default VM filesystems, qemu-vm.nix replaces
        # boot.initrd.luks.devices with mkVMOverride, which would hide the
        # crypttab entry of the module under test.
        virtualisation.useDefaultFilesystems = false;
        virtualisation.fileSystems."/" = {
          device = "/dev/mapper/cryptroot";
          fsType = "ext4";
        };
        boot.kernelParams = lib.mkMerge [
          # Show initrd error messages on the serial console, where the test
          # reads them when the boot stops.
          [ "systemd.journald.forward_to_console=1" ]
          # The last console= becomes /dev/console, the only terminal of
          # sulogin in emergency mode. The test instrumentation puts tty0 last.
          (lib.mkAfter [ "console=ttyS0" ])
        ];
        # The test instrumentation waits 300 s for a missing device. The
        # failed /boot subtest waits for the missing ESP in every attempt.
        virtualisation.fileSystems."/boot".options = [ "x-systemd.device-timeout=10s" ];
      };
    };
in
{
  name = "t480-encryption";
  # A VM that never reaches its backdoor shell blocks the driver until this
  # limit. The full test normally takes a few minutes.
  globalTimeout = 1200;

  nodes = {
    measured = mkMachine { };
    substitute = mkMachine { };
    # systemd uses the last copy of a kernel parameter, so this turns off the
    # PCR 15 measurement that encryption.nix turns on.
    unmeasured = mkMachine { boot.kernelParams = lib.mkAfter [ "systemd.tpm2_measured_os=no" ]; };
  };

  testScript =
    { nodes, ... }:
    let
      toplevel = name: nodes.${name}.specialisation.encrypted.configuration.system.build.toplevel;
    in
    # python
    ''
      import base64
      import datetime
      import json
      import time

      luks_uuid = "${luksUuid}"
      volume_key_id = "${volumeKeyId}"
      volume_key_b64 = base64.b64encode(bytes.fromhex("${volumeKeyHex}")).decode()
      hibernate_location = "/sys/firmware/efi/efivars/HibernateLocation-8cf2644b-4b0b-428f-9387-6d876050dc67"
      # Without a timeout, a console wait for a message that never comes blocks
      # until the global timeout.
      console_timeout = datetime.timedelta(minutes=3)


      def install(machine, toplevel, fixed_key):
          """Create the LUKS2 root on /dev/vdb and make the encrypted specialisation the default entry."""
          machine.wait_for_unit("multi-user.target")
          key_args = ""
          if fixed_key:
              machine.succeed(f"echo {volume_key_b64} | base64 -d > /tmp/vk")
              key_args = "--key-size 512 --volume-key-file /tmp/vk"
          machine.succeed(
              "echo -n ${passphrase} | cryptsetup luksFormat -q --type luks2 --iter-time 1 "
              f"--uuid {luks_uuid} {key_args} /dev/vdb -"
          )
          machine.succeed("echo -n ${passphrase} | cryptsetup open -q /dev/vdb cryptroot -")
          machine.succeed("mkfs.ext4 -q /dev/mapper/cryptroot")
          machine.succeed("cryptsetup close cryptroot")
          machine.succeed(f"{toplevel}/bin/switch-to-configuration boot")
          machine.succeed("sync")
          machine.crash()


      def boot_with_passphrase(machine):
          machine.start()
          machine.wait_for_console_text("Please enter passphrase for disk cryptroot", timeout=console_timeout)
          machine.send_console("${passphrase}\n")


      def journal(machine):
          return machine.succeed("journalctl -b -o cat --no-pager")


      def first_line(lines, *needles):
          for i, line in enumerate(lines):
              if all(n in line for n in needles):
                  return i
          raise AssertionError(f"no journal line contains {needles}")


      def answer_sulogin(machine, text):
          """Wait for the locked-root notice of sulogin, then type text on the serial console."""
          machine.wait_for_console_text("the root account is locked", timeout=console_timeout)
          machine.wait_for_console_text(r"Press Enter to continue\.", timeout=console_timeout)
          # sulogin discards console input that arrives before it starts to read.
          time.sleep(2)
          machine.send_console(text)


      start_all()
      install(measured, "${toplevel "measured"}", fixed_key=True)
      install(substitute, "${toplevel "substitute"}", fixed_key=False)
      install(unmeasured, "${toplevel "unmeasured"}", fixed_key=True)

      with subtest("passphrase unlock measures PCR 15, and the guard passes"):
          boot_with_passphrase(measured)
          measured.wait_for_unit("multi-user.target")
          assert "/dev/mapper/cryptroot on / type ext4" in measured.succeed("mount")

          pcr = measured.succeed("tpm2_pcrread sha256:15")
          assert int(pcr.split("15:")[1].strip(), 16) != 0, pcr

          records = [
              json.loads(r)
              for r in measured.succeed("cat /run/log/systemd/tpm2-measure.log").split("\x1e")
              if r.strip()
          ]
          volume = [r for r in records if r.get("pcr") == 15 and f"cryptsetup:cryptroot:{luks_uuid}" in json.dumps(r)]
          assert len(volume) == 1, volume
          digest = [d["digest"] for d in volume[0]["digests"] if d["hashAlg"] == "sha256"]
          assert digest == [volume_key_id], digest

          # systemd logs job messages with the unit description, not the unit name.
          lines = journal(measured).splitlines()
          extended = first_line(lines, f"Extended PCR index 15 with 'cryptsetup:cryptroot:{luks_uuid}'")
          guard = first_line(lines, "Finished", "Require a nonzero PCR 15 after root unlock")
          fsck = first_line(lines, "Starting", "File System Check on /dev/mapper/cryptroot")
          mount = first_line(lines, "Mounting", "/sysroot...")
          assert extended < guard < fsck < mount, (extended, guard, fsck, mount)

      with subtest("credential import is off, zram is the only swap, and root is locked"):
          assert "systemd.import_credentials=no is set, skipping importing of credentials." in journal(measured)
          assert measured.succeed("swapon --show=NAME --noheadings").split() == ["/dev/zram0"]
          assert measured.succeed("getent shadow root").split(":")[1] == "!"

      with subtest("a HibernateLocation EFI variable does not start a resume"):
          location = json.dumps({"uuid": "00000000-0000-4000-8000-000000000001", "offset": 0, "osReleaseId": "nixos"})
          payload = base64.b64encode(b"\x07\x00\x00\x00" + location.encode("utf-16-le")).decode()
          measured.succeed(f"echo {payload} | base64 -d > {hibernate_location}")
          measured.succeed(f"test -e {hibernate_location}")
          measured.succeed("sync")
          measured.crash()
          boot_with_passphrase(measured)
          measured.wait_for_unit("multi-user.target")
          assert "Found 'noresume' on the kernel command line, exiting." in journal(measured)
          # The initrd resume unit never ran.
          assert measured.succeed("journalctl -b -q -o cat -u systemd-hibernate-resume.service").strip() == ""
          # In stage 2, systemd-hibernate-clear.service reads the variable only
          # to delete it. Its log lines also show that the variable was set.
          # The unit runs early, and when journald is not ready yet, its
          # messages reach the journal through the kernel log without the unit
          # name. Only its --clear mode logs the "Successfully cleared" line.
          boot_log = journal(measured)
          assert "Reported hibernation image" in boot_log
          assert "Successfully cleared HibernateLocation EFI variable." in boot_log
          measured.fail(f"test -e {hibernate_location}")

      # A new ESP label removes the /boot device, as a changed FAT serial does
      # on the T480. The firmware still boots from the partition. Stage 2 then
      # stops in emergency mode before the backdoor starts, so the test uses
      # the serial console only.
      with subtest("a failed /boot mount in stage 2 gives no shell"):
          esp = measured.succeed("findmnt -n -o SOURCE /boot").strip()
          measured.succeed("umount /boot")
          measured.succeed(f"fatlabel {esp} NOESP")
          measured.succeed("sync")
          measured.crash()
          boot_with_passphrase(measured)
          measured.wait_for_console_text(r"Dependency failed for /boot\.", timeout=console_timeout)
          # After Enter, systemd-sulogin-shell starts the default target again,
          # and the /boot failure starts the next emergency mode.
          answer_sulogin(measured, "\n")
          # A root shell would print shell-42. sulogin reads the line without
          # echo and starts the next attempt.
          answer_sulogin(measured, "echo shell-$((6*7))\n")
          measured.wait_for_console_text("the root account is locked", timeout=console_timeout)
          assert "shell-42" not in measured.get_console_log()

      # The console shows unit descriptions, not unit names. After the failure,
      # the initrd panics (boot.panic_on_fail from the test instrumentation),
      # and QEMU exits. crash() would wait for a reply from the QEMU monitor
      # after QEMU exited, so wait for the power-off instead.
      with subtest("fixate-volume-key= rejects a volume with the same UUID and another key"):
          boot_with_passphrase(substitute)
          substitute.wait_for_console_text(f"does not match the expectation: '{volume_key_id}'", timeout=console_timeout)
          substitute.wait_for_console_text(r"Failed to start Cryptography Setup for cryptroot\.", timeout=console_timeout)
          substitute.wait_for_shutdown(timeout=console_timeout)

      with subtest("without the PCR 15 measurement, the guard stops the boot before sysroot.mount"):
          boot_with_passphrase(unmeasured)
          unmeasured.wait_for_console_text("SHA-256 PCR 15 is missing or zero after root unlock", timeout=console_timeout)
          unmeasured.wait_for_console_text(r"Dependency failed for /sysroot\.", timeout=console_timeout)
          unmeasured.wait_for_shutdown(timeout=console_timeout)
    '';
}
