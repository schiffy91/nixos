{ pkgs, inputs }:
# `preBuild` runs in the unpacked source before any program is transpiled: it places a package that a
# manifest names by path and that is not in this repository.
{ name, sources, programs, buildInputs ? [], runtimeInputs ? [ pkgs.coreutils pkgs.procps ], linkFlags ? [], preBuild ? "" }:
((inputs.btrc.lib.buildPackage pkgs) {
  inherit name buildInputs runtimeInputs linkFlags;
  programs = pkgs.lib.mapAttrs (_: entry: "pkgs/gaming/${entry}") programs;
  src = pkgs.lib.fileset.toSource {
    root = ../../..;
    fileset = pkgs.lib.fileset.unions sources;
  };
}).overrideAttrs (_: pkgs.lib.optionalAttrs (preBuild != "") { inherit preBuild; })
