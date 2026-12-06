{ lib, ... }:
let
  mkSetting = type: defaultValue: lib.mkOption { inherit type; default = defaultValue; };
  powerHookType = with lib.types; submodule {
    options = {
      kind = mkSetting (enum [ "none" "smartplug" "ipkvm" ]) "none";
      endpoint = mkSetting str "";
      command = mkSetting (listOf str) [];
    };
  };
  capabilitiesType = with lib.types; submodule {
    options = {
      os = mkSetting (listOf str) [];
      arch = mkSetting (listOf str) [];
      gpu = mkSetting (listOf str) [];
      display = mkSetting (listOf str) [];
      isolation = mkSetting (listOf str) [];
      kvm = mkSetting bool false;
      svmImages = mkSetting (listOf str) [];
      caches = mkSetting (listOf str) [];
    };
  };
  hostType = with lib.types; submodule {
    options = {
      enabled = mkSetting bool true;
      tier = mkSetting (enum [ "owned" "hetzner" "cloud-burst" ]) "owned";
      sshHost = mkSetting str "";
      sshUser = mkSetting str "agent";
      adminUser = mkSetting str "alexanderschiffhauer";
      lanIp = mkSetting str "";
      meshIp = mkSetting str "";
      meshPublicKey = mkSetting str "";
      meshEndpoint = mkSetting (nullOr str) null;
      sshPort = mkSetting port 22;
      initrdSshPort = mkSetting int 0;
      wolMac = mkSetting str "";
      wolBroadcast = mkSetting str "";
      wolPort = mkSetting port 9;
      powerHook = mkSetting powerHookType {};
      sessionUnlock = mkSetting bool false;
      cpus = mkSetting int 1;
      ramGiB = mkSetting int 1;
      locks = mkSetting (listOf str) [];
      capabilities = mkSetting capabilitiesType {};
    };
  };
  meshPeerType = with lib.types; submodule {
    options = {
      publicKey = mkSetting str "";
      allowedIPs = mkSetting (listOf str) [];
      endpoint = mkSetting (nullOr str) null;
      persistentKeepalive = mkSetting (nullOr int) 25;
    };
  };
in {
  options.settings.fleet = with lib.types; {
    catalog.enable = mkSetting bool true;
    hosts = mkSetting (attrsOf hostType) {};
    mesh = {
      enable = mkSetting bool false;
      interface = mkSetting str "wg-fleet";
      subnet = mkSetting str "10.77.0.0/24";
      address = mkSetting str "";
      listenPort = mkSetting port 51820;
      privateKeyFile = mkSetting str "/etc/secrets/fleet-mesh/private.key";
      openFirewall = mkSetting bool true;
      peers = mkSetting (attrsOf meshPeerType) {};
    };
  };
}
