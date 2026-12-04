{ lib, ... }:
let
  mkSetting = type: defaultValue: lib.mkOption { inherit type; default = defaultValue; };
in {
  options.settings.fleet = with lib.types; {
    enable = mkSetting bool false;
    nodeName = mkSetting str "";
    costTier = mkSetting (enum [ "owned" "hetzner" "cloud-burst" ]) "owned";
    trustedOwner = mkSetting str "schiffy91";
    locks = mkSetting (listOf str) [];
    stateDir = mkSetting str "/var/lib/btrc-fleet";
    cacheUrl = mkSetting str "";
    cachePublicKey = mkSetting str "";
  };
}
