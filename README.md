# DisplayProfiles

A menu bar app for macOS that saves how your external displays are arranged as profiles, and puts
them back when you plug the same displays in again.

אפליקציית menu bar ל-macOS ששומרת סידורי מסכים כפרופילים ומחזירה אותם כשמחברים שוב את אותם מסכים.

Website: https://shaharharel21.github.io/DisplayProfiles/

## Install

1. Download [DisplayProfiles.zip](https://github.com/ShaharHarel21/DisplayProfiles/releases/latest/download/DisplayProfiles.zip)
   (or pick a version on [Releases](https://github.com/ShaharHarel21/DisplayProfiles/releases)) and unzip it.
2. Move `DisplayProfiles.app` to `/Applications` and open it.
3. The app is not notarized, so macOS blocks the first launch. Open **System Settings → Privacy & Security**
   and click **Open Anyway**, or run:

       xattr -dr com.apple.quarantine /Applications/DisplayProfiles.app

Requires macOS 13 or later, on Apple silicon or Intel.

## Use

1. Connect your displays and arrange them in System Settings → Displays.
2. Menu bar icon → **Save current layout as profile…** and name it after the desk (Office, Home).
3. Next time the same set of displays is connected, the profile is applied about 2 seconds later.
   Turn **Apply automatically** off to switch only by clicking a profile in the menu.

**Edit profiles…** opens an editor: drag displays, pick the main display, resolution and mirroring.

A profile saves each display's position, resolution (with its HiDPI pixel size), refresh rate,
which display is main, and mirroring. Profiles live in
`~/Library/Application Support/DisplayProfiles/profiles.json`.

The language follows the system (English or Hebrew). Override it with
`defaults write io.github.shaharharel21.DisplayProfiles lang he` (or `en`) and restart the app.

## Build

    swift build                      # compile
    swift run DisplayProfiles --self-check   # print the current layout and check it reads back
    ./build_app.sh 1.0.1             # universal DisplayProfiles.app + DisplayProfiles.zip

The `.app` bundle is needed for notifications and launch at login.

## Not supported

Rotation (no public API), a global keyboard shortcut per profile, DDC brightness control.

## License

[MIT](LICENSE)
