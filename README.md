# PimPid (พิมพ์ผิด)

<img src="Resources/AppIcon.png" width="128" align="right" alt="PimPid icon">

[![Support me on Ko-fi](https://img.shields.io/badge/Ko--fi-Support%20me-6F4E37?logo=ko-fi&logoColor=white)](https://ko-fi.com/ptmpn)

A macOS menubar app that fixes text typed in the wrong keyboard layout: **Thai (Kedmanee) ⇄ English (US)**.

```
หียำพ   →  super
l;ylfu  →  สวัสดี
```

## Features

| | |
|---|---|
| **Right-click** | Select text → right-click → **Services → Convert Thai/English Layout**. Also *Copy as Thai/English Layout* (read-only text) and *Revert PimPid Correction*. |
| **Hotkey** | **⌃⌥Space** converts the current selection in any app (even ones without Services). |
| **Auto-correct** | When you finish a word (Space / Return / Tab), or **pause typing for ~0.7 s** (Thai has no spaces), a word of 3+ characters that is not a real word in the layout you typed in, but *is* one in the other layout, is replaced and your keyboard layout switches. |
| **Revert** | Press **Backspace** right after a correction to undo it. Later: **⌃⌥Z** or menubar → *Revert last correction*. Works even after typing a few more characters. The word is then never auto-corrected again. |
| **Menubar** | Pause auto-correct, set minimum word length (3–6), exclude apps, launch at login. |

English words are checked with the macOS spell checker, Thai words with the macOS Dictionary.

Menubar icon: blue = on · yellow = paused · red = permission missing · green = just corrected.

## Requirements

- macOS 13 or later (Apple Silicon or Intel)
- A Thai keyboard (System Settings → Keyboard → Input Sources → add *Thai*)
- Thai enabled in the Dictionary app: open **Dictionary.app → Settings** and tick **Thai**
  (needed to recognise Thai words; the menu shows a warning if it is off)

## Install

### Option A: download the release

1. Download `PimPid-0.1-beta.zip` from the [Releases](../../releases) page and unzip it.
2. Move **PimPid.app** to `/Applications`.
3. The app is not notarized, so macOS blocks the first launch. Clear the quarantine flag once:
   ```bash
   xattr -dr com.apple.quarantine /Applications/PimPid.app
   ```
   (or right-click the app → **Open** → **Open**).
4. Open PimPid. A menubar icon appears (no Dock icon).
5. Grant permissions. PimPid shows a window with a button for each; or go to **System Settings → Privacy & Security** yourself and add PimPid to both:
   - **Accessibility**
   - **Input Monitoring**

   The icon turns from red to blue once both are granted. No restart needed.

### Option B: build from source

Needs Xcode or the Command Line Tools (`xcode-select --install`).

```bash
git clone <this repo> && cd pimpid
./build.sh --install        # builds, copies to /Applications and launches
```

Then grant the two permissions as above (use **+** in each list and pick PimPid from `/Applications`).

Every rebuild changes the ad-hoc signature, so macOS may ask you to re-grant the permissions.

## Right-click menu

macOS only allows apps to add items under the **Services** submenu of the right-click menu. To make
them faster, open **System Settings → Keyboard → Keyboard Shortcuts → Services → Text** and assign
shortcuts to *Convert Thai/English Layout* and *Revert PimPid Correction*. Some apps (many Electron apps)
do not show Services at all; use ⌃⌥Space and ⌃⌥Z there.

## Tips

- Terminal, iTerm, Xcode, VS Code and JetBrains IDEs are excluded from auto-correct by default.
  Use the menubar item *Don't auto-correct in …* to exclude other apps.
- Wrongly corrected a word? Revert it once and it is remembered. Open **Manage ignored words…** in the menu to view, add or remove them.
- Password fields are never seen by the app (macOS blocks key listening there).

## Troubleshooting

- **Icon stays red**: PimPid is missing Accessibility or Input Monitoring. Remove it from both lists, add it again, and wait a few seconds.
- **Nothing is corrected**: check the icon is blue, auto-correct is on, and Thai is enabled in Dictionary.app.
- **Debug log**: `touch ~/.pimpid-debug`, then reproduce; see `~/Library/Logs/PimPid.log`. Delete `~/.pimpid-debug` to turn it off.

## Development

```bash
./build.sh                 # build build/PimPid.app
./build.sh --install       # build, install to /Applications, launch
./release.sh               # universal build → release/PimPid-<version>.zip (+ sha256)
build/PimPid.app/Contents/MacOS/PimPid --selftest        # conversion + detection tests
build/PimPid.app/Contents/MacOS/PimPid --convert "l;ylfu"
swift Tools/make_icon.swift Resources/AppIcon.png        # regenerate the icon
```

Layout: `Sources/LayoutMap.swift` (Kedmanee ⇄ QWERTY tables), `Detector.swift` (is this a real word?),
`Keyboard.swift` (event tap, typing, revert), `main.swift` (menubar, Services).

## Support

PimPid is free and open source. If it saves you from retyping, you can support its development on [Ko-fi](https://ko-fi.com/ptmpn). Thank you!
