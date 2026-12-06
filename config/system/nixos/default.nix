{ ... }: {
  imports = [
    ./boot.nix
    ./initrd-ssh.nix
    ./disk.nix
    ./graphics.nix
    ./locale.nix
    ./networking.nix
    ./fleet.nix
    ../fleet/hosts.nix
    ../fleet/mesh.nix
    ./nix.nix
    ./packages.nix
    ./recovery.nix
    ./opportunistic-unlock.nix
    ./storage.nix
    ./sleep.nix
    ./sound.nix
    ./home-folders.nix
    ./users.nix
    ../storage/immutability
  ];
}
