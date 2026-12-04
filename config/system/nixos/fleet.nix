{ config, lib, pkgs, ... }:
let
  cfg = config.settings.fleet;
  hasCache = cfg.cacheUrl != "" && cfg.cachePublicKey != "";
  lockArgs = lib.concatStringsSep " " cfg.locks;
in {
  config = lib.mkMerge [
    (lib.mkIf hasCache {
      nix.settings = {
        extra-substituters = [ cfg.cacheUrl ];
        extra-trusted-public-keys = [ cfg.cachePublicKey ];
      };
    })
    (lib.mkIf cfg.enable {
      systemd.tmpfiles.rules = [
        "d ${cfg.stateDir} 0755 root root -"
        "d ${cfg.stateDir}/locks 0755 root root -"
        "d ${cfg.stateDir}/receipts 0755 root root -"
      ];

      systemd.services.btrc-fleet-agent = {
        description = "btrc declarative test fleet agent (${cfg.nodeName})";
        wantedBy = [ "multi-user.target" ];
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        path = [ pkgs.util-linux pkgs.git pkgs.nix pkgs.python3 ];
        environment = {
          BTRC_FLEET_NODE = if cfg.nodeName != "" then cfg.nodeName else config.networking.hostName;
          BTRC_FLEET_COST_TIER = cfg.costTier;
          BTRC_FLEET_TRUSTED_OWNER = cfg.trustedOwner;
          BTRC_FLEET_LOCKS = lockArgs;
          BTRC_FLEET_STATE_DIR = cfg.stateDir;
        };
        serviceConfig = {
          Type = "simple";
          Restart = "on-failure";
          RestartSec = "5s";
          StateDirectory = "btrc-fleet";
          ExecStart = pkgs.writeShellScript "btrc-fleet-agent" ''
            set -euo pipefail
            mkdir -p "$BTRC_FLEET_STATE_DIR/locks" "$BTRC_FLEET_STATE_DIR/receipts"
            printf '{"node":"%s","cost_tier":"%s","trusted_owner":"%s","locks":"%s"}\n' \
              "$BTRC_FLEET_NODE" "$BTRC_FLEET_COST_TIER" "$BTRC_FLEET_TRUSTED_OWNER" "$BTRC_FLEET_LOCKS" \
              > "$BTRC_FLEET_STATE_DIR/node.json"
            exec sleep infinity
          '';
        };
      };
    })
  ];
}
