{ host, lib, ... }: {
  imports = [ ./audio.nix ./cpu.nix ./display.nix ./gpu.nix ./input.nix ./networking.nix ];
  boot.lanzaboote.settings.console-mode = lib.mkForce "3";  # sharpest on the XDR; the systemd-boot option rejects 3
  settings = {
    boot.timeout = 1;
    disk = {
      inherit (host.disk) device;
      encryption.enable = true;
      encryption.opportunisticUnlock.enable = true;
      recovery.enable = true;
      immutability.enable = true;
      immutability.base = "empty";  # every boot starts from a new root; CLEAN is no longer read
      swap.size = host.disk.swapSize;
    };
    tpm.device = host.tpm.device;
    users.fleetKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINJsoluI1m5T4iwuCbpSdHvLVdemN3v7wMrqk4e+XJA0 alexanderschiffhauer@mbp21.local";
    nix.minFreeGiB = 200;  # of 7.3 TB
    nix.maxFreeGiB = 500;
  };
}
