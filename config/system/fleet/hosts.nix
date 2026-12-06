{ config, lib, pkgs, ... }:
let
  adminUser = config.settings.users.admin.username;
  agentUser = config.settings.users.agent.username;
  localHost =
    if config.settings.fleet.nodeName != "" then config.settings.fleet.nodeName
    else if (config.networking.hostName or null) != null && (config.networking.hostName or "") != "" then config.networking.hostName
    else if pkgs.stdenv.hostPlatform.isDarwin then "mbp21"
    else "";

  defaultHosts = {
    FRACTAL-NORTH = {
      enabled = lib.mkDefault true;
      tier = lib.mkDefault "owned";
      sshHost = lib.mkDefault "FRACTAL-NORTH.local";
      sshUser = lib.mkDefault agentUser;
      adminUser = lib.mkDefault adminUser;
      lanIp = lib.mkDefault "192.168.50.67";
      meshIp = lib.mkDefault "";
      sshPort = lib.mkDefault 22;
      initrdSshPort = lib.mkDefault 2222;
      wolMac = lib.mkDefault "08:bf:b8:b9:2d:88";
      wolBroadcast = lib.mkDefault "192.168.50.255";
      wolPort = lib.mkDefault 9;
      sessionUnlock = lib.mkDefault true;
      cpus = lib.mkDefault 16;
      ramGiB = lib.mkDefault 62;
      locks = lib.mkDefault [ "gpu:nvidia" "kvm" ];
      capabilities = {
        os = lib.mkDefault [ "linux" "windows" ];
        arch = lib.mkDefault [ "x86_64" ];
        gpu = lib.mkDefault [ "nvidia-cuda" "nvidia-vulkan" "d3d12" ];
        display = lib.mkDefault [ "wayland" ];
        isolation = lib.mkDefault [ "sandbox" "bare-metal" "vm-ephemeral" "vm-vfio" ];
        kvm = lib.mkDefault true;
        svmImages = lib.mkDefault [ "windows11-x64-btrc" ];
        caches = lib.mkDefault [ "nix-store" "btrcc" "zig" ];
      };
    };

    mbp21 = {
      enabled = lib.mkDefault true;
      tier = lib.mkDefault "owned";
      sshHost = lib.mkDefault "mbp21.local";
      sshUser = lib.mkDefault adminUser;
      adminUser = lib.mkDefault adminUser;
      lanIp = lib.mkDefault "";
      meshIp = lib.mkDefault "";
      sshPort = lib.mkDefault 22;
      initrdSshPort = lib.mkDefault 0;
      wolMac = lib.mkDefault "";
      wolBroadcast = lib.mkDefault "192.168.50.255";
      wolPort = lib.mkDefault 9;
      sessionUnlock = lib.mkDefault false;
      cpus = lib.mkDefault 10;
      ramGiB = lib.mkDefault 64;
      locks = lib.mkDefault [ "gui:cocoa" ];
      capabilities = {
        os = lib.mkDefault [ "macos" "linux" ];
        arch = lib.mkDefault [ "arm64" ];
        gpu = lib.mkDefault [ "apple-metal" ];
        display = lib.mkDefault [ "cocoa" ];
        isolation = lib.mkDefault [ "sandbox" "bare-metal" "vm-ephemeral" ];
        kvm = lib.mkDefault false;
        svmImages = lib.mkDefault [];
        caches = lib.mkDefault [ "nix-store" "btrcc" "zig" ];
      };
    };

    STEAM-DECK-OLED = {
      enabled = lib.mkDefault true;
      tier = lib.mkDefault "owned";
      sshHost = lib.mkDefault "STEAM-DECK-OLED.local";
      sshUser = lib.mkDefault agentUser;
      adminUser = lib.mkDefault adminUser;
      lanIp = lib.mkDefault "192.168.50.52";
      meshIp = lib.mkDefault "";
      sshPort = lib.mkDefault 22;
      initrdSshPort = lib.mkDefault 0;
      wolMac = lib.mkDefault "";
      wolBroadcast = lib.mkDefault "192.168.50.255";
      wolPort = lib.mkDefault 9;
      sessionUnlock = lib.mkDefault false;
      cpus = lib.mkDefault 8;
      ramGiB = lib.mkDefault 16;
      locks = lib.mkDefault [ "display:wayland" ];
      capabilities = {
        os = lib.mkDefault [ "linux" ];
        arch = lib.mkDefault [ "x86_64" ];
        gpu = lib.mkDefault [ "amd-vulkan" ];
        display = lib.mkDefault [ "wayland" ];
        isolation = lib.mkDefault [ "sandbox" "bare-metal" ];
        kvm = lib.mkDefault true;
        svmImages = lib.mkDefault [];
        caches = lib.mkDefault [ "nix-store" "btrcc" ];
      };
    };

    hetzner-cax31 = {
      enabled = lib.mkDefault false;
      tier = lib.mkDefault "hetzner";
      sshHost = lib.mkDefault "hetzner-cax31";
      sshUser = lib.mkDefault agentUser;
      adminUser = lib.mkDefault adminUser;
      lanIp = lib.mkDefault "";
      meshIp = lib.mkDefault "";
      sshPort = lib.mkDefault 22;
      initrdSshPort = lib.mkDefault 0;
      wolMac = lib.mkDefault "";
      wolBroadcast = lib.mkDefault "";
      wolPort = lib.mkDefault 9;
      sessionUnlock = lib.mkDefault false;
      cpus = lib.mkDefault 8;
      ramGiB = lib.mkDefault 16;
      locks = lib.mkDefault [];
      capabilities = {
        os = lib.mkDefault [ "linux" ];
        arch = lib.mkDefault [ "arm64" ];
        gpu = lib.mkDefault [];
        display = lib.mkDefault [];
        isolation = lib.mkDefault [ "sandbox" ];
        kvm = lib.mkDefault false;
        svmImages = lib.mkDefault [];
        caches = lib.mkDefault [ "nix-store" "btrcc" ];
      };
    };
  };

  renderHost = _: host: {
    enabled = host.enabled;
    tier = host.tier;
    ssh_host = host.sshHost;
    ssh_user = host.sshUser;
    admin_user = host.adminUser;
    lan_ip = host.lanIp;
    mesh_ip = host.meshIp;
    ssh_port = host.sshPort;
    initrd_ssh_port = host.initrdSshPort;
    session_unlock = host.sessionUnlock;
    cpus = host.cpus;
    ram_gib = host.ramGiB;
    locks = host.locks;
    wake = {
      wol_mac = host.wolMac;
      wol_broadcast = host.wolBroadcast;
      wol_port = host.wolPort;
      power_hook_kind = host.powerHook.kind;
      power_hook_endpoint = host.powerHook.endpoint;
      power_hook_command = host.powerHook.command;
    };
    capabilities = {
      os = host.capabilities.os;
      arch = host.capabilities.arch;
      gpu = host.capabilities.gpu;
      display = host.capabilities.display;
      isolation = host.capabilities.isolation;
      kvm = host.capabilities.kvm;
      svm_images = host.capabilities.svmImages;
      caches = host.capabilities.caches;
    };
  };

  devicesToml = (pkgs.formats.toml {}).generate "ci-local-devices.toml" {
    schema = 1;
    local_host = localHost;
    hosts = lib.mapAttrs renderHost config.settings.fleet.hosts;
  };
in {
  settings.fleet.hosts = defaultHosts;

  environment.etc."ci-local/devices.toml" = lib.mkIf config.settings.fleet.catalog.enable {
    source = devicesToml;
  };
}
