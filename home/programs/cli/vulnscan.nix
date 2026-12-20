{
  programs.vulnscan = {
    enable = true;

    # vulnix matches CVEs to packages by name only. A CVE for a different
    # product with the same name shows up as a finding. Each rule names the
    # product that the CVE is for. Add a rule only after you read the CVE.
    whitelist = {
      codex = {
        cve = [ "CVE-2021-43635" ];
        comment = "Codex notebook web app, not the OpenAI Codex CLI";
      };
      dash = {
        cve = [ "CVE-2024-21485" ];
        comment = "Plotly Dash for Python, not the dash shell";
      };
      dbus-1 = {
        cve = [
          "CVE-2022-42010"
          "CVE-2022-42011"
          "CVE-2022-42012"
        ];
        comment = "The NixOS /etc/dbus-1 configuration directory, not D-Bus version 1";
      };
      git = {
        cve = [
          "CVE-2021-21684"
          "CVE-2022-30947"
          "CVE-2022-36882"
          "CVE-2022-36883"
          "CVE-2022-36884"
          "CVE-2022-38663"
        ];
        comment = "Jenkins Git plugin, not git";
      };
      malcontent = {
        cve = [
          "CVE-2026-24845"
          "CVE-2026-28407"
        ];
        comment = "Chainguard malcontent supply-chain scanner, not GNOME malcontent";
      };
      orc = {
        cve = [ "CVE-2025-47436" ];
        comment = "Apache ORC file format, not the GStreamer Orc compiler";
      };
      shellcheck = {
        cve = [ "CVE-2021-28794" ];
        comment = "ShellCheck extension for VS Code, not shellcheck";
      };
      snappy = {
        cve = [
          "CVE-2023-28115"
          "CVE-2023-41330"
        ];
        comment = "KnpLabs Snappy PHP library, not Google Snappy";
      };
      vhs = {
        cve = [ "CVE-2021-28381" ];
        comment = "VHS ViewHelpers extension for TYPO3, not charmbracelet vhs";
      };
      zlib = {
        cve = [
          "CVE-2023-6992"
          "CVE-2026-27820"
        ];
        comment = "Cloudflare zlib fork and the Ruby zlib gem, not zlib";
      };
    };
  };
}
