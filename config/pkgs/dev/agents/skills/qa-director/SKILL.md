---
name: qa-director
description: Use when building, auditing, or gating quality, frame pacing, input responsiveness, memory stability, or end-to-end behavior in any btrc application. Enforces QASuite graph coverage, UIMonkey layout and resize sweeps, 6-platform UITelemetry budgets, and btrc-drive live CUJ verification with real framebuffer and state assertions.
metadata:
  short-description: Mandatory QA, live CUJ driver, and game-dev telemetry standard for btrc apps
---

# QA Director

Every `btrc` application ships with automated state-graph verification, live UI interaction tests, and game-dev frame telemetry. Do not sign off on an app from unit tests alone or from hand-inspected static screenshots.

## Harness safety

Every live GUI test and capture must stay isolated to its own window, bounded in time, and safe for the host desktop.

- Run automated GUI binaries off-focus with `BTRC_GUI_BACKGROUND=1`, fail-fast watchdog checks with `BTRC_UI_WATCHDOG_FAIL=1`, and Metal validation with `MTL_DEBUG_LAYER=1` on macOS.
- Wrap every live capture or driver run in the capture lock with a 120 second ceiling so a wedged process cannot block other work:
  `~/.cache/btrc/tools/withlock.sh gui-capture perl -e 'alarm 120; exec @ARGV' <command...>`
- Never inject global desktop input. Do not use `CGEventPost`, `Quartz.CGEvent*`, `osascript` clicks or keystrokes, `xdotool`, or desktop-wide `AXUIElementPerformAction`.
- Never attach `lldb` while holding `gui-capture`.

## State graph, journeys, and resource checks (`Library.Testing.QA`)

Every CLI tool, daemon, engine, and GUI application must include a `QASuite` target covering its real state machine:

- Declare reachable states with runtime predicates (`.state(name, check)`), directed transitions (`.transition(from, to, action, fn, kind, weight)`), and global invariants (`.invariant(name, check)`).
- Run automatic BFS exploration with `.exploreAllEdges(true)` and fail if `stateCoveragePct < 100.0` or `edgeCoveragePct < 100.0`.
- Add deterministic multi-step workflows with `.journey(name, steps, repeats)` to catch state corruption, stalls, and leaks across repeated user flows.
- Run state-aware seeded monkey fuzzing with `.monkey(seed, steps)` so failures emit a reproducible seed and minimal transition trace.
- Enforce `QABudget` ceilings for single-step stalls (`maxStallMs`), p95 latency (`maxP95Ms`), view switches (`maxViewSwitchMs`), sustained loop frame rate (`minSustainedFps`, `maxFrameP95Ms`), caught exceptions (`maxExceptions(0)`), watchdog trips (`maxWatchdogTrips(0)`), process RSS growth (`maxRssGrowthMb`), and idle CPU percentage (`maxIdleCpuPct` via `idleCheck` and `QAProcessMetrics`).

## Live resize and layout invariants (`Library.UI.Native.UIMonkey`)

Every native GUI application must run `UIMonkeyRunner` with `UIMonkeyBudget` and `UIWatchdogProbe`:

- Sweep window dimensions continuously with `benchmarkResizeSweep` (`UIWindowResizeSweep`, default 60 steps across compact through desktop sizes) without exceeding frame budgets or triggering `UIWatchdog` stalls or blocking-call violations.
- Verify playback or continuous interaction loops with `benchmarkPlayback` when the app animates, scrubs, or streams frames.
- Assert layout invariants across tested viewports: zero overlapping sibling controls, zero clipped or truncated labels, valid hit-target bounds, and clean restoration after resize.

## 6-platform game-dev telemetry (`Library.UI.Native.UITelemetry`)

`UITelemetry` collects uniform metrics across all six `Library.UI.Native` targets (macOS, Linux, Windows, iOS, Android, and Web) with zero overhead until enabled via `UITelemetry.start()` or `BTRC_TELEMETRY=1` (with `BTRC_TELEMETRY_OUT=<path>` to flush JSON on exit).

Gate every GUI CUJ run on these metrics:

- Main-thread hitches measured by the independent 5 ms background watchdog: `hitches_16ms`, `hitches_33ms`, `hitches_100ms`, `hitches_500ms`, and `max_hitch_ms`. Default hard failures: zero `hitches_33ms`, zero `hitches_100ms`, zero `hitches_500ms`, and symbolicated main-thread `hitch_samples` inspected whenever a stall over 100 ms appears during debugging.
- Frame pacing and low-end FPS: `present_p50_ms`, `present_p95_ms`, `present_p99_ms`, `present_max_ms`, `fps_avg`, `fps_1pct_low`, `fps_0_1pct_low`, and `dropped_vsyncs` computed against the live display refresh rate (`display_refresh_hz`, `vsync_budget_ms`).
- Input coalescing under load: `input_events_received` and `coalesce_ratio`, proving high-rate input streams coalesce cleanly into display frames without stalling the UI thread.
- GPU health and VRAM: drawable acquire wait (`next_drawable_wait_p95_ms`, `next_drawable_wait_max_ms`, `drawable_retries`), GPU execution time (`gpu_exec_p95_ms`, `gpu_exec_max_ms`), `gpu_errors` (must be `0`), and `gpu_allocated_mb`.
- OS memory and CPU pressure: `phys_footprint_mb` (plus `internal_mb` and `compressed_mb` where exposed), `cpu_user_ms`, and `cpu_sys_ms`.

## Live E2E CUJ driving (`bin/btrc-drive`)

Drive real compiled app binaries through `bin/btrc-drive` (`run`, `cmd`, `diff`, `mcp`) over `BTRC_DRIVER_SOCK` (Unix domain socket on POSIX, `tcp://127.0.0.1:<port>` on Windows or explicit TCP).

- Exercise core user journeys through live commands (`inspect`, `click`, `double_click`, `drag`, `key`, `resize_sweep`, `screenshot`, `telemetry`, `quit`) using selector or coordinate targets inside the app window.
- Test realistic input polling rates via `inputHz`: 60 Hz and 120 Hz trackpad gestures (`trackpad_scroll`, `trackpad_two_finger_swipe`, `trackpad_pinch`) and 1000 to 8000 Hz high-DPI mouse streams (`mouse_burst`, `drag`).
- Prove every visible interaction changes the rendered framebuffer and stays stable where expected using `screenshot` with `assert_visual_change` (`minChangedPct`) and `assert_no_jump` (`maxDiffPct`), plus `assert_view` for live view-tree state.
- Pair visual diffs with real backend, audio, and system assertions. Never ship or test against faked stubs, synthetic visualizer tones, or dishonest UI badges. Audio apps must verify actual PCM output and exact `0.0` silence when muted; system apps must assert real daemon, network, firewall, or storage state behind every UI indicator.

## Release gate

An application passes QA only when all four layers pass on the real compiled binary with exit code `0`, zero `UIWatchdog` trips, zero `gpu_errors`, zero 33 ms or longer hitches, passing `assert_visual_change` and `assert_no_jump` pixel checks, and saved JSON reports from `QASuite`, `UIMonkey`, and `btrc-drive`.
