{ inputs ? null, system ? builtins.currentSystem }:
let
  lock = (builtins.fromJSON (builtins.readFile ../../../flake.lock)).nodes;
  pkgs = if inputs != null then import inputs.nixpkgs { inherit system; }
    else import (builtins.fetchTree { inherit (lock.nixpkgs.locked) type owner repo rev narHash; }) { inherit system; };
  resolvedInputs = if inputs != null then inputs else {
    btrc = builtins.getFlake (builtins.flakeRefToString (builtins.removeAttrs lock.btrc.locked [ "narHash" "lastModified" "lastModifiedDate" "revCount" "dirtyRev" "dirtyShortRev" ]));
  };
  tests = resolvedInputs.btrc.lib.buildPackage pkgs {
    name = "trusted-network-policy-tests";
    src = (import ../../lib/test-source.nix { inherit pkgs; inputs = resolvedInputs; }) {
      root = ../../..;
      fileset = pkgs.lib.fileset.unions [ ../RulesTests.btrc ../btrc.toml ../../../config/system/nixos/networking ];
    };
    programs.networking-tests = "tests/networking/RulesTests.btrc";
    postInstall = ''"$out/bin/networking-tests"'';
  };
in assert (import ../eval.nix { inherit system; }).roamingProfiles; tests
