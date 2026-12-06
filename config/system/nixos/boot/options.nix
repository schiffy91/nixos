{ lib, pkgs, ... }:
let
  mkSetting = type: defaultValue: lib.mkOption { inherit type; default = defaultValue; };
in {
  options = with lib.types; {
    settings.boot.method = mkSetting (enum [ "Disk-Operation" "Standard-Boot" "Secure-Boot"]) "Standard-Boot";
    settings.boot.kernelPackages = mkSetting raw pkgs.linuxPackages_latest;
    settings.boot.touchKeyboard = mkSetting bool false;  # no attached keyboard: every prompt needs an on-screen one
    settings.boot.plymouth.enable = mkSetting bool true;
    settings.boot.plymouth.drmDevice = mkSetting str "";
    settings.boot.pkiBundle = mkSetting str "/var/lib/sbctl";
    settings.boot.autoEnrollKeys = mkSetting bool false; # retained for an actionable error; firmware enrollment is explicit
    settings.boot.previousGenerationLimit = mkSetting int 3;
    settings.boot.timeout = mkSetting int 3;
    settings.boot.initrdSsh.enable = mkSetting bool false;
    settings.boot.initrdSsh.port = mkSetting port 2222;
    settings.boot.initrdSsh.interface = mkSetting str ""; # empty falls back to settings.networking.primaryInterface, then any ethernet NIC
    settings.boot.initrdSsh.kernelModules = mkSetting (listOf str) [ "atlantic" ];
    settings.boot.initrdSsh.hostKeyPath = mkSetting str "/etc/secrets/initrd/ssh_host_ed25519_key"; # persisted path outside the Nix store
    settings.boot.initrdSsh.staticAddress = mkSetting str ""; # optional CIDR (e.g. 192.168.50.67/24); empty uses DHCPv4
    settings.boot.initrdSsh.gateway = mkSetting str "";
    settings.tpm.device = mkSetting str "/dev/tpmrm0";
    settings.tpm.versionPath = mkSetting str "/sys/class/tpm/tpm0/tpm_version_major";
  };
}
