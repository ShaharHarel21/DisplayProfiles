<p align="center">
  <img src="docs/readme/icon.png" width="128" height="128" alt="DisplayProfiles icon">
</p>

<h1 align="center">DisplayProfiles</h1>

<p align="center">
  <b>Save how your monitors are arranged at each desk.<br>Plug in again, and every screen goes back in place.</b>
</p>

<p align="center" dir="rtl">
  אפליקציית menu bar ל-macOS ששומרת סידורי מסכים כפרופילים ומחזירה אותם כשמחברים שוב את אותם מסכים.
</p>

<p align="center">
  <a href="https://github.com/ShaharHarel21/DisplayProfiles/releases/latest"><img src="https://img.shields.io/github/v/release/ShaharHarel21/DisplayProfiles?color=1f6b3a&label=release" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-1f6b3a?logo=apple&logoColor=white" alt="macOS 13 or later">
  <img src="https://img.shields.io/badge/Apple%20silicon%20%26%20Intel-universal-1f6b3a" alt="Apple silicon and Intel">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/ShaharHarel21/DisplayProfiles?color=1f6b3a" alt="MIT license"></a>
</p>

<p align="center">
  <a href="https://github.com/ShaharHarel21/DisplayProfiles/releases/latest/download/DisplayProfiles.dmg"><b>Download for Mac</b></a>
  &nbsp;·&nbsp;
  <a href="https://shaharharel21.github.io/DisplayProfiles/">Website</a>
  &nbsp;·&nbsp;
  <a href="https://github.com/ShaharHarel21/DisplayProfiles/releases">Release notes</a>
</p>

<p align="center">
  <img src="docs/readme/hero.jpg" alt="An Office profile with two 27-inch monitors above a MacBook, picked from the DisplayProfiles menu" width="100%">
</p>

## Why

Every time you move a Mac to another desk, macOS guesses where your monitors are, and you drag them back by
hand in System Settings. DisplayProfiles remembers each desk, so the screen on your left stays on your left.

<p align="center">
  <img src="docs/readme/before-after.jpg" alt="Displays scattered without a profile, and lined up with the Office profile" width="100%">
</p>

## Features

| | |
|---|---|
| **Profiles per desk** | Save the current layout as Office, Home, Travel, and keep several for the same displays. |
| **Applies on its own** | About 2 seconds after the same displays connect, the matching profile is applied. Turn **Apply automatically** off to switch only from the menu. |
| **Everything a layout holds** | Each display's position, resolution (HiDPI kept), refresh rate, which display is main, and mirroring. |
| **An editor like System Settings** | Drag displays: they never overlap, always touch another, and edges line up when close. |
| **Exact placement** | Type X and Y, use the 1 pt steppers, or nudge with the arrow keys along the shared edge. |
| **Guide lines on the real screens** | One green line through the middle display and its neighbours, live while you edit, until it runs straight across every bezel. |
| **English and Hebrew** | Follows the system language. |

## Install

1. Download **[DisplayProfiles.dmg](https://github.com/ShaharHarel21/DisplayProfiles/releases/latest/download/DisplayProfiles.dmg)** and open it.
2. Drag **DisplayProfiles** onto the **Applications** folder beside it, then eject the disk image.
3. The app is not notarized, so macOS blocks the first launch. Open **System Settings → Privacy & Security**
   and click **Open Anyway**, or run:

   ```bash
   xattr -dr com.apple.quarantine /Applications/DisplayProfiles.app
   ```

Requires macOS 13 or later, on Apple silicon or Intel.

## Use

<p align="center">
  <img src="docs/readme/setup.jpg" alt="Three steps: arrange displays in System Settings, save the layout as a profile, plug in and the profile applies" width="100%">
</p>

1. Connect your displays and arrange them in **System Settings → Displays**.
2. Menu bar icon → **Save current layout as profile…**, and name it after the desk.
3. Next time those displays connect, the profile applies by itself. Or pick it under **Profiles** in the menu.

### Edit a profile

Menu bar icon → **Edit profiles…** opens the profiles window. **New profile** adds one from the current layout.

- **Drag** a display to move it. It slides along the other displays' edges, as in System Settings.
- **Position** shows X and Y from the main display's top-left. Type a value, use the steppers, or press the
  arrow keys: 1 point at a time, along the edge the display shares.
- **Guide lines** shows the layout on the real screens while you edit. A green line crosses the middle display
  and the displays beside it, and turns down (or up) into a display below or above it, such as a MacBook under
  a monitor. Every change moves the screens and the line at once. Where the line runs straight across a bezel,
  those screens line up. **Save** stores the profile and applies it (when its displays are connected); turning
  the line off or closing the window without saving puts the screens back.
- While the profiles window is open, nothing is applied automatically: **Apply changes** applies the profile.
- Pick the **main display**, the **resolution** and **mirroring** per display.

### Good to know

- **Check for updates…** in the menu asks GitHub for the latest release and offers the download when it is newer.
- Profiles live in `~/Library/Application Support/DisplayProfiles/profiles.json`.
- To override the language: `defaults write io.github.shaharharel21.DisplayProfiles lang he` (or `en`), then restart the app.
- Not supported: rotation (macOS has no public API for it), a keyboard shortcut per profile, brightness control.

## Build from source

```bash
swift build                                # compile
swift test                                 # arrangement rules: no overlap, snapping, nudging
swift run DisplayProfiles --self-check     # print the current layout and check it reads back
./build_app.sh 1.2.0                       # universal DisplayProfiles.app + DisplayProfiles.dmg
```

The `.app` bundle is needed for notifications and launch at login. The icon is drawn by
`swift scripts/make-icon.swift` into `Resources/AppIcon.icns`. The website lives in [`docs/`](docs/), and the logo
files and their usage guide in [`brand/`](brand/GUIDELINES.md).

## License

[MIT](LICENSE) · Images above are illustrations from the [website](https://shaharharel21.github.io/DisplayProfiles/).
Product names and logos are trademarks of their owners.
