<p align="center">
  <img src="docs/icon.png" width="110" alt="DualSenseMac App Icon" />
</p>

<h1 align="center">DualSenseMac</h1>

<p align="center">
  <strong>Native macOS app for PS5 DualSense, DualSense Edge &amp; DualShock 4</strong><br/>
  Full Mac control · Custom Adaptive Triggers · Audio-to-Haptics (no BlackHole) · Wine / Whisky / CrossOver support
</p>

<p align="center">
  <a href="https://github.com/samuelsluiter-cyber/DualSenseMac/releases/latest"><img src="https://img.shields.io/github/v/release/samuelsluiter-cyber/DualSenseMac?label=Download&color=0969da" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-black?logo=apple" alt="macOS 15+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/Dependencies-Zero-2ea043" alt="Zero Dependencies" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue" alt="MIT License" /></a>
  <a href="https://github.com/sponsors/samuelsluiter-cyber"><img src="https://img.shields.io/badge/Sponsor-%E2%9D%A4-ea4aaa?logo=githubsponsors&logoColor=white" alt="Sponsor on GitHub" /></a>
</p>

<p align="center">
  <strong>English</strong> · <a href="README.de.md">Deutsch</a>
</p>

<p align="center">
  <img src="docs/app-screenshot.png" width="840" alt="DualSenseMac Native macOS Interface" />
</p>

---

## Why DualSenseMac?

macOS supports PlayStation controllers at a basic level, but leaves the best hardware features unused — no custom Adaptive Triggers, no Audio-to-Haptics, no desktop control, and flaky controller handling in Wine / CrossOver / Whisky games.

**DualSenseMac** is a lightweight, zero-dependency **Swift 6 / SwiftUI** menu-bar app built natively for Apple Silicon & macOS 15+ that unlocks the full hardware over **USB-C or Bluetooth** (backed by 83 unit tests covering HID reports, CRC-32, DSP, localization, and UDP protocol parsing).

---

## Key Features

### Adaptive Triggers, Haptics & Mac Gaming (Wine / Whisky / CrossOver)
- **9 Custom Adaptive Trigger Modes (independent L2 & R2)** with live 10-zone preview & pressure meters:
  *Resistance (Feedback)*, *Progressive (Gas/Brake)*, *Weapon Trigger Wall*, *Automatic/Vibration*, *Bow (Tension + Snap)*, *Machine Gun*, *Gallop*, *Hard Stop (Rigid)*, and *10-Zone Freeform Curve*.
- **Live Audio-to-Haptics over USB-C (Channels 3 & 4) — No BlackHole Required:**
  Uses Apple's native CoreAudio Process Tap (`AudioHardwareCreateProcessTap`) to tap a specific game / Wine process or full system audio, run real-time DSP (low/high-pass, ~68 Hz bass boost, noise gate, stereo split, soft limiter, 44.1/48/96 kHz → 48 kHz resampling), and drive the DualSense voice-coil actuators live.
- **11 Custom Haptic Feedback Patterns** (Enter double-pulse, Tab, mode switch, voice start/stop, radial snap, screen edge, low battery) with global intensity scaling (30–150 %).
- **Built for Wine / Whisky / CrossOver:**
  - Non-Exclusive HID (`kIOHIDOptionsTypeNone`) so games never lose controller input.
  - Wine Keep-Alive (5 Hz / 15 Hz), native passthrough, and automatic `.exe` game detection for profile switching.
  - **DSX / DualSenseY UDP Bridge (Port 6969):** Windows DualSense mods control your Mac's Adaptive Triggers & Lightbar over `127.0.0.1:6969`, with 1-click `DualSenseX_PortNumber.txt` setup for detected Whisky/CrossOver bottles.

### Full Mac Control from the Couch
- **120 Hz Adaptive Desktop Control:** Smooth stick cursor, trackpad-like analog L2/R2 pressure scrolling (`L2 + R2` = Enter, `L1 + R1` = Tab), touchpad pointer/scroll, and on-screen keyboard.
- **Customizable 8-Slot Radial Menu (`R3`):** Hold or tap `R3` to trigger apps, shortcuts, or macros with right-stick aiming and haptic snaps.
- **Per-App Profiles & Live Macro Recorder:** Automatic foreground-app switching (with presets for Spotify, VLC, IINA, or any installed app) plus live keyboard/shortcut macro recording.
- **Local Voice Dictation & Voice Commands (`whisper.cpp`):** Hold the DualSense Mute button or `L3` for 100 % offline speech-to-text (including fast `whisper-server` mode) — zero cloud, zero Apple Dictation.
- **Automatic Game Mode & Quick Menu:** Detects native Mac games, Steam, and Wine/CrossOver automatically; press `PS` to jump between your game and desktop with mouse control.
- **Multi-Language UI (English, Deutsch, Français):** Automatically matches your macOS language (defaulting to English) and lets you switch live at any time via the toolbar globe menu, menu bar, or *General → Language*. Built-in voice commands also work in English, German, and French.
- **Power-Aware & Unobtrusive:** Lives cleanly in the menu bar (`LSUIElement`), scales down from 120 Hz to 0.5 Hz when idle.

---

## Download & Install

### Option 1: Homebrew (Recommended)

```zsh
brew install --cask samuelsluiter-cyber/tap/dualsensemac
```

### Option 2: Direct Download

1. Download the latest **`DualSenseMac-2.1.0-macOS-arm64.zip`** from [**GitHub Releases**](https://github.com/samuelsluiter-cyber/DualSenseMac/releases/latest).
2. Unzip and move **`DualSenseMac.app`** to `/Applications` or `~/Applications`.
3. Because the release build is ad-hoc signed (no paid Apple Developer ID yet), clear the macOS quarantine flag once if Gatekeeper warns:
   ```zsh
   xattr -cr /Applications/DualSenseMac.app   # or ~/Applications/DualSenseMac.app
   ```
4. For Mac desktop control, grant Accessibility permission once under *System Settings → Privacy & Security → Accessibility → DualSenseMac*.
5. *(Optional)* For Audio-to-Haptics, connect your DualSense via **USB-C** and allow System Audio Recording when prompted.
6. *(Optional)* For offline voice dictation, install `whisper.cpp`: `brew install whisper-cpp`.

---

## Build from Source

Requires **macOS 15+** and **Swift 6** (Xcode 16+ or Command Line Tools). Zero external Swift packages needed.

```zsh
git clone https://github.com/samuelsluiter-cyber/DualSenseMac.git
cd DualSenseMac
./scripts/build-app.sh
```

This runs all **83 unit tests** (`swift test`), compiles the Release binary, generates the app icon, signs the bundle, and installs to `~/Applications/DualSenseMac.app`.

---

## Default Controller Layout (Summary)

Hold **`L1`** for the secondary layer. Every button, app profile, and radial slot is customizable inside the app — see [README.de.md](README.de.md) for the complete reference table.

| Input | Press | L1 + Input |
|---|---|---|
| **Left / Right Stick** | Mouse / Scroll | — / Volume |
| **Touchpad** | 1-finger Mouse · 2-finger Scroll | Right-click |
| **✕ / ○ / □ / △** | Left-click / Back (`⌘←`) / Right-click / On-screen Keyboard | Return / Close Tab (`⌘W`) / New Tab (`⌘T`) / Reload (`⌘R`) |
| **L1 / R1** | Previous / Next Tab (`⌃⇧⇥` / `⌃⇥`) | Layer / Tab (`⇥`) |
| **L2 / R2** | Analog Scroll Up / Down (both = Enter) | Zoom − / + |
| **R3** | 8-Slot Radial Menu (Hold = Middle-click) | Play / Pause |
| **Mute / L3** | Local Whisper Voice Dictation (Push-to-Talk or Toggle) | Play / Pause · Mute Audio |
| **Create + Options** | Toggle Game Mode ⇄ Desktop Mode (always active) | — |

---

## Support

DualSenseMac is free and open source. If it makes your Mac or gaming setup better, consider supporting future development (and funding an Apple Developer ID for notarized builds) via [**GitHub Sponsors**](https://github.com/sponsors/samuelsluiter-cyber).

---

## License & Disclaimer

MIT License — see [LICENSE](LICENSE). Built by [Samuel Sluiter](https://samuelsluiter-cyber.github.io/) ([`@samuelsluiter-cyber`](https://github.com/samuelsluiter-cyber)).

*DualSense, DualShock, and PlayStation are trademarks of Sony Interactive Entertainment Inc. Mac and macOS are trademarks of Apple Inc. DualSenseMac is an independent, unofficial open-source project and is not affiliated with or endorsed by Sony or Apple.*
