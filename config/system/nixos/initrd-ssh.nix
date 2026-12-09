{ config, lib, pkgs, ... }:
let
  cfg = config.settings.boot.initrdSsh;
  interface =
    if cfg.interface != "" then cfg.interface
    else config.settings.networking.primaryInterface;
  askPassword = lib.getExe' config.boot.initrd.systemd.package "systemd-tty-ask-password-agent";
  initrdUnlock = pkgs.writeScript "initrd-unlock" ''
    #!/bin/sh
    if [ "$#" -gt 0 ]; then
      exec /bin/sh "$@"
    fi
    exec ${askPassword} --watch
  '';
  ensureHostKey = ''
    key=${lib.escapeShellArg cfg.hostKeyPath}
    if [ ! -f "$key" ]; then
      ${pkgs.coreutils}/bin/mkdir -p -m 0700 "$(${pkgs.coreutils}/bin/dirname "$key")"
      ${pkgs.openssh}/bin/ssh-keygen -q -t ed25519 -N "" -f "$key"
      ${pkgs.coreutils}/bin/chmod 0600 "$key"
    fi
  '';
in {
  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.hostKeyPath != "" && lib.hasPrefix "/" cfg.hostKeyPath && !(lib.hasPrefix "/nix/store/" cfg.hostKeyPath);
        message = "settings.boot.initrdSsh.hostKeyPath must be an absolute path outside the Nix store";
      }
      {
        assertion = config.settings.users.admin.authorizedKeys != [];
        message = "settings.boot.initrdSsh.enable requires at least one key in settings.users.admin.authorizedKeys";
      }
    ];

    settings.disk.immutability.persist.paths = [ (builtins.dirOf cfg.hostKeyPath) ];

    system.activationScripts.initrd-ssh-host-key = {
      deps = [ "etc" ];
      text = ensureHostKey;
    };

    boot.initrd = {
      availableKernelModules = cfg.kernelModules;
      network = {
        enable = true;
        flushBeforeStage2 = true;
        ssh = {
          enable = true;
          port = cfg.port;
          authorizedKeys = config.settings.users.admin.authorizedKeys;
          hostKeys = [ cfg.hostKeyPath ];
        };
      };
      systemd = {
        extraBin.initrd-unlock = initrdUnlock;
        users.root.shell = "/bin/initrd-unlock";
        network = {
          enable = true;
          wait-online.enable = false;
          networks."10-initrd-ssh" = {
            matchConfig = if interface != "" then { Name = interface; } else { Type = "ether"; };
            networkConfig =
              if cfg.staticAddress != "" then {
                Address = cfg.staticAddress;
              } // lib.optionalAttrs (cfg.gateway != "") {
                Gateway = cfg.gateway;
              } else {
                DHCP = "ipv4";
              };
            linkConfig.RequiredForOnline = "no";
          };
        };
      };
    };
  };
}
