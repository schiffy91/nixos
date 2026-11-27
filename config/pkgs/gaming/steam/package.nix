{ pkgs, inputs }:
(import ../lib/build-tools.nix { inherit pkgs inputs; }) {
  name = "steam-tools";
  sources = [ ./src ../lib/ModTree.btrc ];
  # src/btrc.toml names the Steam package of schiffy91/steam-cli beside src, where `make` links it in a checkout.
  preBuild = "ln -s ${inputs.steam-cli} pkgs/gaming/steam/steam-cli";
  programs = {
    configure-steam-apps = "steam/src/Configure.btrc";
    install-steam-shortcuts = "steam/src/InstallShortcuts.btrc";
  };
}
