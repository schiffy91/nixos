{ config, lib, options, ... }:
let
  mesh = config.settings.fleet.mesh;
  isNixOS = options.networking ? wireguard;
  localHost =
    if config.settings.fleet.nodeName != "" then config.settings.fleet.nodeName
    else if (config.networking.hostName or null) != null && (config.networking.hostName or "") != "" then config.networking.hostName
    else if !isNixOS then "mbp21"
    else "";

  localCatalogHost = config.settings.fleet.hosts.${localHost} or null;
  resolvedAddress =
    if mesh.address != "" then mesh.address
    else if localCatalogHost != null && localCatalogHost.meshIp != "" then "${localCatalogHost.meshIp}/24"
    else "";

  # Derive peers automatically from fleet hosts that declare a WireGuard public key and mesh IP,
  # merged with explicit settings.fleet.mesh.peers overrides.
  catalogPeers = lib.mapAttrsToList (_: host: {
    publicKey = host.meshPublicKey;
    allowedIPs = [ "${host.meshIp}/32" ];
    endpoint = host.meshEndpoint;
    persistentKeepalive = 25;
  }) (lib.filterAttrs (name: host:
    name != localHost && host.enabled && host.meshPublicKey != "" && host.meshIp != ""
  ) config.settings.fleet.hosts);

  explicitPeers = lib.mapAttrsToList (_: peer: {
    inherit (peer) publicKey allowedIPs endpoint persistentKeepalive;
  }) mesh.peers;

  allPeers = catalogPeers ++ explicitPeers;

  formatPeer = peer: {
    inherit (peer) publicKey allowedIPs;
  } // lib.optionalAttrs (peer.endpoint != null && peer.endpoint != "") {
    inherit (peer) endpoint;
  } // lib.optionalAttrs (peer.persistentKeepalive != null) {
    inherit (peer) persistentKeepalive;
  };

  assertions = lib.optionals mesh.enable [
    {
      assertion = resolvedAddress != "";
      message = "settings.fleet.mesh.enable requires settings.fleet.mesh.address or settings.fleet.hosts.<host>.meshIp";
    }
    {
      assertion = mesh.privateKeyFile != "" && lib.hasPrefix "/" mesh.privateKeyFile && !(lib.hasPrefix "/nix/store/" mesh.privateKeyFile);
      message = "settings.fleet.mesh.privateKeyFile must be an absolute path outside the Nix store";
    }
  ];

  nixosConfig = lib.mkIf mesh.enable {
    settings.disk.immutability.persist.paths = [ (builtins.dirOf mesh.privateKeyFile) ];
    networking.wireguard.interfaces.${mesh.interface} = {
      ips = [ resolvedAddress ];
      listenPort = mesh.listenPort;
      privateKeyFile = mesh.privateKeyFile;
      peers = map formatPeer allPeers;
    };
    networking.firewall = lib.mkIf mesh.openFirewall {
      allowedUDPPorts = [ mesh.listenPort ];
      interfaces.${mesh.interface}.allowedTCPPorts = lib.optional config.services.openssh.enable 22;
    };
  };

  darwinConfig = lib.mkIf mesh.enable {
    networking.wg-quick.interfaces.${mesh.interface} = {
      address = [ resolvedAddress ];
      listenPort = mesh.listenPort;
      privateKeyFile = mesh.privateKeyFile;
      peers = map formatPeer allPeers;
    };
  };
in {
  config = lib.mkMerge [
    { inherit assertions; }
    (if isNixOS then nixosConfig else darwinConfig)
  ];
}
