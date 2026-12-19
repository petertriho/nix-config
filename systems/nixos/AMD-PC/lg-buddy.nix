{ config, inputs, ... }:
{
  imports = [ inputs.lg-buddy.nixosModules.default ];

  # home/hosts/AMD-PC.nix enables the matching Home Manager module.
  services.lg-buddy = {
    enable = true;
    user = config.user;
  };

  # lg-buddy makes 6 wake attempts and sleeps this long after each one. After a
  # long standby, WebOS can take a few minutes to accept commands. The upstream
  # delays of 2 to 12 s end too early. 45 s spreads the attempts over about
  # 240 s.
  systemd.services.LG_Buddy.environment.LG_BUDDY_STARTUP_RETRY_DELAY_SECS = "45";
}
