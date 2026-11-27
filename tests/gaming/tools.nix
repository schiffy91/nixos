{ pkgs, inputs }:
let tools = import ../../config/pkgs/gaming/package.nix { inherit pkgs inputs; };
in pkgs.stdenv.mkDerivation {
  name = "gaming-tools-tests";
  src = (import ../lib/test-source.nix { inherit pkgs inputs; }) {
    root = ../..;
    fileset = pkgs.lib.fileset.unions [
      ../../config/pkgs/gaming/assettocorsa/src
      ../../config/pkgs/gaming/steam/src
      ../../config/pkgs/gaming/wine/src
      ../../config/pkgs/gaming/lib/ModTree.btrc
      ./GamingTests.btrc
      ./btrc.toml
    ];
  };
  nativeBuildInputs = [ inputs.btrc.packages.${pkgs.stdenv.hostPlatform.system}.btrcpy pkgs.pkg-config ];
  buildInputs = [ pkgs.liblzf pkgs.zlib ];
  CPATH = "${pkgs.liblzf.dev}/include";
  dontConfigure = true;
  buildPhase = ''
    export BTRC_CACHE_DIR="$TMPDIR/btrc-cache"
    export BTRC_STATE_DIR="$TMPDIR/btrc-state"
    export BTRC_PKG_CACHE="$TMPDIR/btrc-packages"
    ln -s ${inputs.steam-cli} config/pkgs/gaming/steam/steam-cli  # where both manifests name the Steam package
    btrcpy --strict-imports tests/gaming/GamingTests.btrc -o gaming-tests.c
    $CC -std=c11 -O2 gaming-tests.c -lm -lpthread -llzf -lz -o gaming-tests
  '';
  doCheck = true;
  nativeCheckInputs = [ pkgs.coreutils pkgs.procps pkgs.libarchive pkgs.bash pkgs.gnugrep pkgs.util-linux ];
  checkPhase = ''
    export GAMING_TOOLS=${tools}/bin
    ./gaming-tests steam
    ./gaming-tests wine
    ./gaming-tests assetto
    ./gaming-tests integration
    bash ${./battlenet-session.sh} ${../../config/pkgs/gaming/battlenet/session.sh}
  '';
  installPhase = ''
    mkdir -p "$out"
    touch "$out/passed"
  '';
}
