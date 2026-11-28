# DisplayProfiles

אפליקציית menu-bar ל-macOS: שומרת סידורי מסכים כפרופילים ומחילה אוטומטית את הפרופיל המתאים כשמחברים/מנתקים מסכים.
Menu-bar app: save monitor layouts as profiles; auto-applies the matching one when displays change.

## Requirements
macOS 13+, Xcode or Command Line Tools (`xcode-select --install`).

## Build & run
    swift build            # compile check
    swift run              # quick run (no notifications / launch-at-login without a bundle)
    ./build_app.sh && open DisplayProfiles.app   # real .app bundle (needed for notifications, launch at login)

## Usage
Connect monitors, arrange them (System Settings or the in-app editor), then menu → "Save current layout as profile…".
Next time the same set of monitors is connected, the profile is applied automatically (2s debounce).
Profiles: ~/Library/Application Support/DisplayProfiles/profiles.json
Language: follows the system; override with `defaults write com.local.DisplayProfiles lang he|en` and restart.

## Status
UNTESTED on a Mac (written on Linux, no compiler). Please send any `swift build` errors back.
Not implemented: rotation (no public API), global hotkey, DDC/brightness.
