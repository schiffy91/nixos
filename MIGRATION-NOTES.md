# Migrate to btrc's restructured standard library (Wave 10)

Every BTRC program and package in this repository now targets the stdlib as btrc restructured it: ten domains, a Core prelude, `.length`, `==`, `[]`/`{}`, and `Steam` as its own package in schiffy91/steam-cli. The btrc skill describes the new layout. Nothing here was built by this repository's own gate: the btrc revision that has this stdlib is not on GitHub yet, so `flake.lock` is untouched and still pins the old compiler.

## What changed

**The codemod** (first commit, no hand edits): `python3 -m src.devex.migrate --in-place` over every `.btrc` file and `btrc.toml`, from btrc `a299d644c`. 193 of 248 files changed: stdlib imports moved to their new domains, the Core prelude imports removed, `.len()`/`.size()`/`.count()` on collections became `.length`, `.equals()` became `==`, `new Vector<T>()`/`new Map<K, V>()` became `[]`/`{}`.

**By hand:**

- **`main(Vector<string> ...)` in all 76 programs.** `CLIArgs(argc, argv)` is private now, so each `int main(int argc, char** argv)` takes the argument vector and calls `CLIArgs.from(...)`. The parameter is `args` where that name was free in the file, otherwise `arguments`, `words` or (in `nixosctl/Main.btrc`) `given`.
- **22 more `.size()` calls became `.length`**, on `JSONValue` and on `Vector` values typed in another file. The codemod flagged them and left them.
- **Private file reads.** `PrivateFileReadOutcome` is `PrivateFileRead`, `.found()` is `.isRead()`, and `DurableReplaceOutcome.committed()` is `DurableReplaceResult.ok()`. The old `PrivateFileReadOutcome.ok()` meant "the read did not fail"; the two places that relied on it (`RootSecretFile.read`, `Credentials.read`) test `isFailed()`, so a secret that does not exist yet is still "missing", not an error. On btrc `a299d644c` `.found()` had become `.ok()`; btrc's fix pass (`8525f5920`) removed `PrivateFileRead.ok()` in favour of one predicate per state (`isRead()`, `isMissing()`, `isFailed()`), so those six sites (`Credentials`, `PasswordHashFile`, `SecretsManager` three times, the sleep `Controller`) now call `isRead()`.
- **`FileSystem.removeRecursivePath` is `FileSystem.removeRecursive`** (6 test sites).
- **Two stdlib calls moved or were renamed**, and btrc `a299d644c` offered no public form of either, so the first pass carried local code for them. btrc's fix pass (`8525f5920`) restored both, and the local code is gone:
  - `ChildProcessExecutable.resolve` (a PATH search) is `ChildProcess.findExecutable`, which returns `null` instead of `""` when nothing is found. `PasswordChange`, `QemuCommandBuilder` and `hdr-screencast-test/Main.btrc` call it (the last two store `findExecutable(...) ?? fallback` in a `string`, because the compiler types a `var` initialized that way as nullable); the first pass's `lib/core/Executables.btrc`, its export from the `nixosctl` package and the regenerated locks of `nixosctl` and its dependents are gone, so those manifests and locks are as before this branch.
  - `TemporaryDirectory.reservePath(template)` (mkdtemp in a named directory) is `TemporaryDirectory.reserveDirIn(parent, prefix)`, which `wow/Install.btrc` uses for its staging directories: they must stay on the game's file system, so `TMPDIR` is not an option. `reserveDirIn` puts a `.` between the prefix and the random part, so a backup is now named `AddOns.backup-.XXXXXX`; the README's `AddOns.backup-*` and the tests still match it.
- **`new Vector<string>()` as an argument** in `chrome-launchers/Launchers.btrc` is `[]`.
- **Steam comes from steam-cli.** `import Library.Steam.SteamShortcuts;` is `import Steam.SteamShortcuts;` in `steam/src/DeclaredShortcuts.btrc` and `tests/gaming/GamingTests.btrc`.
  - `flake.nix` has the `steam-cli` input, following `nixpkgs-unstable` and `btrc` like the other BTRC packages.
  - `config/pkgs/gaming/steam/src` is a package now (`btrc.toml`, `nixos_steam`) with `Steam = { path = "../steam-cli" }`, and `tests/gaming/btrc.toml` names the same directory.
  - Like `tests/testkit`, the package is not in this repository: `make lint` links it at `config/pkgs/gaming/steam/steam-cli` (ignored by git) from the locked input, through the new flake output `lib.steamPackage`, and the two Nix builds that need it (`steam/package.nix` through a `preBuild` in `gaming/lib/build-tools.nix`, and `tests/gaming/tools.nix`) link it there.
- **`--no-stdlib` is gone from the Makefile's `TRANSPILER_FLAGS`.** In strict mode it used to do nothing; it now switches the prelude off, and `nixosctl` then fails with "'Vector' is defined in Vector.btrc but ... does not import it". The prebuilt stdlib archive (`--build-stdlib`, `--stdlib`) works as before without it. The Nix builds never passed the flag.
- **The btrc skill** (`config/pkgs/dev/agents/skills/btrc`, installed as the Claude and Gemini skill of that name) describes the ten domains, the prelude, the new import paths, `CLIArgs.from`, `Process.start`, the `.length`/`==`/`throw` conventions, the result objects' accessors, and where `Steam`, `Result` and `Sodium` went. Each module and class it names was checked against the new tree. With the fix pass it also gives a private read its three predicates (`isRead()`, `isMissing()`, `isFailed()`; no `ok()`) and names `ChildProcess.findExecutable`, `FileSystem.inspect` and `TemporaryDirectory.reserveDirIn`, so an agent does not write local copies of them again.
- **Locks.** `btrc.lock` is regenerated where a manifest or a dependency's manifest changed (`tests/gaming`) and added for the new `steam/src` package.
- **Words.** The README names steam-cli beside the product repositories, and the import in the `btrc-deps` test fixture (`tests/ci/program_deps.sh`) uses a path that exists.
- **The improved codemod** (btrc `8525f5920`, rerun over this branch after the `isRead()` renames): it removed the `Strings` import from 46 files, because the Core prelude supplies `Strings` too, and wrote `Path.readJSON(p)` for `JSONValue.parse(Path.readAll(p))` at 49 sites (the same call). One rewrite was wrong and is not kept: in `RootSecretFile.write` it took `result` for the private read of the same name in `read()` and turned `!result.ok()` on a `DurableReplaceResult` into `result.isFailed()`, which would stop throwing when the write's durability is uncertain. Run before the renames, it would also have rewritten the six `ok()` calls above with their pre-restructure meaning (`isFailed()` for `!x.ok()`, `!x.isFailed()` for `x.ok()`), which takes a missing file for one that was read.

**`.data` audit:** no source in this repository reads a collection's `.data`, `.len` or `.cap` (the lint already refuses it). There was nothing to replace. The only hits are the lint rule itself, its test fixture, and Assetto Corsa's `Values.data` file name.

**Left alone on purpose:** the packages that arrive as flake inputs following this flake's btrc (`vpn`, `drive`, `immutability`, `proton-sge`, `deckpad`, `semu`) are migrated in their own repositories. Their wiring here is unchanged.

## What was checked, and how

With the Python reference compiler of the new tree (`python3 -m src.compiler.python.main --strict-imports --no-cache`), on macOS aarch64, for `--target linux-aarch64`: btrc `a299d644c` for the first pass, and btrc `8525f5920` (main plus the stdlib and codemod fix pass) after this refresh. These programs do not build for macOS, so the Linux headers came from a sysroot assembled out of store paths already on this machine (glibc, linux-headers, libxcrypt, Linux-PAM, OpenSSL, zlib, libdrm, curl, glib, liblzf), with stand-in `.pc` files that only name those include directories. That exercises the Linux providers and the real declarations, but it is not a Linux build and nothing was linked or run.

**Entry points.** 107 files have a `main`.

| | btrc `a299d644c`, first pass | btrc `8525f5920`, this branch before the refresh | btrc `8525f5920`, after the refresh |
| --- | --- | --- | --- |
| transpile with no diagnostics | 100 | 92 | 102 |
| stop at a stdlib defect | 2 (`nixosctl/ui/Main.btrc`, `tests/hosts-boot/EvidenceTests.btrc`) | none | none |
| stop at `PrivateFileRead.ok()`, removed by the fix pass | none | 10 | none |
| not transpiled: a header this Mac does not have | 5 | 5 | 5 |

The five are the four programs that reach libcryptsetup and `tests/sleep-lock/gamescope-native/Main.btrc`, which reaches libvncclient through the testkit's `Framebuffer`. With the testkit's `vnc.h` reduced to its signatures, `gamescope-native` transpiles with no diagnostics too.

**The Makefile's archive flow.** `--build-stdlib`, then `nixosctl/Main.btrc` with `--strict-imports --stdlib DIR`: no diagnostics, with both revisions. The same command with `--no-stdlib` fails, because that flag switches the prelude off.

**Every file on its own.** The lint opens each file by itself, so the first pass analyzed each of the 214 `.btrc` files alone (`--emit-ir`, output discarded): 195 were clean, nine stopped at the two stdlib defects and ten reach libcryptsetup or libvncclient. After the refresh, the 96 files it changed or that stopped before were analyzed again with btrc `8525f5920`: 86 are clean, the nine that stopped at the stdlib defects among them, and the ten that reach libcryptsetup or libvncclient still stop at those headers. The other 117 files (213 now that `lib/core/Executables.btrc` is gone) were not analyzed again.

**Nix.** The edited Nix files parse (`nix-instantiate --parse`). `nix eval --no-write-lock-file` resolves the `steam-cli` input and `lib.steamPackage`, and evaluates the `steam-tools` and `gaming-tools-tests` derivations for x86_64-linux, the first with `ln -s <steam-cli> pkgs/gaming/steam/steam-cli` as its `preBuild`. Nothing was built, and `flake.lock` was not written. This refresh changed no Nix file.

## What could not be checked on macOS

- **Five programs (ten files) were not transpiled**, because a header they bind is not on this machine: the four programs that reach libcryptsetup (`opportunistic-unlock/Main.btrc` and `tests/opportunistic-unlock/unit/{Headers,MemoryTests,PolicyTests}.btrc`) and `tests/sleep-lock/gamescope-native/Main.btrc` (libvncclient, through the testkit's `Framebuffer`; it transpiles when the testkit's `vnc.h` is reduced to its signatures). Their imports all name modules that exist in the new tree, and the 38 static calls that these ten files make into stdlib and testkit classes all name methods that exist there; their instance calls were not checked.
- The whole gate: `repo-tools lint`, `nix flake check`, the package builds, the unit suites and every vmTest.
- Linking. In particular the tray: btrc's tray provider no longer binds libdbus (its D-Bus client is BTRC now), so `pkgs.dbus` and the `pkg-config dbus-1` link flags in `nixosctl/ui/default.nix`, `TRAY_LIBS` in the Makefile and the comment in `shell.nix` are probably dead. They are left in place until a Linux build confirms it.

## The stdlib defects the first pass found are fixed

Both showed only for a Linux target, and btrc `8351380b9` fixes both, with the changes the first pass tried in a scratch copy; `8525f5920` contains them:

1. `Interop/DBus/DBusCookie.btrc` used `Bytes` and imported only `Strings`, which broke `nixosctl-tray`. It now imports `Library.Core.Bytes`.
2. `System/FileSystem/btrc.toml` defined `_GNU_SOURCE` only for `Unix.PosixFileSystemProvider`, so `fileno` was undeclared on glibc for a program that reaches `IO` without the `FileSystem` facade (`tests/hosts-boot/EvidenceTests.btrc`). The define now covers `Unix.IOHostProvider` too.

The fix pass also makes `--build-package` apply the Core prelude, so a package whose modules rely on it can be built as an archive; `--build-package` of `chrome-launchers` now succeeds. Nothing here uses `--build-package` or `--package-archive`.

## Remaining steps

1. Land the restructured stdlib in btrc, with the fix pass (it carries the two fixes above), and bump the input: `nix flake update btrc` (or `ci/btrc-pin.py bump`).
2. Pin the inputs that follow btrc to the head commits of their migration pull requests, steam-cli first: `nix flake lock --override-input steam-cli github:schiffy91/steam-cli/<commit>`, and the same for `semu`, `vpn`, `drive`, `immutability`, `proton-sge` and `deckpad`. The first `nix` command after this change adds `steam-cli` to `flake.lock` on its own, at that repository's `main`.
3. `make lint` (it links the testkit and the Steam package, then runs `repo-tools lint`).
4. `nix flake check`, the package builds, `make check` (unit suites, harness, gaming), then the vmTests (`make graph-required`).
5. If a transpile rewrites a `btrc.lock` (the testkit's manifest hash is the one that could move), commit it.
6. Activate the skill: it is installed from this repository by the next rebuild.

## Merge order

1. btrc: the restructured stdlib and the fix pass.
2. schiffy91/steam-cli.
3. The other inputs that follow btrc: `semu` (which also needs steam-cli), `vpn`, `drive`, `immutability`, `proton-sge`, `deckpad`.
4. This branch, with `flake.lock` bumped to all of the above in one step. A lock that mixes an old input with the new btrc cannot build that input.
