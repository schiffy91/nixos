{ lib, systems }:
{ pkgs }:
let
  fractalStd = systems.nixosConfigurations."FRACTAL-NORTH-Standard-Boot";
  fractalSb = systems.nixosConfigurations."FRACTAL-NORTH-Secure-Boot";
  deckStd = systems.nixosConfigurations."STEAM-DECK-OLED-Standard-Boot";
  qemuStd = systems.nixosConfigurations."QEMU-x86_64-Standard-Boot";
  qemuArm = systems.nixosConfigurations."QEMU-aarch64-Standard-Boot";
  mbp = systems.darwinConfigurations.mbp21;

  # Test opt-in fleetKey isolation and WireGuard mesh evaluation via extendModules.
  fractalFleetKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINJsoluI1m5T4iwuCbpSdHvLVdemN3v7wMrqk4e+XJA0 alexanderschiffhauer@mbp21.local";
  testFleetKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFleetAutomationTestKeyOnlyForAgent";
  nixosFleetExtended = (qemuStd.extendModules {
    modules = [{
      settings.users.agent.enable = lib.mkForce true;
      settings.users.fleetKey = testFleetKey;
      settings.fleet.mesh = {
        enable = true;
        address = "10.77.0.9/24";
        peers.fractal = {
          publicKey = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
          allowedIPs = [ "10.77.0.1/32" ];
          endpoint = "192.168.50.67:51820";
        };
      };
    }];
  }).config;

  darwinMeshExtended = (mbp.extendModules {
    modules = [{
      settings.fleet.mesh = {
        enable = true;
        address = "10.77.0.2/24";
        peers.fractal = {
          publicKey = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
          allowedIPs = [ "10.77.0.1/32" ];
          endpoint = "192.168.50.67:51820";
        };
      };
    }];
  }).config;

  check = condition: message: lib.optional (!condition) message;

  initrdSshChecks = name: cfg:
    let
      ssh = cfg.boot.initrd.network.ssh;
      hostKeys = ssh.hostKeys;
    in
      check cfg.boot.initrd.network.enable "${name}: boot.initrd.network.enable must be true"
      ++ check ssh.enable "${name}: boot.initrd.network.ssh.enable must be true"
      ++ check (ssh.port == 2222) "${name}: initrd SSH must listen on port 2222"
      ++ check (lib.elem "atlantic" cfg.boot.initrd.availableKernelModules) "${name}: atlantic must be in initrd availableKernelModules"
      ++ check (ssh.authorizedKeys == cfg.settings.users.admin.authorizedKeys) "${name}: initrd SSH authorizedKeys must match admin authorizedKeys"
      ++ check (hostKeys != [] && lib.all (k: builtins.isString k && lib.hasPrefix "/" k && !(lib.hasPrefix "/nix/store/" k)) hostKeys)
           "${name}: initrd SSH hostKeys must stay outside the Nix store"
      ++ check (cfg.boot.initrd.systemd.users.root.shell == "/bin/initrd-unlock")
           "${name}: initrd root shell must invoke systemd-tty-ask-password-agent wrapper"
      ++ check (lib.elem "/etc/secrets/initrd" cfg.settings.disk.immutability.persist.paths)
           "${name}: /etc/secrets/initrd must be persisted across immutable root resets"
      ++ check (cfg.systemd.services ? verify-wol)
           "${name}: verify-wol systemd service must be declared";

  catalogChecks = name: cfg:
    let hosts = cfg.settings.fleet.hosts;
    in
      check (cfg.environment.etc ? "ci-local/devices.toml")
        "${name}: /etc/ci-local/devices.toml must be generated"
      ++ check (hosts ? FRACTAL-NORTH && hosts ? mbp21 && hosts ? STEAM-DECK-OLED && hosts ? hetzner-cax31)
        "${name}: fleet host catalog must declare FRACTAL-NORTH, mbp21, STEAM-DECK-OLED, and hetzner-cax31"
      ++ check (hosts.FRACTAL-NORTH.lanIp == "192.168.50.67" && hosts.FRACTAL-NORTH.wolMac == "08:bf:b8:b9:2d:88" && hosts.FRACTAL-NORTH.initrdSshPort == 2222 && hosts.FRACTAL-NORTH.sessionUnlock)
        "${name}: FRACTAL-NORTH catalog metadata mismatch"
      ++ check (hosts.STEAM-DECK-OLED.lanIp == "192.168.50.52" && !hosts.STEAM-DECK-OLED.sessionUnlock)
        "${name}: STEAM-DECK-OLED catalog metadata mismatch"
      ++ check (!hosts.mbp21.sessionUnlock && !hosts.hetzner-cax31.enabled)
        "${name}: mbp21/hetzner-cax31 catalog defaults mismatch";

  failures =
    initrdSshChecks "FRACTAL-NORTH-Standard-Boot" fractalStd.config
    ++ initrdSshChecks "FRACTAL-NORTH-Secure-Boot" fractalSb.config
    ++ catalogChecks "FRACTAL-NORTH-Standard-Boot" fractalStd.config
    ++ catalogChecks "STEAM-DECK-OLED-Standard-Boot" deckStd.config
    ++ catalogChecks "mbp21" mbp.config
    ++ check (!deckStd.config.settings.boot.initrdSsh.enable) "STEAM-DECK-OLED: initrdSsh must stay opt-in (disabled)"
    ++ check (!(lib.elem "/etc/secrets/initrd" deckStd.config.settings.disk.immutability.persist.paths))
         "STEAM-DECK-OLED: disabled initrdSsh must not add /etc/secrets/initrd to persist.paths"
    ++ check (fractalStd.config.networking.wireguard.interfaces == {})
         "FRACTAL-NORTH: WireGuard mesh must stay disabled by default"
    ++ check (mbp.config.networking.wg-quick.interfaces == {})
         "mbp21: WireGuard mesh must stay disabled by default"
    ++ check (fractalStd.config.settings.users.fleetKey == fractalFleetKey)
         "FRACTAL-NORTH-Standard-Boot: settings.users.fleetKey must carry the mbp21 fleet key"
    ++ check (lib.elem fractalFleetKey fractalStd.config.users.users.agent.openssh.authorizedKeys.keys)
         "FRACTAL-NORTH-Standard-Boot: agent user must receive settings.users.fleetKey"
    ++ check (!(lib.elem fractalFleetKey fractalStd.config.users.users.${fractalStd.config.settings.users.admin.username}.openssh.authorizedKeys.keys))
         "FRACTAL-NORTH-Standard-Boot: admin user must never receive settings.users.fleetKey"
    ++ check (!(lib.elem fractalFleetKey fractalStd.config.boot.initrd.network.ssh.authorizedKeys))
         "FRACTAL-NORTH-Standard-Boot: initrd SSH must never receive settings.users.fleetKey"
    ++ check (lib.elem fractalFleetKey fractalSb.config.users.users.agent.openssh.authorizedKeys.keys)
         "FRACTAL-NORTH-Secure-Boot: agent user must receive settings.users.fleetKey"
    ++ check (lib.elem testFleetKey nixosFleetExtended.users.users.agent.openssh.authorizedKeys.keys)
         "fleetKey: agent user must receive settings.users.fleetKey"
    ++ check (!(lib.elem testFleetKey nixosFleetExtended.users.users.${nixosFleetExtended.settings.users.admin.username}.openssh.authorizedKeys.keys))
         "fleetKey: admin user must never receive settings.users.fleetKey"
    ++ check (!(lib.elem "wheel" nixosFleetExtended.users.users.agent.extraGroups))
         "fleetKey: agent user must remain unprivileged (not in wheel)"
    ++ check (nixosFleetExtended.networking.wireguard.interfaces ? wg-fleet)
         "fleet mesh: NixOS must define networking.wireguard.interfaces.wg-fleet when enabled"
    ++ check (lib.elem "/etc/secrets/fleet-mesh" nixosFleetExtended.settings.disk.immutability.persist.paths)
         "fleet mesh: NixOS must persist /etc/secrets/fleet-mesh when enabled"
    ++ check (darwinMeshExtended.networking.wg-quick.interfaces ? wg-fleet)
         "fleet mesh: nix-darwin must define networking.wg-quick.interfaces.wg-fleet when enabled"
    ++ check mbp.config.settings.macos.power.wakeOnLan
         "mbp21: settings.macos.power.wakeOnLan must be enabled"
    ++ check (lib.hasInfix "/usr/bin/pmset -c womp 1" mbp.config.system.activationScripts.power.text)
         "mbp21: power activation script must enable AC-power womp";

  # Pick the generated devices.toml derivation native to the host evaluating this check so no cross-builder is needed.
  nativeDevices =
    if pkgs.stdenv.hostPlatform.isDarwin then {
      expectedLocal = "mbp21";
      source = mbp.config.environment.etc."ci-local/devices.toml".source;
    } else if pkgs.stdenv.hostPlatform.system == "aarch64-linux" then {
      expectedLocal = "QEMU";
      source = qemuArm.config.environment.etc."ci-local/devices.toml".source;
    } else {
      expectedLocal = "FRACTAL-NORTH";
      source = fractalStd.config.environment.etc."ci-local/devices.toml".source;
    };
in {
  name = "fleet-wake";
  value = pkgs.runCommand "fleet-wake" { nativeBuildInputs = [ pkgs.python3 ]; } (
    if failures != [] then throw (lib.concatStringsSep "\n" failures)
    else ''
      python3 - ${lib.escapeShellArg nativeDevices.expectedLocal} ${nativeDevices.source} <<'PY'
import sys, tomllib
from pathlib import Path

expected_local, path = sys.argv[1], sys.argv[2]
data = tomllib.loads(Path(path).read_text(encoding="utf-8"))
assert data["schema"] == 1, data
assert data["local_host"] == expected_local, (expected_local, data["local_host"])
hosts = data["hosts"]
for name in ("FRACTAL-NORTH", "mbp21", "STEAM-DECK-OLED", "hetzner-cax31"):
    assert name in hosts, f"missing host {name} in {path}"
assert hosts["FRACTAL-NORTH"]["lan_ip"] == "192.168.50.67"
assert hosts["FRACTAL-NORTH"]["initrd_ssh_port"] == 2222
assert hosts["FRACTAL-NORTH"]["session_unlock"] is True
assert hosts["FRACTAL-NORTH"]["wake"]["wol_mac"] == "08:bf:b8:b9:2d:88"
assert hosts["FRACTAL-NORTH"]["wake"]["wol_broadcast"] == "192.168.50.255"
assert hosts["STEAM-DECK-OLED"]["lan_ip"] == "192.168.50.52"
assert hosts["STEAM-DECK-OLED"]["session_unlock"] is False
assert hosts["mbp21"]["session_unlock"] is False
assert hosts["hetzner-cax31"]["enabled"] is False
PY
      touch "$out"
    ''
  );
}
