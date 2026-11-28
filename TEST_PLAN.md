# DisplayProfiles – QA (static review + test plan)
Status: compiles with Swift 6.4 / Xcode 27 (universal arm64 + x86_64). `--self-check` passes on a
MacBook with two Dell monitors (U2720Q rotated, U2725QE). Applying a profile on real hardware still
needs the manual run below.

## Static findings (all handled)
Fixed: 1, 2, 3 (before the first build), 5 (pixel size stored, HiDPI preferred), 8 (attempt signature
stops re-apply loops). 4: identical monitors are told apart by display UUID. 6, 7: kept as designed.

1. [Likely compile error] App.swift: `$app.store.autoApply` – `store` is a `let`, so no ReferenceWritableKeyPath through the ObservedObject wrapper. Use Binding(get:set:) or make store `@Published var`/ expose autoApply on AppController.
2. [High, functional] AppController does not republish ProfileStore changes (nested ObservableObject). Menu won't refresh after save/delete/apply (profiles list, "Active", checkmark). Fix: forward store.objectWillChange to AppController.objectWillChange (Combine sink).
3. [Medium] DisplayManager.apply: `profile.displays[0]` crashes if displays empty; on CGCompleteDisplayConfiguration failure, CGCancelDisplayConfiguration is invalid (config already consumed) – remove.
4. [Medium] Identical monitors with serial 0: key suffix depends on sorted display ID order, may swap between reconnects -> wrong arrangement. 
5. [Medium] Modes matched by points width/height/refresh only; HiDPI vs low-res duplicates ambiguous; apply ignores profile-less mode mismatch silently.
6. [Low] saveCurrent silently overwrites profile with same display set (and renames). Confirm UX.
7. [Low] Profiles saved while mirroring: mirrored display bounds equal; verify capture/restore.
8. [Low] `applying` guard is a fixed 3s timer; reconfig after that re-triggers autoMatch (loop risk if apply never reaches exact match, e.g. mode not found -> currentMatches false -> apply again on every change). 

## Manual test plan (real Mac, macOS 13+)
A. Build: `swift build`, `./build_app.sh`, `open DisplayProfiles.app` (fix errors -> Engineer).
B. Menu: icon changes display/display.2 with monitor count; counts correct; empty state; no-match warning; Quit ⌘Q.
C. Save: save with 1 external; save with 2; same set overwrites; empty name ignored; Hebrew text in dialog.
D. Auto-match: unplug/replug monitor -> profile applied within ~2s, notification once, no flicker loop; sleep/wake; lid close/open; different port/dock same monitor; two identical monitors swapped.
E. No-match: unknown monitor -> notification, no changes.
F. Manual switch: click profile applies; checkmark updates; Apply automatically off -> nothing auto.
G. Editor: drag + snap edges, overlap, negative coords, main display change (menu bar moves), resolution/refresh picker, mirror toggle, disconnected display disabled, Apply now, delete via right-click/swipe.
H. Persistence: ~/Library/Application Support/DisplayProfiles/profiles.json valid after quit/relaunch; corrupt JSON doesn't crash.
I. Launch at login: toggle, System Settings > Login Items, reboot.
J. i18n: `defaults write com.local.DisplayProfiles lang he|en`; RTL layout, canvas stays LTR, no truncation.
K. Notifications permission denied path; `swift run` (no bundle) doesn't crash.
Known gaps: rotation, global hotkey.
