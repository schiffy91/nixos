---
name: btrc
description: Write, review, and refactor idiomatic BTRC code, btrc.toml package manifests, native C11 header bindings, and BTRC standard library modules. Use before touching any .btrc file, btrc.toml manifest, native .c/.h shim, config/lib/btrc.nix build definition, or upstream /home/alexanderschiffhauer/Projects/btrc compiler and stdlib code.
metadata:
  short-description: Idiomatic BTRC standards, stdlib-first escalation, and native binding contracts
---

# BTRC

BTRC is an owned language and standard library (`/home/alexanderschiffhauer/Projects/btrc`), used across `/etc/nixos` for system daemons, desktop tools, installers, gaming utilities, and VM test harnesses. Domain and test `.btrc` files must read as clean, high-signal BTRC, with all C pointers, structs, and library lifecycles isolated behind `btrc.toml` declarative bindings or upstream `Library.*` modules.

## 1. Pick the right layer first (stdlib before local shims)

When a `.btrc` call site feels awkward or tempts you to drop into C or `/bin/sh`, check these layers in order:

1. Use existing `Library.*` modules first. Check the Core prelude (`Vector.sortBy`, `Bytes` with `toHex`, `fromHex`, `zeros` and endian helpers, `Strings`, `JSONValue`, `DateTime`, `Timer` and `MonotonicClock`), `Library.System.FileSystem`, `Library.System.Process`, `Library.System.Platform`, `Library.System.CLI`, `Library.System.Terminal` (`Console`, `PTYProcess`), `Library.Testing`, `Library.Crypto.Hash` (`SHA256`, `CRC32`), `Library.Crypto.Keys` (`SigningKey`, `TrustedKeys`), `Library.Crypto.Channel` (`SecureChannel`), `Library.Core.Bytes.Base64`, `Library.Net.Sockets` (`TCPStream`, `TCPListener`, `PollSet`), `Library.Net.HTTP`, `Library.Core.Data.TOML`, and `Library.Core.Text.Glob` / `Regex` before writing helpers or spawning `sha256sum`, `base64`, `uname`, `stat`, `mktemp`, or `sleep`: `ChildProcess.findExecutable` searches `PATH` as a child would, `FileSystem.inspect` reports a path's kind, size, device and inode, and `TemporaryDirectory.reserveDir` / `reserveDirIn` create private temporary directories. Section 4 lists the whole layout.
2. Promote general primitives to `/home/alexanderschiffhauer/Projects/btrc/src/stdlib`. General-purpose OS, filesystem, process, CLI, byte-encoding, socket, polling, and test-assertion APIs belong in `src/stdlib`, followed by a flake input update in `/etc/nixos`. Do not copy `PipeProcess`, `BackgroundProcess`, atomic-write helpers, or test assertion libraries across packages.
3. Use a package-local `btrc.toml` + `.h` binding only when wrapping a domain-specific third-party C library (`libcryptsetup`, `libdrm`, `pam`, `glib`, `libcrypto`, `libvncclient`) or a subsystem-specific kernel `ioctl` that does not belong in `src/stdlib`.
4. Use a standalone `.c` executable only when a helper must run in a child process without the BTRC runtime (for example an external ABI test oracle or a standalone Wayland/PipeWire probe).

## 2. Zero C inside domain and test `.btrc` files

Application, library, and test `.btrc` files must contain zero raw C:

- No C preprocessor `#include` directives inside `.btrc` files.
- No `extern` function declarations, `typedef`, C `struct`, or `union` declarations in `.btrc`.
- No raw pointers (`T*`, `char*`, `unsigned char*`, `void*`), pointer dereferences (`->`, `*ptr`), or address-of out-parameters (`&status`). Use `main(Vector<string> args)` or `main()` instead of `int main(int argc, char** argv)`. Express optionality with nullable BTRC types (`T?`). Do not reach into collection backing pointers (`bytes.data`, `vec.data`).
- No C heap or string functions (`malloc`, `calloc`, `realloc`, `free`, `strdup`, `memcpy`, `memset`, `memcmp`, `strcmp`, `strncmp`, `strlen`, `strtol`, `snprintf`).
- No raw POSIX or libc calls (`open`, `openat`, `close`, `read`, `write`, `fork`, `pipe`, `poll`, `waitpid`, `execvp`, `unlink`, `rename`, `stat`, `lstat`, `chmod`, `umask`, `getuid`, `geteuid`, `setenv`, `fflush`, `signal`, `sigprocmask`, `alarm`, `usleep`).
- No `#include <assert.h>` or C `assert(...)` in tests.

Inside `/home/alexanderschiffhauer/Projects/btrc/src/stdlib`, prefer `[[native.bindings]]` in the package that owns the capability (`GPU`, `Crypto/Hash`, `UI/Native` style), bound to that package's per-OS provider module. Keep raw pointers `private` inside the lowest-level runtime/provider leaf when unavoidable, and never leak raw pointers, file descriptors, or C `snake_case` struct fields in exported stdlib APIs.

## 3. Package manifests and native boundaries

Read `references/native-bindings.md` whenever creating or editing `btrc.toml` or `.h` files.

- Every BTRC package directory owns one `btrc.toml` with `manifest-version = 1`, `[package] name = "..."`, and an explicit `exports = [...]` list naming only its public modules.
- Cross-package imports declare `[dependencies]` in `btrc.toml` (`foo = { path = "../foo" }`). Never climb out of a package root with `../../../` relative imports.
- Build Nix packages through `inputs.btrc.lib.buildPackage pkgs` with `linkPlan = true` so `[[native.pkg-config]]` and `[[native.libraries]]` in `btrc.toml` drive compiler and linker flags from one source of truth. Register every `.c` and `.h` file in `ci/native.nix` so `-Wall -Wextra -Werror` covers it.
- Bind one focused C11 `.h` header to one BTRC wrapper module (`module = "..."`, `header = "..."`, `language = "c"`, `standard = "c11"`).
- Keep C ceremony in `.h` and domain policy in `.btrc`. The `.h` file translates C structs, bitmasks, `errno`, callbacks, and out-parameters into opaque handle typedefs, scalar inputs/outputs, and owned/copied results declared in `btrc.toml` (`[native.bindings.resources.<Handle>]`, `owned-results`, `borrowed-parameters`, `read-only-borrows`, `[native.bindings.copied-results.<fn>]`).
- Never write symbol-dump manifests that export raw C structs or 30+ unbound C functions into `.btrc`, and never create 1-line stub modules (`Native.btrc`, `Posix.btrc`) whose sole job is re-exporting C headers.

## 4. Naming and module design

- Files: `PascalCase.btrc`, matching the primary exported type (`DesktopEntry.btrc`, `TrustedFirewall.btrc`). Do not repeat the enclosing directory name on every file (`Planner.btrc` and `Slots.btrc` inside `immutability/`, never `ImmutabilityPlanner.btrc`).
- Types: `PascalCase` classes and enums (`NetworkPrefix`, `SleepPhase`), `I`-prefixed interfaces (`IControllerLink`, `ISecretStore`).
- Members and variables: `camelCase` methods, fields, parameters, and locals (`prefixLength`, `normalize`, `relativePath`). Never define `snake_case` BTRC identifiers.
- Enum values: `UPPER_SNAKE_CASE` (`SLEEP_LOCKED`, `MOUNT_READY`) for plain enums; `PascalCase` variants for `enum class` algebraic sums. Use enums instead of classes full of static string getter methods.
- Domain nouns over `*Manager`: Name classes for the state, resource, or concept they represent (`EncryptedSdCard`, `ScreenLayout`, `SnapshotStore`, `DesktopEntry`). Avoid generic `*Manager` bags and 20-line stateless wrapper classes whose single method belongs on an existing type or module.
- Imports: Import the specific `Library.<Domain>.<Package>` or package module a file uses (`import Library.System.FileSystem;`, `import Library.{System.Process, System.Platform};`, `import testkit.Check;`). Strict imports are the default: every file imports what it names. Never use legacy `std.*` imports, wildcard imports, or the flat pre-restructure paths (`Library.FileSystem`, `Library.Process`, `Library.Digest`, `Library.Network`, `Library.GUI`), and delete unused imports whenever refactoring.
- Prelude: `Vector`, `Map`, `Set`, `Array`, `List`, `Iterable`, `Bytes`, `StringBuilder`, `Strings` (with `UTF8`), `Math`, `JSON` (`JSONValue`), `DateTime`, and `Timer` (with `MonotonicClock`) are imported into every program by the Core prelude (`src/stdlib/Core/btrc.toml`, `prelude`). Do not import them. `--no-stdlib` switches the prelude off, so programs are transpiled without that flag.
- Stdlib layout: `src/stdlib` has eleven domains, and a module path reads domain, package, module.
  - `Core`: the prelude, plus `Library.Core.Bytes.Base64`, `Library.Core.Bytes.BitPattern`, `Library.Core.Compression.Gzip`, `Library.Core.Data.TOML`, `Library.Core.Math.Random`, `Library.Core.Text.Glob`, `Library.Core.Text.Regex`.
  - `System`: `Library.System.FileSystem` (`FileSystem`, `Path`, `PathTools`, `FileStatus`, `Directory`, the exact handles and `AdvisoryFileLock`; also `.FileTree`, `.FileWatcher`, `.MappedFile`, `.ApplicationDirectories`), `Library.System.Process` (`Process`, `ChildProcess`, `BackgroundProcess`, `PipeProcess`, `UnixShell`, `ShellWords`), `Library.System.Platform` (`Platform`, `Environment`), `Library.System.CLI`, `Library.System.Terminal` (`Terminal`, `.Console`, `.PTYProcess`, `.TerminalPasswordInput`), `Library.System.Concurrency`, `Library.System.Daemon`, `Library.System.FUSE`, `Library.System.Graph`.
  - `Net`: `Library.Net.Sockets`, `Library.Net.HTTP`, `Library.Net.TLS`, `Library.Net.IPC`.
  - `Crypto`: `Library.Crypto.Hash`, `Library.Crypto.Keys`, `Library.Crypto.Channel`, `Library.Crypto.Primitives`.
  - `UI`: `Library.UI.Native` (windows, controls, `App`, `.Tray`, `.WebView`), `Library.UI.Canvas`, `Library.UI.Fonts`.
  - `GPU` (`Library.GPU` with first-party `btrc-gpu` and `@gpu` compute/vertex/pixel shaders; `wgpu-native` is retired), `ML` (`Library.ML`: tensors, activations, attention, GGUF/Safetensors, BLAS/GPU compute), `Media` (`Audio`, `Image`, `Realtime`, `Transport`), `Hardware` (`Bluetooth`, `HID`, `USB`), `Interop` (`Callback`, `DBus`, `COM`, `Java`), and `Library.Testing`.
- Removed from the stdlib: `Library.Steam` is the `Steam` package of `schiffy91/steam-cli` (a flake input plus a `[dependencies]` path, imported as `import Steam.SteamShortcuts;`), `Library.Result` is gone (section 6), and `Library.Crypto.Sodium` is replaced by `Library.Crypto.Keys` and `Library.Crypto.Channel`.

## 5. Idiomatic expressions, types, and collections

- Entrypoints: Write `void main(Vector<string> args)`, `int main(Vector<string> args)`, or `int main()`. Never declare `int main(int argc, char** argv)`.
- Universal `.length`: Read size via the `.length` property across strings, `Bytes`, `Vector`, `Array`, `List`, `Map`, `Set`, `Span`, `OwnedBuffer`, `CLIArgs`, and `JSONValue` arrays and objects (`items.length`, `text.length`), and emptiness via `.isEmpty()`. The stdlib has no `.len()`, `.size()`, `.count()`, or `.length()` on a collection any more; `size()` survives only on file objects (`FileSnapshot`, `RegularFileSnapshot`, `MappedFile`).
- Equality: Compare strings with `==` and `!=` (`mode == "active"`, `name != ""`), which BTRC lowers to null-safe `strcmp`, and compare `Bytes` the same way. Do not write Java-style `mode.equals("active")`.
- `var`: Use `var` when the initializer makes the type clear (`var slash = cidr.indexOf("/");`, `var headers = Map<string, string>();`). Write an explicit type when initializing a nullable local to `null` (`string? token = null;`) or choosing a specific integer/float width (`uint32_t`, `long`).
- String formatting: Use f-strings (`f"mount {device} at {target}"`) instead of `+` concatenation chains. Inside loops, build text with `StringBuilder` or `Vector<string>` + `.join("\n")`.
- Collection literals: Initialize vectors and maps with `[]` and `{}` (`Vector<string> names = [];` or `var names = Vector<string>();`), also as an argument or a return value whose type the literal fills (`groups.put(title, []);`). Never write `new Vector<T>()` or `new Map<K, V>()`, and never reach a collection's storage (`.data`, `.len`, `.cap` are private): use `get`/`set`, iteration, `slice`, and on `Bytes` the endian readers, `appendBytes` and `copyInto`.
- Iteration and algorithms: Prefer `for item in items` on sequences and `for key, value in map` on maps. Use `Vector.sortBy` / `sortedBy`, `Bytes` endian helpers, `PathTools`, and `Strings` methods instead of hand-written loops.
- Octal file modes: Write octal literals (`0o755`, `0o644`, `0o600`, `0o700`), never opaque decimal numbers like `493`, `420`, `384`, or `63`.

## 6. Error handling and scoped cleanup

- One error model (`T?` + `enum class` + `throw`):
  - Return `T?` (using `?.` and `??`) when absence needs no explanation (`find`, `lookup`, `normalize`).
  - Return an `enum class` when callers branch on expected domain outcomes (`Ready(string path)`, `Locked`, `Missing`).
  - Use `throw` for operational or unexpected failures, catching only at recovery boundaries or at `main`. Do not use `Result<T, E>` (`Library.Result` is gone), and never call `exit(1)` or `abort()` inside library code because `exit(1)` bypasses destructors and `finally` blocks. `Console.fatal` no longer exists: `throw` the message.
  - Read the stdlib's own result objects by their accessors. The file system's exact-handle calls return `...Open` and `...Result` values (`FileHandleOpen`, `FileSnapshotResult`, `DurableReplaceResult`) with `ok()`, `isFailed()` and `error()`. A private read (`PrivateFileRead`) has no `ok()`: it has one predicate per state, `isRead()`, `isMissing()` and `isFailed()`, so a failure is told apart from a file that is not there yet.
- Prefer RAII scopes: Bind cleanup to scope-owned objects (`__del__` or `unique` native resource handles like `AdvisoryFileLock`, `RootSecretFile`, `TestDirectory`) whenever a resource has a lexical lifetime, reserving `try`/`finally` for ad-hoc state restoration.
- Quiet libraries: Library modules must not write directly to `stderr` or `stdout` unless terminal output is their explicit responsibility. Include the operation, target path or command, and failure reason in thrown messages.

## 7. Processes, CLI, structured data, and secrets

- Unified `Process` execution:
  - Use `Process.run(executable, args, ...)` or `ChildProcess.run` (pipe-backed `stdin` / `stdinBytes`, `Bytes`-capable output, explicit `timeoutMs`, `check=true` when non-zero exit should throw) for direct commands.
  - Use `Process.shell` / `UnixShell` only when shell pipelines or redirections express the operation more clearly, quoting every dynamic value with `ShellWords.quote(...)`.
  - Use `Process.start` (a `BackgroundProcess`) or `Process.pipe` (a `PipeProcess`) for managed background or streaming processes and `Process.exec` for `execvp` handoff.
- Structured tool output: Pass `--json` (`ip -json`, `findmnt --json`, `kscreen-doctor --json`, `lsblk --json`, `qemu-img info --output=json`) and parse with `JSONValue.parse` (or `Path.readJSON` for a file). Do not scrape human-formatted CLI output with `sed`, `awk`, `cut`, or fragile substring offsets when structured output exists.
- Declarative CLI specs: Define subcommands, boolean flags, value options, help text, and shell completions in one schema (`Library.System.CLI` `CLISpec`), rejecting unknown flags with a clear usage error. Take the arguments from `main(Vector<string> args)` and wrap them with `CLIArgs.from(args)`: the `CLIArgs(argc, argv)` constructor is private.
- Secret hygiene: Never pass passwords, LUKS keys, tokens, or signing keys in `argv` (`/proc/<pid>/cmdline`), child environment variables, or `/tmp` files. Deliver secrets via pipe-backed `stdin`/`stdinBytes`, an inherited file descriptor, or a `0o600` file under `/run` (`RootSecretFile`).
- Root state paths: Services and root tools must store caches, sockets, locks, and staging files under `/run/<name>` (with explicit directory modes), never world-writable `/tmp`.

## 8. Testing

- Assertions and temp state: Use `Library.Testing` (`Test`, `TestSuite`, `Expect`, and RAII `TestDir`) for unit and integration tests, and btrc's `testkit` package (`testkit.Check`, `testkit.TestDirectory`, `testkit.Lab`) for process and VM scenarios. Never `#include <assert.h>` and never hardcode fixed `/tmp/...` paths that collide across parallel runs.
- Test the real boundary: Unit-test pure parsers, planners, and state machines directly. When changing boot, disk, encryption, sleep/lock, recovery, GUI, or LSP behavior, also run the simulator, VM lab, or protocol test that exercises the user-facing workflow.

## 9. Pre-completion checklist

Before finishing any BTRC task:

1. Search neighboring modules with `rg` so you fix the whole pattern across the tree.
2. Confirm zero `#include`, `extern`, raw pointers, `malloc`/`free`, raw POSIX calls, or `<assert.h>` remain in touched `.btrc` files.
3. Confirm `btrc.toml` sets explicit `exports = [...]`, `btrc.nix` builds cleanly with `linkPlan = true`, and any `.c`/`.h` file is registered in `ci/native.nix`.
4. Confirm no secret crosses `argv`, env vars, or `/tmp`, and file modes use `0o` octal literals.
5. Run `repo-tools lint` and the relevant unit/VM test suites.
