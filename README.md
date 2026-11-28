# DisplayProfiles

A menu bar app for macOS that saves how your external displays are arranged as profiles, and puts
them back when you plug the same displays in again.

אפליקציית menu bar ל-macOS ששומרת סידורי מסכים כפרופילים ומחזירה אותם כשמחברים שוב את אותם מסכים.

Website: https://shaharharel21.github.io/DisplayProfiles/

## Install

1. Download [DisplayProfiles.dmg](https://github.com/ShaharHarel21/DisplayProfiles/releases/latest/download/DisplayProfiles.dmg)
   (or pick a version on [Releases](https://github.com/ShaharHarel21/DisplayProfiles/releases)) and open it.
2. Drag **DisplayProfiles** onto the **Applications** folder beside it, then eject the disk image.
3. The app is not notarized, so macOS blocks the first launch. Open **System Settings → Privacy & Security**
   and click **Open Anyway**, or run:

       xattr -dr com.apple.quarantine /Applications/DisplayProfiles.app

Requires macOS 13 or later, on Apple silicon or Intel.

## Use

1. Connect your displays and arrange them in System Settings → Displays.
2. Menu bar icon → **Save current layout as profile…** and name it after the desk (Office, Home).
3. Next time the same set of displays is connected, the profile is applied about 2 seconds later.
   Turn **Apply automatically** off to switch only by clicking a profile in the menu.

**Edit profiles…** opens the profiles window. **New profile** adds one from the current layout; you can keep
several for the same displays (desk and presenting, say). Drag displays to arrange them as in System Settings:
they never overlap, always touch another display, and their edges line up when close. Pick the main display,
resolution and mirroring per display.

For exact placement, select a display and type its **Position** (X and Y from the main display's top-left),
use the steppers, or press the arrow keys: 1 point at a time, sliding along the edge it shares.
**Align with guide lines…** then checks it on the real screens: a green line runs across the middle of each
shared edge, and the arrow keys (Shift for 10 pt) nudge the display until the line runs straight across the bezel.

A profile saves each display's position, resolution (with its HiDPI pixel size), refresh rate,
which display is main, and mirroring. Profiles live in
`~/Library/Application Support/DisplayProfiles/profiles.json`.

The language follows the system (English or Hebrew). Override it with
`defaults write io.github.shaharharel21.DisplayProfiles lang he` (or `en`) and restart the app.

## Build

    swift build                      # compile
    swift test                       # arrangement rules (no overlap, snapping)
    swift run DisplayProfiles --self-check   # print the current layout and check it reads back
    ./build_app.sh 1.1.0             # universal DisplayProfiles.app + DisplayProfiles.dmg

The `.app` bundle is needed for notifications and launch at login. The icon is drawn by
`swift scripts/make-icon.swift` into `Resources/AppIcon.icns`.

## Not supported

Rotation (no public API), a global keyboard shortcut per profile, DDC brightness control.

## License

[MIT](LICENSE)
