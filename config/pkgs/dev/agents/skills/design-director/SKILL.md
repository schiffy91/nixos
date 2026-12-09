---
name: design-director
description: Use when reviewing, designing, or polishing UI and UX across native desktop apps (photo-editor, btrdaw, btrsmith, SVM, vpn, drive, semu). Runs a closed-loop adversarial critique (Live Filmstrip & Telemetry -> Blind User -> Ruthless Design Director -> UI/Toolkit Fix -> Repeat) until the app reaches Apple Pro Apps / Studio craft quality.
metadata:
  short-description: Closed-loop Design Director and Blind User UI/UX craft system
---

# Design Director

Never let the engineer who built a UI grade their own homework off a single static screenshot. A still frame hides dead hover states, cramped developer button soup, stiff dragging, flat hierarchy, missing shortcuts, and layout breaks on resize.

## Closed-Loop Operating Model

**HARD SAFETY RULE (Zero Global Desktop Input & Bounded Captures):**
NEVER use global OS mouse/keyboard injection (`CGEventPost`, `Quartz.CGEvent*`, `osascript` keystroke/click, `xdotool` on the live desktop, or `AXUIElementPerformAction` on desktop coordinates) to drive UI probes. Global HID injection can leak clicks and keystrokes into the user's browser or other open apps whenever focus changes. Every interaction probe, drag benchmark, shortcut test, and screenshot capture MUST run **100% in-process and window-isolated** inside the target app (dispatching events directly to the app's own views/controllers or `NSWindow`, and capturing only that app's own window via `GUI.capture()` or off-screen rendering) without ever moving the system cursor or stealing focus from other apps. Never run `lldb` under `withlock.sh gui-capture`, and wrap every `gui-capture` invocation in a 60 to 90 second timeout so a wedged capture never blocks the fleet.

Every UI review cycle runs four strictly separated stages with hard information walls:

1. **Live Interaction Capture & Objective Telemetry**
   Run the real native app window and capture multi-state filmstrips across actual user journeys: Idle, Hover, Mouse-Down, Mid-Drag, Post-Drag, Resized (`1280x800`, `1440x900`, `2560x1440`), Popovers/Menus, and Empty/Error states.
   Record objective metrics in `telemetry.json`:
   - Drag, scroll, and continuous 60-step live window-resize frame times (`p50_ms`, `p95_ms`, `max_ms`, and `view_rebuilds`; `p95 > 16.6 ms` or `view_rebuilds > 0` during resize is a defect).
   - Hit-test and dead-control audit proving every visible control visibly changes pixels and state, including unmistakable selection emphasis across active rows, tracks, clips, notes, and controls.
   - 2x Retina zoomed anti-aliasing check on custom-drawn curves, knobs, sliders, waveforms, and icons to catch jagged edges or aliased vector strokes.
   - Live audio integrity check for audio/music apps (for example, asserting exact `0.0` peak/RMS silence when all tracks are muted, with zero phantom voices or stuck buffers).
   - Pixel-diff proof that drags move smoothly and monotonically.
   - Content-to-chrome area ratio (target `>= 65%` primary canvas, not toolbars; workspace/appearance switchers live in Settings, not loose top-right toolbar dropdowns).
   - Automated scan flagging truncated labels (`...`), overlapping bounds, and cryptic programmer abbreviations (`DelT`, `3Spl`, `6Mut`, `SC:Off`, `Swg`, `Z-`).
   - Side-by-side crops stitched against real reference apps (Logic Pro, Lightroom, Apple Photos, UTM) at matching scale.

2. **Blind User Simulation (`blind-user` role)**
   - **Hard information wall:** NEVER reads UI source code. Sees only rendered screenshots, filmstrips, and real click/drag/key event results.
   - Executes 3 to 5 realistic end-to-end user goals (first-time zero-docs user, pro power user testing muscle-memory shortcuts and direct manipulation, stress user resizing and dragging rapidly).
   - Outputs a blunt **User Friction Log** listing every confusing label, dead click, stiff drag, missing hover/cursor cue, missing context menu, and layout glitch.

3. **Ruthless Design Director Review (`design-director` role)**
   - **Hard information wall:** NEVER edits code and holds independent **VETO power**.
   - Reads only the reference benchmarks, filmstrips, contact sheets, telemetry, and User Friction Log.
   - Calibrated honestly against ground truth (an app with cramped debug toolbars or clunky interaction is D or F; a serviceable but rough native app is C; calm, tactile Apple Pro App craft is A). Never inflate grades because the backend works.
   - Grades six axes (A to F):
     1. **Visual Hierarchy & Subtraction:** Primary canvas dominates (`>= 65%`), secondary controls tucked into inspectors/popovers/menus, zero rainbow button soup.
     2. **Typography, Icons & Alignment:** Clear type scale, tabular numerals for all meters/values/timecodes, crisp vector icons instead of crammed 3-letter text, strict 4/8 px grid, zero truncation.
     3. **Color, Contrast & Native OS Fit:** 3 to 4 quiet neutral surfaces, 1 px subtle hairlines, restrained accent reserved strictly for active state, native macOS/Linux ergonomics.
     4. **Direct Manipulation & Tactile Feel:** Hover and pressed feedback, contextual cursors (hand, resize edge, crosshair), smooth continuous drag on faders/knobs/sliders/clips/crop, double-click reset, Option-drag fine control, right-click menus.
     5. **Responsiveness & Stability:** `p95 < 16.6 ms` during drag/scroll, zero layout flicker or full-tree flash, clean adaptation across window sizes.
     6. **Blind-User Discoverability:** First-time user completes core workflows without guessing or reading docs.
   - Outputs **VETO** or **PASS** (`PASS` requires `>= A-` overall and zero `P0`/`P1` items) plus a tight **5 to 8 item Punch List** tagged `[P0 Unusable]` / `[P1 Amateur]` / `[P2 Polish]` AND `[App UI Fix]` vs `[btrc UI Toolkit Gap]`.

4. **UI & Toolkit Fix (`ui-craft-engineer` role)**
   - Fixes the Punch List by subtracting clutter and upgrading real interaction feel rather than bolting on more controls.
   - When a defect is tagged `[btrc UI Toolkit Gap]` (for example custom cursor shapes, smooth rotary knob drag, split-view dividers, native context menus, scroll inertia, or macOS vibrancy), fixes or records the gap at the `btrc` `Library.UI.Native` layer so every app improves together.
   - Rebuilds, re-captures Round N+1 filmstrips and telemetry, and submits back to the Blind User and Design Director.

## Convergence Rules

- Save each round's evidence and scorecard under `build/design-review/<app>/round-<N>/` (or the session scratch directory) so before/after improvement is strictly measurable.
- Stop when the Design Director awards **A- or higher** with zero `P0`/`P1` defects, or after 4 rounds escalate only genuine OS or product trade-offs to the owner.
- Whenever the owner gives live gut feedback on an app, encode every concrete critique into that app's `docs/DESIGN.md` so the loop never repeats the defect.
