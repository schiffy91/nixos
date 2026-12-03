# World of Warcraft

`settings.apps.gaming.wow` owns the client directory and addon selection.
The default directory follows
`settings.apps.gaming.battlenet.prefix`, which follows the administrator's configured
home. Existing defaults still select `_forever_` and every addon in `addons.lock.json`.
Changing the client directory does not select compatible releases automatically.

For example, a host can select a subset without changing the shared release lock:

```nix
{ config, lib, ... }: {
  settings.apps.gaming.battlenet.prefix = "/mnt/games/Battle.net/prefix";
  settings.apps.gaming.wow = {
    # Override directory separately if Battle.net installed WoW elsewhere.
    addons = lib.mkForce (with config.settings.apps.gaming.wow.addonPackages; [
      details questie
    ]);
  };
}
```

`addons.nix` exposes individual packages; `bundle.nix` combines their top-level addon
directories and rejects duplicate names. Extra packages can be appended through
`addons`; use `lib.mkForce []` to remove all managed addons while leaving manual
addons in place. The packages keep their release-archive hashes in one shared lock.
What this repository changes in an addon is data, in `addonOverrides.<name>`: `patches`
(applied in order), `files` (a path inside the archive and the file put there) and
`tocAppend` (lines added to a `.toc`). `overrides.nix` holds the three in use, for
ForeverFadeChat, ConsolePort and FlareUI; a host adds its own the same way:

```nix
settings.apps.gaming.wow.addonOverrides.questie.patches = [ ./questie-tracker.patch ];
```

`wow-addons-lock` refreshes that lock during `nixosctl upgrade`. Failed requests and
ambiguous assets abort without publishing a replacement lock. A successfully fetched
release page with no matching asset can still fall back to an earlier release.

`wow-addons-install` is a BTRC program using the stdlib filesystem helpers and
an advisory file lock. It runs as the administrator's user, at user-session startup
and every 15 minutes. This also handles a game installed after a system rebuild.
It does nothing until the configured client directory exists. Run the command
manually to reconcile immediately. WoW loads changed addon code on its next login
or UI reload.

`localAddonsDirectory` optionally names a directory of local `.zip` addon archives
(by default `~/Drive/media/Games/World of Warcraft/Spoken` when Drive is enabled,
pinned in Drive so every host keeps the archives downloaded). The installer extracts
changed archives safely with `bsdtar` into `Interface/.nixos-wow-local-cache`,
merges them with the Nix-managed addon bundle, and rejects duplicate addon names.
If that directory is not present yet, the installer keeps the Nix-managed addons
and picks up the local archives on a later run once Drive finishes syncing.

The installer owns only links targeting `../.nixos-wow-addons/<addon>` inside
`Interface/AddOns`. Manual directories, files, and unrelated links are preserved;
a manual addon with a selected name wins and produces a journal message. Updates
atomically switch the hidden bundle link. Removing an addon removes only its owned
link. A manual replacement relinquishes ownership.

The previous module's `/nix/store/*-wow-forever-addons` whole-directory link is
migrated to a writable directory. Its original link is retained under
`Interface/AddOns.backup-*/AddOns`; this backup does not pin the old store path
against garbage collection. Unrelated whole-directory symlinks are left untouched
and reported as conflicts. Disabling WoW stops reconciliation and leaves installed
files alone; use an empty addon selection before disabling to remove managed links.

The installer does not seed profiles or access the `WTF` directory. UI layout and
addon settings travel between machines through `settings/` instead. Run
`nixosctl apps wow settings-capture` with the game closed to copy the account's key bindings,
Edit Mode layout and the SavedVariables of every managed addon into
`settings/`, then commit. Character addon enablement, chat geometry, frame positions,
Edit Mode selection and character bindings travel with those settings.
`settingsExcluded` names addons to leave out; by default it excludes
`Details_DataStorage`. Macros and unmanaged addon SavedVariables are never
captured. `Config.wtf` stays per machine so each display keeps its own graphics. Captured files can contain character names; this repository is public.

`nixosctl apps wow` lists the module's commands with tab completion:
`addons-install`, `addons-refresh`, `settings-apply` and `settings-capture`.
`nixosctl upgrade` runs the addon refresh unless a host sets
`upgradeAddons = false`; it never captures settings.

`wow-settings apply` runs after the installer. When the `settings/` version in the
system differs from the one last applied and the game is closed, it writes the
files into every account, keeps each replaced file under
`WTF/.nixos-wow-settings-backup`, and records the version in
`WTF/.nixos-wow-settings`. In-game changes made after that stay until the next
captured version arrives, so capture before rebuilding to keep them.

The captured controller bindings use ConsolePort's native eight-slot gamepad
bars in the Forever client. Slots 1–8 are X, Y, B, A, D-pad left, right, up,
down. No modifier selects Gamepad Bar 1; LT selects Bar 2; RT selects Bar 3;
LT+RT selects Bar 4. The triggers must emulate Shift and Ctrl respectively.
The current layout reserves unmodified A for Jump; its trigger-modified slots
remain on Bars 2–4. LB uses Target Scan Enemy and RB cycles enemy targets.
Escape and Start use native Toggle Game Menu with no modifier, either trigger,
or both triggers. Their modified combinations must not be saved as `NONE` in
the binding cache or ConsolePort presets. Native Escape first closes a panel,
cancels an action, or clears a target before opening the menu.
`GamePadCursorAutoEnable=0` keeps native Escape from consuming the key to enter
or leave controller cursor mode. ConsolePort normally sets this when its mouse
handler is enabled; our crosshair-free setup disables that handler, so each
display profile supplies the preference explicitly instead.
R3 is bound to native Interact With Target. The FlareUI controller integration
temporarily routes it to selection when necessary. A corpse highlighted by
soft interaction has first priority, ahead of a living enemy behind it. With
no blocking hard target it uses native looting; otherwise the first press clears
the target and the next loots. A living enemy soft target otherwise has priority
and is selected and attacked in one press (Hunters also start
Auto Shot). A friendly is selected when needed, then the next press interacts.
An unobstructed NPC or object uses native interaction immediately. If an old
hard target would steal object interaction, the first press clears it and the
next interacts. During combat, friendly/object switches also clear a blocking
target first because unit identity is restricted. Trigger-modified R3 retains
native interaction, but talking and looting no longer require a trigger.
The shoulder and trigger
indicators are anchored around the cluster center so narrowing the bar does not
make them overlap.
Enemy and friendly soft targeting follow the camera while using a gamepad;
explicitly selected targets stay locked while soft candidates can change.
`SoftTargetMatchLocked=0` and `SoftTargetWithLocked=2` allow aiming at another
candidate without clearing the current target. Forced hard targeting remains off.
Friendly soft targets can receive healing spells before being explicitly selected.
The existing FlareUI integration supplies secure action buttons and a binding
driver, selected by the editable `displayLayout.softTargetKey` preference. The
R3 binding lives in the normal bindings cache; rebinding it in-game releases
the override. No personal macro or additional addon is required. This follows
the supported native-interaction/secure-selection approach demonstrated by
[InteractFix](https://github.com/Nicsilver/InteractFix), using soft units instead
of mouseover. Protected NPC/object interaction cannot be appended to the
selection macro, so some switches still require two presses of the same key.
These preferences are saved in ConsolePort and the shared profile CVars,
so switching display or input profiles retains the same targeting behavior.
ConsolePort's crosshair, centered-cursor tooltip and click override are disabled.
Native soft-target tooltips remain enabled for enemies, friends and interactables,
using the normal tooltip anchor. Questie tooltip additions and drop rates are
enabled; percentages require an item/NPC pair in its drop database and readable
unit data, so they are not available for every objective or restricted tooltip.
ConsolePort's keyboard observer tracks physical keys and edit-box character
input, dismissing its virtual keyboard until another controller button is used.
It always propagates input and ignores modifier-only presses, because LT/RT
emulate those keys. The Steam Deck preset no longer forces the keyboard to show.
The profiles also disable cursor centering and centered mouse-click emulation;
ground-targeted spells use the free cursor. Soft targeting and normal UI cursor
navigation remain available without a crosshair.
The FlareUI display profiles carry the trigger modifier and action-camera CVars
in editable SavedVariables. They apply when the profile loads. Without those
profiles, set the modifiers in ConsolePort or run:

```text
/console GamePadEnable 1
/console GamePadEmulateShift PADLTRIGGER
/console GamePadEmulateCtrl PADRTRIGGER
/console GamePadEmulateAlt none
```

Applying an older captured `bindings-cache.wtf` replaces controller bindings
made in game since. Capture again after in-game binding changes and before rebuilding.
The installed ConsolePort already provides `ConsolePortGamepadBar` buttons.

ForeverFadeChat hides chat controls and decoration while leaving messages on
their normal timed fade. Its packaged patch also reveals the controls while the
chat input has focus. MoveAny has been removed; its XP bar positioning, sizing,
and hover behavior no longer apply.
[LyraelRayne's Gamepad Slots layouts](https://github.com/LyraelRayne/ConsolePort_GamepadSlots#action-bar-presets-presets)
are a related four-modifier example, but that module uses a different slot
arrangement and is not needed for these native bindings.

Run the isolated contract checks without installing or updating real addons:

```sh
nix build --impure --no-link --expr 'let inputs = (builtins.getFlake "git+file:///etc/nixos").inputs; pkgs = import inputs.nixpkgs { system = builtins.currentSystem; }; in import /etc/nixos/tests/gaming/wow { inherit pkgs inputs; }'
```

## Display and input profiles

FlareUI 7.0 supplies the unit frames, chat, native damage-meter skin, minimap
skin and quest tracker. Questie retains its map database and pins with its tracker
disabled. BetterBags, AdvancedInterfaceOptions, ForeverFadeChat and Details are
installed but disabled in each character's AddOns.txt; MoveAny is no longer installed.
Auctionator is installed from a pinned CurseForge file and is not listed in any
character's AddOns.txt.

Open `/fui` and select a profile in its existing profile dropdown:

| Display | Keyboard and mouse | Controller | Logical canvas |
| --- | --- | --- | --- |
| Pro Display XDR, 6016×3384 | Desk / Keyboard | Desk / Controller | 2133×1200 |
| 77-inch TV, 3840×2160, 7–8 feet away | TV / Keyboard | TV / Controller | 1600×900 |
| Steam Deck OLED, 1280×800 | Handheld / Keyboard | Handheld / Controller | 1280×800 |

Player and target frames use a bottom offset of 245 on Handheld, versus 365 on
Desk. Both sit about 30% of the canvas height above the bottom; using 365 on
Handheld placed them too high relative to the character. Attached buffs, pet,
target-of-target and target cast bar follow their parent frames.

Accept the reload prompt after switching. The small DisplayLayout integration
inside the packaged FlareUI coordinates its global UI scale and ConsolePort_Bar
with the selected profile. ConsolePort's input and bindings remain installed in
both modes. A physical display-size change picks the display profile while
preserving the current input mode (height ≤1000: Handheld; height ≥2800: Desk;
otherwise TV). It defers changes during combat and Edit Mode. The last observed
resolution is saved, so manual selections survive UI reloads and game restarts
at the same resolution. A display change while the game is closed is detected
on login. Fresh Default profiles select their initial display automatically;
existing profiles retain their choice when no previous resolution was saved.

The profile's `displayLayout` table is normal saved data: scale, input, chat
geometry and the shared gameplay CVars. The integration contains no generated
frame positions. Edit Mode saves FlareUI frame positions inside the selected
FlareUI profile; exiting Edit Mode also records chat geometry for that profile.
Native Edit Mode has a five-account-layout limit, so it is not the six-profile
selector. Its three existing layout names are retained with consistent native
anchors; the FlareUI profiles include positions for each of those names.
The integration never calls C_EditMode.SaveLayouts or selects native layouts.

Chat and the meter share a bottom-left area; use the Meter tab when needed.
Actions stay bottom-center. The controller menu sits at the bottom edge and
uses tightly spaced icons. The XP progress track matches the actual icon-row
width, excluding ConsolePort's container end-cap allowance. The visible
watch-bar strip sits between the menu and LT/RT, splitting the remaining space equally into
two gaps. The integration measures ConsolePort's visible bar textures (including
a second reputation bar) and trigger buttons at their effective scales. The menu
icons target 28 units with a 44-unit height ceiling, alongside an 8-unit XP
strip. These sizes compensate for ConsolePort local scales. The controller
cluster moves upward if another watch bar needs clearance, keeping the menu
readable. The menu backdrop and watch-container gradients are hidden. XP retains a
subtle empty track; its rested overlay follows the main fill height.
ConsolePort fades watch bars and hides main-button input icons through its
normal saved settings. Player and target sit higher;
target-of-target and the pet anchor directly below their parent unit frames.
Dragging either child in Edit Mode replaces its relative anchor with the normal
saved screen position.

The square, north-up minimap uses native Edit Mode at 90% (234 units) and sits
bottom-right with the matching-width quest tracker above it. Quest text wraps.
Default tooltips anchor just left of the minimap and grow upward and left;
their gap is editable in `displayLayout.tooltip`. Focus sits above the central
cast/resource/totem stack at bottom offset 510, leaving the lower center for debuffs;
boss frames sit to the left of the map/quest column. Party and raid frames share the upper-left area. Raid
frames use columns to leave room above the player frame on the handheld.
Buffs anchor above the player health frame, bottom-left, filling right and
wrapping upward (eight icons per row, two rows). Debuffs sit at bottom offset 232,
above ConsolePort's center pet ring, and wrap upward in rows of six. This narrow
column clears both unit frames and the player's buffs on Handheld. Their actual
visible group remains centered as icons arrive or leave.
The packaged FlareUI layout patch adds the center option and relative anchors;
Blizzard's secure aura layout still owns aura contents and resizing. The
debuff block is centered as a whole; a partially filled wrapped row remains
left-aligned inside that block.

Forever's per-character addon APIs take a GUID, not UnitName's first name.
DisplayLayout uses UnitGUID when enabling/disabling ConsolePort_Bar. Prepared
profiles also mark FlareUI's initial visual-style setup complete, because that
setup otherwise clears supplied unit-frame positions on first login.
Temporary warnings and tooltips may use central or side space. Main tanks are
represented in the raid grid rather than a duplicate tank stack.

The geometry envelopes and profile-switch logic have automated checks; final
font/art sizing and secure-frame behavior still require an in-game review, which
the frames have not had since FlareUI 7.0
([issue 7](https://github.com/schiffy91/nixos/issues/7)).

The display profiles share Friz Quadrata: body text 13, headings 15, and
secondary values 11–12. Minimap fonts compensate for its native 90% scale.
Player and target frames are 180 × 54 with 70-unit portrait rings. FlareUI 7.0
sizes a FlareUI Style ring from its frame's height and ignores the saved
`ringSize`, so the captured controller profiles set its Portrait Scale to the
values that give those diameters. The level
badge uses `unitframes.levelScale = 0.78` and `unitframes.levelFont` at 12,
independent of portrait artwork scaling. The packaged ring patch preserves the
original behavior for profiles without these settings. Desk, TV and handheld
keep their existing readability scales; keyboard/controller variants share
component proportions and differ in controls.
