# Migrate to btrc's restructured standard library (Wave 10)

Every BTRC program and package in this repository now targets the stdlib as btrc restructured it: ten domains, a Core prelude, `.length`, `==`, `[]`/`{}`, and `Steam` as its own package in schiffy91/steam-cli. The btrc skill describes the new layout. Nothing here was built by this repository's own gate: the btrc revision that has this stdlib is not on GitHub yet, so `flake.lock` is untouched and still pins the old compiler.

## What changed

**The codemod** (first commit, no hand edits): `python3 -m src.devex.migrate --in-place` over every `.btrc` file and `btrc.toml`, from btrc `a299d644c`. 193 of 248 files changed: stdlib imports moved to their new domains, the Core prelude imports removed, `.len()`/`.size()`/`.count()` on collections became `.length`, `.equals()` became `==`, `new Vector<T>()`/`new Map<K, V>()` became `[]`/`{}`.

**By hand:**

- **`main(Vector<string> ...)` in all 76 programs.** `CLIArgs(argc, argv)` is private now, so each `int main(int argc, char** argv)` takes the argument vector and calls `CLIArgs.from(...)`. The parameter is `args` where that name was free in the file, otherwise `arguments`, `words` or (in `nixosctl/Main.btrc`) `given`.
- **22 more `.size()` calls became `.length`**, on `JSONValue` and on `Vector` values typed in another file. The codemod flagged them and left them.
- **Private file reads.** `PrivateFileReadOutcome` is `PrivateFileRead`, `.found()` is `.ok()`, and `DurableReplaceOutcome.committed()` is `DurableReplaceResult.ok()`. One rename changes meaning without a compile error: the old `.ok()` meant "the read did not fail" and the new one means "data was read". The two places that relied on the old meaning (`RootSecretFile.read`, `Credentials.read`) now test `isFailed()`, so a secret that does not exist yet is still "missing", not an error.
- **`FileSystem.removeRecursivePath` is `FileSystem.removeRecursive`** (6 test sites).
- **Two stdlib calls have no public replacement**, so the code that used them is local now. Both belong in the stdlib, and the local code can go when it has them:
  - `ChildProcessExecutable.resolve` (a PATH search) moved into btrc's private process provider. `lib/core/Executables.btrc` (`Executables.find`, exported from the `nixosctl` package) replaces it in `PasswordChange` and `QemuCommandBuilder`, and `hdr-screencast-test/Main.btrc` has its own copy of the search because it is a standalone program with no manifest.
  - `TemporaryDirectory.reservePath(template)` (mkdtemp in a named directory) is gone; only a directory under `TMPDIR` can be reserved. `wow/Install.btrc` creates its staging directory with `FileSystem.mkdir` and a random suffix from `SystemRandom`, retrying a name that exists. It must stay on the game's file system, so `TMPDIR` is not an option.
- **`new Vector<string>()` as an argument** in `chrome-launchers/Launchers.btrc` is `[]`.
- **Steam comes from steam-cli.** `import Library.Steam.SteamShortcuts;` is `import Steam.SteamShortcuts;` in `steam/src/DeclaredShortcuts.btrc` and `tests/gaming/GamingTests.btrc`.
  - `flake.nix` has the `steam-cli` input, following `nixpkgs-unstable` and `btrc` like the other BTRC packages.
  - `config/pkgs/gaming/steam/src` is a package now (`btrc.toml`, `nixos_steam`) with `Steam = { path = "../steam-cli" }`, and `tests/gaming/btrc.toml` names the same directory.
  - Like `tests/testkit`, the package is not in this repository: `make lint` links it at `config/pkgs/gaming/steam/steam-cli` (ignored by git) from the locked input, through the new flake output `lib.steamPackage`, and the two Nix builds that need it (`steam/package.nix` through a `preBuild` in `gaming/lib/build-tools.nix`, and `tests/gaming/tools.nix`) link it there.
- **`--no-stdlib` is gone from the Makefile's `TRANSPILER_FLAGS`.** In strict mode it used to do nothing; it now switches the prelude off, and `nixosctl` then fails with "'Vector' is defined in Vector.btrc but ... does not import it". The prebuilt stdlib archive (`--build-stdlib`, `--stdlib`) works as before without it. The Nix builds never passed the flag.
- **The btrc skill** (`config/pkgs/dev/agents/skills/btrc`, installed as the Claude and Gemini skill of that name) describes the ten domains, the prelude, the new import paths, `CLIArgs.from`, `Process.start`, the `.length`/`==`/`throw` conventions, the result objects' accessors, and where `Steam`, `Result` and `Sodium` went. Each module and class it names was checked against the new tree.
- **Locks.** `btrc.lock` is regenerated where a manifest or a dependency's manifest changed (`nixosctl` and the packages that depend on it, `tests/gaming`) and added for the new `steam/src` package.
- **Words.** The README names steam-cli beside the product repositories, and the import in the `btrc-deps` test fixture (`tests/ci/program_deps.sh`) uses a path that exists.

**`.data` audit:** no source in this repository reads a collection's `.data`, `.len` or `.cap` (the lint already refuses it). There was nothing to replace. The only hits are the lint rule itself, its test fixture, and Assetto Corsa's `Values.data` file name.

**Left alone on purpose:** the packages that arrive as flake inputs following this flake's btrc (`vpn`, `drive`, `immutability`, `proton-sge`, `deckpad`, `semu`) are migrated in their own repositories. Their wiring here is unchanged.

## What was checked, and how

With the Python reference compiler of the new tree (`python3 -m src.compiler.python.main --strict-imports --no-cache`, btrc `a299d644c`), on macOS aarch64, for `--target linux-aarch64`. These programs do not build for macOS, so the Linux headers came from a sysroot assembled out of store paths already on this machine (glibc, linux-headers, libxcrypt, Linux-PAM, OpenSSL, zlib, libdrm, curl, glib, liblzf), with stand-in `.pc` files that only name those include directories. That exercises the Linux providers and the real declarations, but it is not a Linux build and nothing was linked or run.

**Entry points.** 107 files have a `main`. 100 transpile with no diagnostics. Two more (`nixosctl/ui/Main.btrc` and `tests/hosts-boot/EvidenceTests.btrc`) stop at a defect in the new stdlib, described below, and transpile with no diagnostics against a scratch copy of the stdlib that has the fix. Five were not transpiled (next section).

**The Makefile's archive flow.** `--build-stdlib`, then `nixosctl/Main.btrc` with `--strict-imports --stdlib DIR`: no diagnostics. The same command with `--no-stdlib` fails as described above.

**Every file on its own.** The lint opens each file by itself, so each of the 214 `.btrc` files was also analyzed alone (`--emit-ir`, output discarded). 195 are clean. Nine more stop at the same two stdlib defects and are clean against the fixed copy. Ten reach libcryptsetup or libvncclient and were not analyzed.

**Nix.** The edited Nix files parse (`nix-instantiate --parse`). `nix eval --no-write-lock-file` resolves the `steam-cli` input and `lib.steamPackage`, and evaluates the `steam-tools` and `gaming-tools-tests` derivations for x86_64-linux, the first with `ln -s <steam-cli> pkgs/gaming/steam/steam-cli` as its `preBuild`. Nothing was built, and `flake.lock` was not written.

## What could not be checked on macOS

- **Five programs (ten files) were not transpiled**, because a header they bind is not on this machine: the four programs that reach libcryptsetup (`opportunistic-unlock/Main.btrc` and `tests/opportunistic-unlock/unit/{Headers,MemoryTests,PolicyTests}.btrc`) and `tests/sleep-lock/gamescope-native/Main.btrc` (libvncclient, through the testkit's `Framebuffer`). Their imports all name modules that exist in the new tree, and the 38 static calls that these ten files make into stdlib and testkit classes all name methods that exist there; their instance calls were not checked.
- The whole gate: `repo-tools lint`, `nix flake check`, the package builds, the unit suites and every vmTest.
- Linking. In particular the tray: btrc's tray provider no longer binds libdbus (its D-Bus client is BTRC now), so `pkgs.dbus` and the `pkg-config dbus-1` link flags in `nixosctl/ui/default.nix`, `TRAY_LIBS` in the Makefile and the comment in `shell.nix` are probably dead. They are left in place until a Linux build confirms it.

## Two stdlib defects this found (in btrc, not fixed here)

Both show only for a Linux target. The first has to be fixed in btrc before this repository's gate can pass; so does the second if it reproduces on Linux.

1. **`Library.Interop.DBus` does not compile.** `Interop/DBus/DBusCookie.btrc` uses `Bytes` and imports only `Strings`, so strict imports reject it: "'Bytes' is defined in Bytes.btrc but DBusCookie.btrc does not import it". It breaks `nixosctl-tray` (`Library.UI.Native.Tray` reaches it). Fix: `import Library.Core.Bytes;` in that file.
2. **`Library.System.FileSystem.IO` on its own does not read its header on glibc.** `System/FileSystem/Unix/PosixIO.h` calls `fileno`, which glibc hides under `-std=c11` without a feature-test macro. The package defines `_GNU_SOURCE` only for `Unix.PosixFileSystemProvider`, so a program that reaches `IO` without the `FileSystem` facade fails: here `tests/hosts-boot/EvidenceTests.btrc` (through `Library.Media.Image.Pixels`), and eight files, that one included, when each is analyzed on its own as the lint does. Fix: add `Unix.IOHostProvider` to that `[[native.defines]]` entry in `System/FileSystem/btrc.toml`. Seen with glibc 2.42 headers on macOS, so worth confirming on Linux.

With both fixes applied to a scratch copy of the stdlib, the two programs transpile and the nine files analyze with no diagnostics.

One more thing in btrc, which does not touch this repository's builds: `--build-package` does not apply the Core prelude, so a package whose modules rely on it (`'Vector' is defined in Vector.btrc but DesktopEntry.btrc does not import it`) cannot be built as an archive. Nothing here uses `--build-package` or `--package-archive`.

## Remaining steps

1. Land the restructured stdlib in btrc, with the two fixes above, and bump the input: `nix flake update btrc` (or `ci/btrc-pin.py bump`).
2. Pin the inputs that follow btrc to the head commits of their migration pull requests, steam-cli first: `nix flake lock --override-input steam-cli github:schiffy91/steam-cli/<commit>`, and the same for `semu`, `vpn`, `drive`, `immutability`, `proton-sge` and `deckpad`. The first `nix` command after this change adds `steam-cli` to `flake.lock` on its own, at that repository's `main`.
3. `make lint` (it links the testkit and the Steam package, then runs `repo-tools lint`).
4. `nix flake check`, the package builds, `make check` (unit suites, harness, gaming), then the vmTests (`make graph-required`).
5. If a transpile rewrites a `btrc.lock` (the testkit's manifest hash is the one that could move), commit it.
6. Activate the skill: it is installed from this repository by the next rebuild.

## Merge order

1. btrc: the restructured stdlib and the two fixes.
2. schiffy91/steam-cli.
3. The other inputs that follow btrc: `semu` (which also needs steam-cli), `vpn`, `drive`, `immutability`, `proton-sge`, `deckpad`.
4. This branch, with `flake.lock` bumped to all of the above in one step. A lock that mixes an old input with the new btrc cannot build that input.
