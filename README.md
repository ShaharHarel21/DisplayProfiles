<p align="center">
  <img src="brand/symbol-green.svg" width="128" height="128" alt="DisplayProfiles logo">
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
  <img src="docs/readme/menu.jpg" alt="The DisplayProfiles menu in the menu bar, with the Profiles submenu open: home-office middle laptop and home-office stand" width="100%">
</p>

<p align="center"><a href="https://shaharharel21.github.io/DisplayProfiles/">Watch it work on the website</a></p>

## Why

Every time you move a Mac to another desk, macOS guesses where your monitors are, and you drag them back by
hand in System Settings. DisplayProfiles remembers each desk, so the screen on your left stays on your left.

## Features

| | |
|---|---|
| **Profiles per desk** | Save the current layout as Office, Home, Travel, and keep several for the same displays. |
| **Applies on its own** | About 2 seconds after the same displays connect, the matching profile is applied. You can also pick a profile from the menu at any time. |
| **Everything a layout holds** | Each display's position, resolution (HiDPI kept), refresh rate, rotation, which display is main, and mirroring. |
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

1. Connect your displays and arrange them in **System Settings → Displays**.
2. Menu bar icon → **Save current layout as profile…**, and name it after the desk.
   A profile needs two or more connected displays: with only the MacBook's own screen (or the lid closed on a
   single monitor), saving and **New profile** are greyed out with "Connect a second display to save".
3. Next time those displays connect, the profile applies by itself. Or pick it under **Profiles** in the menu.
   Only profiles for the displays connected now can be picked; the rest are greyed out. With the MacBook lid
   closed the built-in display counts as disconnected, so profiles saved with the lid open are greyed out until
   you open it.
4. After you apply a profile yourself (from the menu, or **Apply changes** / **Save** in the profiles window), a
   small **Keep this layout?** panel appears at the top right of the display that has the menu bar, with a
   15-second countdown. **Keep** (Return) leaves the new layout; **Revert** (Esc), or letting the time run out,
   puts the previous layout back, rotation included, and says so in a notification. If a display is plugged in
   or unplugged while the panel is up, it closes without reverting and says "Displays changed, keeping this
   layout". A profile that applies by itself when displays connect never asks. Turn the panel off with **Ask to
   keep new layouts** in the menu.

### Edit a profile

Menu bar icon → **Edit profiles…** opens the profiles window. **New profile** adds one from the current layout.

<p align="center">
  <img src="docs/readme/editor.jpg" alt="The profiles window: two Dell monitors and the MacBook's built-in display drawn to scale, with the selected display's position, resolution and mirroring" width="100%">
</p>

- **Drag** a display to move it. It slides along the other displays' edges, as in System Settings.
- **Position** shows X and Y from the main display's top-left. Type a value, use the steppers, or press the
  arrow keys: 1 point at a time (10 with ⇧), along the edge the display shares.
- **Guide lines** shows the layout on the real screens while you edit. A green line crosses the middle display
  and the displays beside it, and turns down (or up) into a display below or above it, such as a MacBook under
  a monitor. Every change moves the screens and the line at once. Where the line runs straight across a bezel,
  those screens line up. **Save** stores the profile and applies it (when its displays are connected); turning
  the line off or closing the window without saving puts the screens back.
- While the profiles window is open, nothing is applied automatically: **Apply changes** applies the profile
  (only when its displays are the ones connected).
- Pick the **main display**, the **resolution** and **mirroring** per display.

<p align="center">
  <img src="docs/readme/guide.jpg" alt="Guide lines on: a green line runs across the screen at the height of the middle display's edge, and a green frame marks the selected screen" width="100%">
</p>

### A shortcut per profile

In the profiles window, click **Shortcut**, press a key combo, and Save. From then on that combo applies the profile
from any app, like picking it in the menu, and the menu shows it on the profile's row. Nothing is assigned by default.

- A combo needs ⌘, ⌥ or ⌃ (⇧ is optional). Esc cancels recording; the ✕ button clears the shortcut.
- If another profile has the combo, it is refused. Plain ⌘ shortcuts every app uses (⌘C, ⌘V, ⌘X, ⌘Z, ⌘A, ⌘S, ⌘Q, ⌘W, ⌘Tab, ⌘Space) are refused too; try ⌃⌥ or ⌃⌥⌘ instead. If macOS (screenshots…)
  already uses it, the editor warns you.
- It applies only when that profile's displays are the ones connected now, the same rule as the menu. Otherwise a
  notification says the displays aren't connected.
- **Keep this layout?** follows a shortcut apply like any manual one. The panel never takes keyboard focus, so a key you type in another
  app can't answer it; click it first to use Return and Esc.
- Shortcuts are registered with the system's hotkey API, so no Accessibility permission is needed.

### Keyboard shortcuts

Menu bar menu, while it is open:

| Keys | Action |
| --- | --- |
| ⌘1–⌘9 | Apply profile 1–9 (a profile with its own shortcut shows that instead) |
| ⌘S | Save current layout as profile… |
| ⌘E | Edit profiles… |
| ⌘Q | Quit |

Profiles window:

| Keys | Action |
| --- | --- |
| ⌘N | New profile |
| ⌘1–⌘9 | Select profile 1–9 |
| ⌘S or Return | Save (and apply, when its displays are connected) |
| ⌘↩ | Apply changes |
| ⌘G | Guide lines on or off |
| ⌘⌫ | Delete the profile (asks first) |
| ⌘W | Close the window |
| ⌘] / ⌘[ | Select the next / previous display |
| Arrow keys | Move the selected display 1 point; with ⇧, 10 points (stops short when another display is in the way). Works when the layout has focus: click a display first |

### Good to know

- **Check for updates…** in the menu asks GitHub for the latest release and offers the download when it is newer.
- Profiles live in `~/Library/Application Support/DisplayProfiles/profiles.json`.
- To override the language: `defaults write io.github.shaharharel21.DisplayProfiles lang he` (or `en`), then restart the app.
- Rotation (0°, 90°, 180°, 270°) is set per display in the profiles window, and applying a profile turns the
  screens to match on Intel Macs. On Apple silicon Macs the Rotation control is hidden for now, and applying
  a profile or reverting leaves each screen's orientation as it is. Any rotation already saved in a profile is
  kept, and editing or saving the profile does not clear it. macOS has no public call for rotation, so on
  Intel it goes through private macOS frameworks. If an Intel Mac refuses it, the profile still applies
  everything else and the notification says a screen couldn't be rotated. The guide lines don't turn screens,
  so on Intel they are off while a rotation in the editor isn't applied yet.
- Not supported: brightness control.

## Build from source

```bash
swift build                                # compile
swift test                                 # arrangement rules: no overlap, snapping, nudging
swift run DisplayProfiles --self-check     # print the current layout and check it reads back
./build_app.sh 1.3.0                       # universal DisplayProfiles.app + DisplayProfiles.dmg
```

The `.app` bundle is needed for notifications and launch at login. The icon is drawn by
`swift scripts/make-icon.swift` into `Resources/AppIcon.icns`. The website lives in [`docs/`](docs/), and the logo
files and their usage guide in [`brand/`](brand/GUIDELINES.md).

To release a version, add its notes as `release-notes/<version>.md` (e.g. `release-notes/1.7.0.md`) and merge to
main: GitHub Actions builds the universal `DisplayProfiles.dmg` and publishes it as the latest release `v<version>`.
Signing and notarization, including the secrets they need, are described in [`docs/RELEASING.md`](docs/RELEASING.md).

## License

[MIT](LICENSE) · Screenshots are of the app on macOS. Product names and logos are trademarks of their owners.
