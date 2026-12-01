# nixcfg brew:casks rewrites the version and sha256 lines.
cask "kiri" do
  arch arm: "arm64", intel: "x86_64"

  version "0.3.0"
  sha256 arm:   "efa89acd6fa0223b417a23d36e86eaa3f03c32f5ec348b15ab9a0ac703ef1282",
         intel: "3e5edd4b944a5de487cdecf3c3900e5c072e4744a58cb121817aeb9b6953e03d"

  url "https://github.com/libracoder/kiri/releases/download/v#{version}/Kiri-#{version}-#{arch}.dmg"
  name "Kiri"
  desc "Container runtime for the Docker CLI, Compose and buildx"
  homepage "https://runkiri.com/"

  auto_updates true
  depends_on macos: :sonoma

  app "Kiri.app"

  # Homebrew runs uninstall directives on upgrade too, so the teardown stays
  # in zap: a launchctl directive here would delete the LaunchAgent, and
  # `kiri setup --uninstall` would also drop the docker context and resolver.
  uninstall quit: "dev.kiri.app"

  # Leave /var/run/docker.sock alone: OrbStack owns it on these hosts.
  zap launchctl: [
        "dev.kiri.daemon",
        "dev.kiri.docker-socket",
        "dev.kiri.usb",
      ],
      delete:    [
        "/etc/resolver/kiri.local",
        "/Library/PrivilegedHelperTools/dev.kiri.usb",
        "/Library/PrivilegedHelperTools/dev.kiri.usb.source",
      ],
      trash:     [
        "~/.config/fish/conf.d/kiri.fish",
        "~/.docker/buildx/activity/kiri-build",
        "~/.docker/buildx/instances/kiri",
        "~/.docker/buildx/instances/kiri-build",
        "~/.docker/contexts/meta/80d7688032dda428a5d1e0eea7ad434d219b770b7d3a0646fd58695e40107755",
        "~/.kiri",
        "~/Library/Application Support/Kiri",
        "~/Library/Caches/dev.kiri.app",
        "~/Library/WebKit/dev.kiri.app",
      ],
      rmdir:     "~/Kiri"
end
