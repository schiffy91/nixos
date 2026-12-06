# Use the compiler pinned in flake.lock by default, found once for the whole run. Override BTRC=...
# when intentionally testing a local btrcpy checkout.
ifndef BTRC
BTRC := $(shell nix build --no-warn-dirty --no-link --print-out-paths --inputs-from . btrc\#btrcpy 2>/dev/null)/bin/btrcpy
endif
# Everything not named below can be built at once. A graph run holds its workspace, so the targets
# that start one after another keep their order.
ifeq (,$(filter -j%,$(MAKEFLAGS)))
MAKEFLAGS += -j$(shell nproc 2>/dev/null || echo 4)
endif
.NOTPARALLEL: check test quick smoke host-smoke harness
CC ?= cc
CFLAGS ?= -std=c11 -pedantic -ffunction-sections -fdata-sections
# Programs are transpiled program-only with strict imports and reference the
# prebuilt stdlib archive (built by `--build-stdlib`); they include
# btrc_stdlib.h and link libbtrc.a. No --no-stdlib: it switches off the Core
# prelude that supplies Vector, Map, Bytes, Strings and JSON to every file.
TRANSPILER_FLAGS ?= --strict-imports --stdlib "$(CURDIR)/$(STDLIB_DIR)"
NIXOSCTL_LIBS ?= -Wl,--gc-sections -lm -lpthread -lutil -lcrypt
TRAY_LIBS ?= -Wl,--gc-sections -lm -lpthread

BUILD_DIR := build
STDLIB_DIR := $(BUILD_DIR)/stdlib
STDLIB_HEADER := $(STDLIB_DIR)/btrc_stdlib.h
STDLIB_IMPL := $(STDLIB_DIR)/btrc_stdlib.c
STDLIB_MANIFEST := $(STDLIB_DIR)/btrc_stdlib.manifest
STDLIB_LIB := $(BUILD_DIR)/libbtrc.a
BTRC_STAMP := $(BUILD_DIR)/.btrc-tool
NIXOSCTL_ENTRY := config/pkgs/utils/nixosctl/Main.btrc
NIXOSCTL_C_OUT := $(BUILD_DIR)/nixosctl.c
NIXOSCTL_BIN := $(BUILD_DIR)/nixosctl
LAB_ENTRY := config/pkgs/utils/nixosctl/lib/simulator/Main.btrc
LAB_C_OUT := $(BUILD_DIR)/nixosctl-lab.c
LAB_BIN := $(BUILD_DIR)/nixosctl-lab
TRAY_ENTRY := config/pkgs/utils/nixosctl/ui/Main.btrc
TRAY_C_OUT := $(BUILD_DIR)/nixosctl-tray.c
TRAY_BIN := $(BUILD_DIR)/nixosctl-tray
# <binary name>:<entry point>, one per unit suite
UNIT_TESTS := \
	nixos_paths:tests/core/NixosPathsTests.btrc \
	nixos_config:tests/core/NixosConfigTests.btrc \
	password_change:tests/core/PasswordChangeTests.btrc \
	rebuild_plan:tests/core/RebuildPlanTests.btrc \
	pending_changes:tests/core/PendingChangesTests.btrc \
	secure_boot:tests/secure-boot/VerificationTests.btrc \
	spec:tests/harness/SpecTests.btrc \
	state_hash:tests/harness/StateHashTests.btrc \
	offline_install:tests/installer/OfflineInstallTests.btrc \
	interactive:tests/core/InteractiveTests.btrc \
	power:tests/core/PowerTests.btrc \
	key_codes:tests/harness/KeyCodeTests.btrc \
	ci_tools:tests/ci/ToolsTests.btrc \
	ci_pipe:tests/ci/PipeTests.btrc \
	recovery_mount:tests/recovery/MountTests.btrc \
	secure_boot_archive:tests/secure-boot/ArchiveTests.btrc \
	wow_lock:tests/gaming/wow/LockTests.btrc \
	networking_rules:tests/networking/RulesTests.btrc \
	wake:tests/core/WakeTests.btrc
unit_name = $(firstword $(subst :, ,$(1)))
unit_entry = $(lastword $(subst :, ,$(1)))
UNIT_BINS := $(foreach t,$(UNIT_TESTS),$(BUILD_DIR)/$(call unit_name,$(t))_test)
BIN := $(NIXOSCTL_BIN)
BINS := $(NIXOSCTL_BIN) $(LAB_BIN) $(TRAY_BIN) $(BUILD_DIR)/boot-evidence
SOURCES := $(shell rg --files config tests ci -g '*.btrc' -g '*.h' -g btrc.toml -g btrc.lock | sort)
UNIT_NAMES := $(foreach t,$(UNIT_TESTS),$(call unit_name,$(t)))
# <program>=<entry point> for everything built here: ci/btrc-deps.py lists what each is made from, so an
# edit rebuilds the programs that include the edited file and no others. Without python3 (the installer
# has none) a program depends on every source, as before.
PROGRAMS := nixosctl=$(NIXOSCTL_ENTRY) nixosctl-lab=$(LAB_ENTRY) nixosctl-tray=$(TRAY_ENTRY) \
	host-picker-test=tests/host-picker/Main.btrc source-hash-test=tests/harness/source-hash/Main.btrc \
	disabled-node-test=tests/harness/disabled/Main.btrc graph-runner-test=tests/harness/runner/Main.btrc \
	host-timeout-test=tests/harness/timeout/Main.btrc boot-evidence=tests/hosts-boot/Main.btrc \
	boot-evidence-test=tests/hosts-boot/EvidenceTests.btrc \
	$(foreach t,$(UNIT_TESTS),$(call unit_name,$(t))_test=$(call unit_entry,$(t)))
PROGRAM_DEPS := $(BUILD_DIR)/deps.mk
made_from = $(or $(DEPS_$(1)),$(SOURCES))

# Every one of these just forwards to tests/Makefile under the same name
TESTS_TARGETS := installer-download download install-system \
	immutability-reset immutability-key-encoding installer-ssh password-change \
	secure-boot-capabilities secure-boot-install secure-boot-lanzaboote \
	graph-list graph-status graph-coverage graph-gc graph-aarch64 graph-deck graph-installer-ssh chain clean-vms

.PHONY: all help dirs transpile build-stdlib build unit run-boot-evidence-test run-shell-tests quick smoke host-smoke \
	check test gaming hdr-screencast install iso iso-write graph-required \
	graph-default graph-full graph-early run-required installer-ssh-smoke cache cache-all \
	cache-serve clean $(TESTS_TARGETS)

all: build

.PHONY: lint
lint: tests/testkit config/pkgs/gaming/steam/steam-cli
	nix-shell ci/tools.nix -A shell --run 'repo-tools lint'

help:
	@printf '%s\n' 'Build:'
	@printf '%s\n' '  build             nixosctl and the tray binary'
	@printf '%s\n' '  clean             remove build/'
	@printf '%s\n' ''
	@printf '%s\n' 'Tests, fastest first:'
	@printf '%s\n' '  lint              repository compilers, linters and workspace diagnostics'
	@printf '%s\n' '  unit              in-process suites, no VM (seconds)'
	@printf '%s\n' '  quick             unit + a CLI smoke'
	@printf '%s\n' '  harness           the graph runner and the host picker, through their own binaries'
	@printf '%s\n' '  check             quick + harness + gaming; what to run before committing'
	@printf '%s\n' '  graph-default     the graph default set (alias: graph-early)'
	@printf '%s\n' '  graph-required    the graph required set, i.e. every guarded contract (aliases: graph-full, run-required)'
	@printf '%s\n' '  hdr-screencast    KWin HDR capture; needs a real GPU, so not in check'
	@printf '%s\n' ''
	@printf '%s\n' 'Install:'
	@printf '%s\n' '  install           build the CLI and install this host from an ISO'
	@printf '%s\n' '  iso               build the installer ISO (ISO_SYSTEM=aarch64-linux for the Deck)'
	@printf '%s\n' '  iso-write         write it to DEVICE=/dev/sdX'
	@printf '%s\n' ''
	@printf '%s\n' 'One scenario at a time: make <node>, e.g. make immutability-reset'
	@printf '%s\n' '  make -C tests help   lists them; several run a real QEMU install'
	@printf '%s\n' ''
	@printf '%s\n' 'Neither graph-required nor graph-full runs every node: both mean the'
	@printf '%s\n' 'required set. Name a node explicitly for anything outside it.'

# nixosctl checks password hashes with libxcrypt: the header reader needs crypt.h and the link needs libcrypt,
# and a bare shell has a path to neither.
LIBXCRYPT := nixpkgs\#libxcrypt^out
LIBXCRYPT_ROOT := $(shell nix build --no-link --print-out-paths --inputs-from . $(LIBXCRYPT) 2>/dev/null)
export CPATH := $(LIBXCRYPT_ROOT)/include$(if $(CPATH),:$(CPATH))
export LIBRARY_PATH := $(LIBXCRYPT_ROOT)/lib$(if $(LIBRARY_PATH),:$(LIBRARY_PATH))

dirs: | tests/testkit
	mkdir -p $(BUILD_DIR)

# The tests import btrc's testkit (Check, Lab, ...) as a package. It lives in btrc: a Nix build places it at
# tests/testkit, and here it is linked there from the btrc this repository's lock names.
tests/testkit: flake.lock
	ln -sfn "$$(nix eval --raw --no-warn-dirty --inputs-from . 'btrc#lib.testkit')" $@

# The steam tools read and write Steam's shortcut file through the Steam package of schiffy91/steam-cli. Their
# manifest names it beside their sources: a Nix build places it there, and here it is linked there from the
# steam-cli this repository's lock names.
STEAM_PACKAGE := config/pkgs/gaming/steam/steam-cli
$(STEAM_PACKAGE): flake.lock
	ln -sfn "$$(nix eval --raw --no-warn-dirty '.#lib.steamPackage')" $@

# Rewritten only when the compiler is another one, so a new compiler rebuilds everything and the same one nothing.
.PHONY: FORCE
FORCE:

$(BTRC_STAMP): FORCE | dirs
	@tmp="$@.tmp"; \
	printf '%s\n' "$(BTRC)" > "$$tmp"; \
	if test -f "$@" && cmp -s "$$tmp" "$@"; then rm "$$tmp"; else mv "$$tmp" "$@"; fi

# Compile the stdlib once into a reusable archive (header + impl + manifest),
# then a static library for local linking.
build-stdlib: $(STDLIB_LIB)

# The list of sources, rewritten only when a file comes or goes: a deleted file must remake the dependencies,
# which name it, and it has no time of its own to be newer by.
SOURCE_LIST := $(BUILD_DIR)/sources.list
$(SOURCE_LIST): FORCE | dirs
	@printf '%s\n' $(SOURCES) | cmp -s - "$@" || printf '%s\n' $(SOURCES) > "$@"

$(PROGRAM_DEPS): $(SOURCES) $(SOURCE_LIST) ci/btrc-deps.py Makefile | dirs
	@if command -v python3 >/dev/null 2>&1; then python3 ci/btrc-deps.py $(PROGRAMS) > "$@.tmp" && mv "$@.tmp" "$@"; else : > "$@"; fi

-include $(PROGRAM_DEPS)

$(STDLIB_MANIFEST): flake.lock $(BTRC_STAMP) | dirs
	$(BTRC) --build-stdlib "$(CURDIR)/$(STDLIB_DIR)"
	@touch "$@"

$(STDLIB_LIB): $(STDLIB_MANIFEST)
	$(CC) $(CFLAGS) -ffunction-sections -fdata-sections -c "$(CURDIR)/$(STDLIB_IMPL)" -o "$(CURDIR)/$(BUILD_DIR)/btrc_stdlib.o"
	ar rcs "$(CURDIR)/$(STDLIB_LIB)" "$(CURDIR)/$(BUILD_DIR)/btrc_stdlib.o"

transpile: $(NIXOSCTL_C_OUT) $(TRAY_C_OUT)

$(NIXOSCTL_C_OUT): $(call made_from,nixosctl) $(STDLIB_MANIFEST) $(BTRC_STAMP) | dirs
	$(BTRC) $(TRANSPILER_FLAGS) "$(CURDIR)/$(NIXOSCTL_ENTRY)" -o "$(CURDIR)/$(NIXOSCTL_C_OUT)"
	@touch "$@"  # the compiler keeps an unchanged output's time, which would leave it stale for good

	@touch "$@"

# Library.Tray's Linux provider binds libdbus, so its typed header import
# needs pkg-config at transpile time and dbus-1 at link time.
$(TRAY_C_OUT): $(call made_from,nixosctl-tray) flake.lock $(BTRC_STAMP) | dirs
	$(BTRC) --strict-imports "$(CURDIR)/$(TRAY_ENTRY)" -o "$(CURDIR)/$(TRAY_C_OUT)"
	@touch "$@"

build: $(BINS)

$(BUILD_DIR)/host-picker-test: $(call made_from,host-picker-test) flake.lock $(BTRC_STAMP) | dirs
	$(BTRC) --strict-imports tests/host-picker/Main.btrc -o "$(BUILD_DIR)/host-picker-test.c"
	$(CC) $(CFLAGS) -O2 "$(BUILD_DIR)/host-picker-test.c" -lm -lpthread -lutil -o "$@"

$(BUILD_DIR)/source-hash-test: $(call made_from,source-hash-test) flake.lock $(BTRC_STAMP) | dirs
	$(BTRC) --strict-imports tests/harness/source-hash/Main.btrc -o "$(BUILD_DIR)/source-hash-test.c"
	$(CC) $(CFLAGS) -O2 "$(BUILD_DIR)/source-hash-test.c" -lm -lpthread -o "$@"

$(BUILD_DIR)/disabled-node-test: $(call made_from,disabled-node-test) flake.lock $(BTRC_STAMP) | dirs
	$(BTRC) --strict-imports tests/harness/disabled/Main.btrc -o "$(BUILD_DIR)/disabled-node-test.c"
	$(CC) $(CFLAGS) -O2 "$(BUILD_DIR)/disabled-node-test.c" -lm -lpthread -o "$@"

$(BUILD_DIR)/graph-runner-test: $(call made_from,graph-runner-test) flake.lock $(BTRC_STAMP) | dirs
	$(BTRC) --strict-imports tests/harness/runner/Main.btrc -o "$(BUILD_DIR)/graph-runner-test.c"
	$(CC) $(CFLAGS) -O2 "$(BUILD_DIR)/graph-runner-test.c" -lm -lpthread -o "$@"

$(BUILD_DIR)/host-timeout-test: $(call made_from,host-timeout-test) flake.lock $(BTRC_STAMP) | dirs
	$(BTRC) --strict-imports tests/harness/timeout/Main.btrc -o "$(BUILD_DIR)/host-timeout-test.c"
	$(CC) $(CFLAGS) -O2 "$(BUILD_DIR)/host-timeout-test.c" -lm -lpthread -o "$@"

$(BUILD_DIR)/boot-evidence: $(call made_from,boot-evidence) flake.lock $(BTRC_STAMP) | dirs
	$(BTRC) --strict-imports tests/hosts-boot/Main.btrc -o "$(BUILD_DIR)/boot-evidence.c"
	$(CC) $(CFLAGS) -O2 "$(BUILD_DIR)/boot-evidence.c" -lm -lpthread -o "$@"

$(BUILD_DIR)/boot-evidence-test: $(call made_from,boot-evidence-test) flake.lock $(BTRC_STAMP) | dirs
	$(BTRC) --strict-imports tests/hosts-boot/EvidenceTests.btrc -o "$(BUILD_DIR)/boot-evidence-test.c"
	$(CC) $(CFLAGS) -O2 "$(BUILD_DIR)/boot-evidence-test.c" -lm -lpthread -o "$@"

$(NIXOSCTL_BIN): $(NIXOSCTL_C_OUT) $(STDLIB_LIB) $(LAB_BIN)
	$(CC) $(CFLAGS) -I"$(CURDIR)/$(STDLIB_DIR)" "$(CURDIR)/$(NIXOSCTL_C_OUT)" "$(CURDIR)/$(STDLIB_LIB)" -o "$(CURDIR)/$(NIXOSCTL_BIN)" $(NIXOSCTL_LIBS)

# The VM lab (vm, e2e, graph): nixosctl hands those commands to the lab beside it, so one is never built without the other, or older than it.
$(LAB_C_OUT): $(call made_from,nixosctl-lab) $(STDLIB_MANIFEST) $(BTRC_STAMP) | dirs
	$(BTRC) $(TRANSPILER_FLAGS) "$(CURDIR)/$(LAB_ENTRY)" -o "$(CURDIR)/$(LAB_C_OUT)"
	@touch "$@"

$(LAB_BIN): $(LAB_C_OUT) $(STDLIB_LIB)
	$(CC) $(CFLAGS) -I"$(CURDIR)/$(STDLIB_DIR)" "$(CURDIR)/$(LAB_C_OUT)" "$(CURDIR)/$(STDLIB_LIB)" -o "$(CURDIR)/$(LAB_BIN)" $(NIXOSCTL_LIBS)


$(TRAY_BIN): $(TRAY_C_OUT)
	$(CC) $(CFLAGS) "$(CURDIR)/$(TRAY_C_OUT)" -o "$(CURDIR)/$(TRAY_BIN)" $(TRAY_LIBS)

define UNIT_TEST_RULES
$$(BUILD_DIR)/$(1)_test.c: $$(call made_from,$(1)_test) $$(STDLIB_MANIFEST) $$(BTRC_STAMP) | dirs
	$$(BTRC) $$(TRANSPILER_FLAGS) "$$(CURDIR)/$(2)" -o "$$@"
	@touch "$$@"

$$(BUILD_DIR)/$(1)_test: $$(BUILD_DIR)/$(1)_test.c $$(STDLIB_LIB)
	$$(CC) $$(CFLAGS) -I"$$(CURDIR)/$$(STDLIB_DIR)" "$$<" "$$(CURDIR)/$$(STDLIB_LIB)" -o "$$@" $$(NIXOSCTL_LIBS)
endef
$(foreach t,$(UNIT_TESTS),$(eval $(call UNIT_TEST_RULES,$(call unit_name,$(t)),$(call unit_entry,$(t)))))

# Each suite is its own target, so they run together. Closed stdin: prompts must not spin.
run-unit-%: $(BUILD_DIR)/%_test
	./$< < /dev/null

run-boot-evidence-test: $(BUILD_DIR)/boot-evidence-test
	./$<

run-shell-tests:
	bash tests/core/shell_tools.sh
	bash tests/ci/checks_script.sh
	bash tests/ci/program_deps.sh

unit: $(addprefix run-unit-,$(UNIT_NAMES)) run-boot-evidence-test run-shell-tests

quick: $(BIN) unit
	@set +e; output="$$(NIXOS_CONFIG_ROOT="$(CURDIR)" ./$(BIN) 2>&1)"; status=$$?; \
	printf '%s\n' "$$output"; \
	test $$status -eq 1; \
	printf '%s\n' "$$output" | grep -q 'Usage: nixosctl'

smoke: quick

# The graph runner over fixture graphs, and the host picker: each drives the real binary. They were
# graph nodes; a runner is not well tested by a run of itself.
HARNESS_TESTS := graph-runner-test disabled-node-test source-hash-test host-timeout-test host-picker-test
.PHONY: harness
harness: $(BIN) $(addprefix $(BUILD_DIR)/,$(HARNESS_TESTS))
	@for test in $(HARNESS_TESTS); do ./$(BUILD_DIR)/$$test || exit 1; done

check test: quick harness gaming

.PHONY: gaming
gaming:
	$(MAKE) -C tests gaming

# Needs a real GPU, so deliberately not part of check/test
.PHONY: hdr-screencast
hdr-screencast:
	config/pkgs/gaming/sunshine/hdr-screencast-test/hdr-screencast-test $(ARGS)

# Installs this host from an installer ISO; nixosctl elevates and prompts itself
install: $(BIN)
	./$(BIN) install $(ARGS)

# ISO_SYSTEM builds for another architecture, e.g. make iso ISO_SYSTEM=aarch64-linux
ISO_SYSTEM ?= $(shell nix eval --raw --impure --expr builtins.currentSystem)
ISO_LINK := $(BUILD_DIR)/iso

ISO_PACKAGE := installer$(if $(HOST),-$(HOST),)

iso: | dirs ## Build the installer ISO for ISO_SYSTEM [HOST=name] -> build/iso
	nix build --no-warn-dirty ".#packages.$(ISO_SYSTEM).$(ISO_PACKAGE)" -o "$(ISO_LINK)"
	@printf '%s\n' "$$(ls $(ISO_LINK)/iso/*.iso)"

iso-write: iso ## Write the ISO to DEVICE, e.g. make iso-write DEVICE=/dev/sdX
	@test -n "$(DEVICE)" || { printf '%s\n' 'set DEVICE, e.g. make iso-write DEVICE=/dev/sdX' >&2; exit 1; }
	@test -b "$(DEVICE)" || { printf '%s\n' '$(DEVICE) is not a block device' >&2; exit 1; }
	@lsblk -no NAME,SIZE,MODEL,TRAN,RM "$(DEVICE)"
	@printf '%s' 'erase this device? [y/N] ' && read answer && test "$$answer" = y
	sudo dd if="$$(ls $(ISO_LINK)/iso/*.iso)" of="$(DEVICE)" bs=4M status=progress oflag=sync

# Shared with the other repositories on this host. A comment after the value would add its spaces to it.
CACHE_DIR ?= $(HOME)/.cache/nix-cache
CACHE_PORT ?= 8080

$(BUILD_DIR)/repo-tools: $(shell rg --files ci -g '*.btrc') ci/tools.nix flake.lock | dirs
	nix-build ci/tools.nix -A package --out-link "$@"

cache: $(BUILD_DIR)/repo-tools ## Build this host's ci/targets.nix attrs, sign them, and add them to build/cache
	$(BUILD_DIR)/repo-tools/bin/repo-tools publish --dir "$(CACHE_DIR)"

cache-all: $(BUILD_DIR)/repo-tools ## The same for everything a host activates (every installer in `local`)
	$(BUILD_DIR)/repo-tools/bin/repo-tools publish --all --dir "$(CACHE_DIR)"

cache-serve: ## Serve build/cache over HTTP for the other machines (CACHE_PORT=8080)
	@printf 'serving %s on port %s; substituter: http://%s.local:%s\n' "$(CACHE_DIR)" "$(CACHE_PORT)" "$$(hostname)" "$(CACHE_PORT)"
	@nix-shell ci/tools.nix -A shell --run 'darkhttpd "$(CACHE_DIR)" --port "$(CACHE_PORT)"'

$(TESTS_TARGETS): $(BIN)
	$(MAKE) -C tests $@

# run-required covers the graph's required set, run with no targets covers default
graph-required: $(BIN)
	$(MAKE) -C tests graph-full

graph-default: $(BIN)
	$(MAKE) -C tests graph-early

# kept so existing invocations and muscle memory keep working
smoke host-smoke: quick
installer-ssh-smoke: installer-ssh
graph-full run-required: graph-required
graph-early: graph-default

clean:
	rm -rf $(BUILD_DIR)
