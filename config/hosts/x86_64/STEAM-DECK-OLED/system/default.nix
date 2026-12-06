{ config, inputs, pkgs, lib, host, ... }:
let
  user = config.settings.users.admin.username;
  apps = config.settings.apps;
  steamEnabled = apps.gaming.steam.enable;
in {
  imports = [
    inputs.jovian.nixosModules.default ./session.nix ./touch-keyboard.nix
    {
      # Keep Jovian's other tuning, but let Linux initialize the firmware IOMMU.
      # Firmware must expose IVRS; removing this flag alone cannot enable it.
      options.boot.kernelParams = lib.mkOption {
        apply = lib.filter (parameter: parameter != "amd_iommu=off");
      };
    }
  ];

  # The Deck's horizontal UEFI console is mode 5. "max" selects the
  # highest-numbered firmware mode, not necessarily the highest resolution.
  boot.loader.systemd-boot.consoleMode = lib.mkForce "5";

  # vpower reads the battery's charge limit from hwmon3, but the number depends
  # on the order the drivers loaded (hwmon6 here). Without the limit it takes
  # a battery resting at 80% on the charger for a slow charger, and Steam warns
  # about one every time the charge dips.
  #
  # galileo-mura-setup skips Valve's SDC-only mura calibration on BOE panels
  # and exits 1, leaving galileo-mura-setup.service failed in the user manager
  # after every boot and switch. Exit 0 on a known non-SDC panel while still
  # failing if the extractor did not report a manufacturer.
  nixpkgs.overlays = lib.mkAfter [ (final: previous: {
    jovianPackages = previous.jovianPackages.overrideScope (self: super: {
      vpower = super.vpower.overrideAttrs (old: { patches = (old.patches or []) ++ [ ./vpower-charge-limit.patch ]; });
      galileo-mura = super.galileo-mura.overrideAttrs (old: { patches = (old.patches or []) ++ [ ./galileo-mura-non-sdc.patch ]; });
    });
  }) ];

  jovian = {
    devices.steamdeck = {
      enable = true;
      autoUpdate = true;  # Run version-gated BIOS/controller update checks; see README before enrolling Secure Boot keys.
    };
    steam = {
      enable = steamEnabled;
      autoStart = steamEnabled;
      inherit user;
      desktopSession = "plasma";
    };
    decky-loader.enable = steamEnabled;
  };
  systemd.tmpfiles.rules = lib.optionals steamEnabled [
    "d /home/${user}/.local 0755 ${user} ${user} -"
    "d /home/${user}/.local/share 0755 ${user} ${user} -"
    "d /home/${user}/.local/share/Steam 0755 ${user} ${user} -"
    "f /home/${user}/.local/share/Steam/.cef-enable-remote-debugging 0644 ${user} ${user} -"  # Decky needs Steam's CEF debugging, which Jovian leaves to the user
  ];

  users.users.${user}.uid = 1000;  # Jovian's SD card automount mounts as UID 1000

  settings = {
    nix.minFreeGiB = 50;  # of 1.9 TB
    nix.maxFreeGiB = 150;
    boot = {
      touchKeyboard = true;
      kernelPackages = pkgs.jovianPackages.linuxPackages;
      plymouth.enable = true;
      # Enrollment follows verified external recovery and an independent key backup.
      autoEnrollKeys = false;
    };
    sleep = {
      # The Valve kernel explicitly rejects s2idle on Jupiter/Galileo.
      suspendMode = "deep";
      hibernateOnSuspend = false;
      lockGamingSession = steamEnabled;
    };
    disk = {
      inherit (host.disk) device;
      encryption.enable = true;
      encryption.opportunisticUnlock.enable = true;
      recovery.enable = true;
      immutability.enable = true;
      immutability.base = "empty";  # every boot starts from a new root; CLEAN is no longer read
      immutability.persist.paths = lib.optionals config.jovian.decky-loader.enable [ "/var/lib/decky-loader" ];
      swap.size = host.disk.swapSize;
    };
    desktop = {
      defaultSession = if steamEnabled then "gamescope-wayland" else "plasma";
      outputs = [{ name = "eDP-1"; scaleFactor = 1.35; primary = true; }];
      plasma = {
        virtualKeyboard.enable = true;
        taskbarLaunchers = [  # the apps FRACTAL-NORTH also pins keep its order
          "applications:org.kde.dolphin.desktop"
        ] ++ lib.optional apps.utils.chrome.enable "applications:google-chrome.desktop"
          ++ lib.optional apps.utils.onePassword.enable "applications:com.onepassword.OnePassword.desktop"  # sudo, git and SSH wait on it here
          ++ lib.optional apps.dev.vscode.enable "applications:code.desktop"
          ++ [ "applications:org.kde.konsole.desktop" ]
          ++ lib.optional apps.gaming.battlenet.enable "applications:battlenet.desktop"
          ++ lib.optional steamEnabled "applications:steam.desktop"
          ++ [ "applications:desktop-keyboard.desktop" ]
          ++ lib.optional steamEnabled "applications:return-to-gaming-mode.desktop";
      };
    };
    # Roaming host: trusts shared WPA2/WPA3 trustedWiFi defaults plus runtime-trusted connections.
    networking.roaming = true;
    networking.forwardAgentHosts = [ "FRACTAL-NORTH" "FRACTAL-NORTH.local" "192.168.50.67" ];
    networking.wifi.backgroundScan = { signalThreshold = -76; recurringInterval = null; };  # a scan stalls streams and Deck Pad for seconds
    nix = {  # the desktop builds the emulators; a handheld should never compile them
      substituters = [ "http://FRACTAL-NORTH.local:8080" ];
      trustedPublicKeys = [
        "nixos-cache-1:UlVz7H6ROdjAipqWb58854E7jNS8j7KpiBLydRjaZmA="
        "semu-cache-1:GAvdDO5fCGcTJsr1yyVLgnVn7TTyFYnfEkb7fd2zUew="
      ];
    };
    users.admin = {
      autoLogin.enable = true;
      autoLock.enable = true;
    };
  };
}
