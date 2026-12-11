<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Design/Logo/exports/brand/stash_lockup_dark.png">
    <source media="(prefers-color-scheme: light)" srcset="Design/Logo/exports/brand/stash_lockup_light.png">
    <img src="Design/Logo/exports/brand/stash_lockup_dark.png" alt="MacStash for macOS" width="460">
  </picture>
</p>

<p align="center">
  <strong>Tactile Hidden Controls &amp; Smart Corner Dials for macOS</strong><br/>
  <em>Zero-pixel hot corner gestures, multi-monitor hardware brightness, tactile audio routing, and Pomodoro focus timer.</em>
</p>

<p align="center">
  <a href="https://github.com/xt2201/macstash/releases/latest"><img src="https://img.shields.io/badge/release-v2.26.1-0A84FF?style=flat-square&logo=apple&logoColor=white" alt="Latest Release"></a>
  <img src="https://img.shields.io/badge/platform-macOS%2014.0%2B-5856D6?style=flat-square" alt="macOS 14.0+">
  <img src="https://img.shields.io/badge/arch-Universal%202%20(Apple%20Silicon%20%26%20Intel)-34C759?style=flat-square" alt="Universal 2 Architecture">
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue?style=flat-square" alt="MIT License"></a>
  <img src="https://img.shields.io/badge/updates-Sparkle%202-00D2FF?style=flat-square" alt="Sparkle 2 Auto-Update">
  <img src="https://img.shields.io/badge/telemetry-100%25%20offline-success?style=flat-square" alt="Zero Telemetry">
</p>

<p align="center">
  <a href="https://github.com/xt2201/macstash/releases/latest">
    <img src="https://img.shields.io/badge/Download-MacStash--v2.26.1.dmg-0A84FF?style=for-the-badge&logo=apple&logoColor=white" alt="Download MacStash DMG">
  </a>
</p>

<p align="center">
  <a href="#overview">Overview</a> &bull;
  <a href="#quadrant-architecture">Quadrant Architecture</a> &bull;
  <a href="#key-features">Key Features</a> &bull;
  <a href="#how-it-works">How It Works</a> &bull;
  <a href="#installation">Installation</a> &bull;
  <a href="#permissions--privacy">Privacy &amp; Permissions</a> &bull;
  <a href="#shortcuts">Shortcuts</a> &bull;
  <a href="#developer-guide">Developer Guide</a> &bull;
  <a href="#documentation">Documentation</a>
</p>

---

## Overview

**MacStash** is a lightweight, background utility for macOS that reinvents screen corners and borders as zero-pixel tactile interaction zones. Based on Fitts's Law, the physical corners of your display represent infinite target zones—meaning you can flick your mouse to any corner without needing to aim.

Tucked invisibly at the screen boundary, MacStash blooms interactive radial dials into view when your pointer dwells at a corner. Drag along the arc or flick your trackpad scroll wheel to adjust display brightness, tune keyboard backlighting, scrub master audio volume, or kick off a Pomodoro focus sprint.

<p align="center">
  <img src="Design/Logo/exports/brand/stash_quadrant_overview.png" alt="MacStash Quadrant Architecture Overview" width="920"/>
</p>

---

## Quadrant Architecture

MacStash assigns high-frequency system controls to the four physical display vertices:

| Corner | Default Assignment | Technology &amp; Action |
|---|---|---|
| **Top-Left (TL)** | **Keyboard Backlight** | Direct macOS Ambient Light Sensor (ALS) control; smooth 0–100% illumination with one-click toggle. |
| **Top-Right (TR)** | **Display Brightness** | Multi-monitor hardware DDC/CI (I2C) for third-party external monitors + Apple Silicon native display brightness. |
| **Bottom-Left (BL)** | **Pomodoro Focus Timer** | Radial arc countdown (0–60 min) with round progression pips and satellite reset/skip micro-controls. |
| **Bottom-Right (BR)** | **Master Volume &amp; Route** | Real-time audio gain adjustment and immediate audio output device switching. |
| **Screen Edges** | **Dual Edge Sliders** | Symmetric Left/Right edge vertical sliders with Now Playing album artwork, Dynamic Island scrubber, and equalizer visualizer. |
| **Cursor / Floating Dock** | **Cursor Palette, Screenshot Shelf &amp; Second Dock** | `Option+Space` four-sector radial dial + `Option+S` **Screenshot Shelf** (native drag-out, hover preview, local OCR, Auto-Peek) + multi-profile **Second Dock** with 18 live widgets. |

---

## Key Features

### 1. Sculpted Liquid Glass Radial Corner Dials
- Invisibly docked at the screen corners with zero desktop clutter.
- **Screen Target Selection**: Actively choose which monitors display hot corners - Built-in Mac Screen only (default), External Displays only, or Both/All screens, with automatic desktop Mac fallback.
- **Apple Liquid Glass Optical Realism**: Multi-layer frosted refraction, dual-path specular bevel highlights (135° virtual light source), and dynamic caustic ambient color halos.
- **Tactical HUD Precision Instrument Hub**: Center action hubs engineered with studio-grade optical glass bezels, multi-color hierarchical SF Symbols, and precision micro-typography with tabular figures (`.monospacedDigit()`).
- **Mathematical Symmetry & 4-Quadrant Balance**: Perfectly aligned along the 45° diagonal axis of symmetry with uniform 19pt clearance to both adjacent screen borders, inner concentric guide arcs, and 21 symmetrical ticks with major indicators placed at 0%, 25%, 50%, 75%, and 100%.
- **Luminous Fluid Meniscus**: Active levels (Volume, Brightness, Keyboard, Timer) are rendered as glowing fluid inside a sculpted crystal arc with a curved droplet meniscus head and illuminated laser-etched tick marks.
- **Natural Two-Axis Trackpad Scrubbing**: Synchronized with macOS Natural Scrolling via `event.isDirectionInvertedFromDevice`. Glide two fingers UP or RIGHT on your trackpad to smoothly increase volume, brightness, backlight, or timer duration, or DOWN and LEFT to decrease.
- Drag along the radial arc or use vertical/horizontal trackpad scrolling for fluid adjustments.
- Instant collapse when the cursor departs the quadrant area.

### 2. Multi-Monitor Hardware Brightness (DDC/CI &amp; Native)
- Controls third-party HDMI and DisplayPort monitors directly via DDC/CI hardware I2C packets.
- Smooth fallback to Apple Native CoreDisplay services for built-in Retina panels and Pro Display XDR / Studio Display.
- **Synchronous Hardware Brightness Querying**: Physical Mac keyboard brightness adjustments (F1/F2 keys) are continuously synchronized in real-time without state drift, keeping hot corner dials 100% accurate.
- Synchronized multi-display dimming or independent per-display adjustment.

### 3. Tactile Pomodoro Focus Engine
- Visual countdown dial showing remaining session time as a sweeping luminous sector.
- Integrated round progression indicators showing completed vs. target focus intervals.
- Corner satellite micro-buttons for immediate one-click Session Reset and Interval Skip.
- Live ticking title in the macOS menu bar status item while running.

### 4. Master Audio, Real-Time Transport &amp; Seeking
- Instant volume scrubbing with linear perceived loudness scaling and real-time CoreAudio physical key sync.
- **Fine-Grained Audio Seeking & Transport**: Full scrubber bar, Skip Forward 10s (`goforward.10`), Skip Backward 10s (`gobackward.10`), and live timestamp readouts directly on both screen edge bars and corner dials.
- Rapid audio output device switcher directly from the corner popover.

### 5. Keep Awake (Caffeine) Radial Dial &amp; Smart Power Management
- Hardware-level macOS I/O Kit power assertions (`IOPMAssertionCreateWithName`) with dual display modes (**Keep Screen** or **Screen Off**) plus true **Closed-Lid Awake Mode** (`pmset -a disablesleep`) with automatic crash recovery and battery protection.
- Presets: `15m`, `30m`, `1h`, `2h`, `5h`, and `Indefinite (∞)` with session resume across app restarts, smart triggers (auto-activate on AC power or external display), and automatic 20% low-battery cutoff protection.
- Split quick tile in the macOS menu bar companion: tap anywhere to toggle ON/OFF immediately, or click the chevron for presets and triggers.
- Menu bar hardware sliders (**Volume**, **Display Brightness**, **Keyboard Backlight**) and **Audio Scrubbers** all support smooth **two-finger horizontal trackpad swipes** alongside click-and-drag.

### 6. Cursor Radial Palette (for Ultrawide Displays)
- Press `Option + Space` to summon the 4-quadrant radial dials with per-sector progress rings directly centered at your mouse cursor.
- Hover any sector (Display Brightness, Master Volume, Focus Timer, Keep Awake) and **scroll two fingers** to adjust smoothly, click to toggle, or click outside / press `Esc` to dismiss.

### 7. Radial App Launcher & Switcher (Launchy-Style)
- **Hold `Control + Option` Wheel**: Hold `Control + Option` anywhere to bloom a Liquid Glass radial wheel at your cursor or screen center, flick toward any app/file/folder, and release to launch (or switch to Toggle mode in Settings).
- **Custom Palette & Running Apps**: Switch seamlessly (`Tab` or center hub click) between your drag-and-drop Custom Palette (up to 12 slots) and live Running Apps with running dot indicators.
- **Keyboard & Behavior Rules**: Supports Arrow keys, `1–9` direct slot launch, `A–Z` instant letter jump, per-item launch behaviors (`Standard`, `Hide Other Apps`, `Toggle Hide if Active`), and JSON export/import.

### 7. Dual Edge Bars (Left &amp; Right) &amp; Dynamic Island Media Controller
- **Simultaneous Dual Edge Bars**: Enable and configure both Left and Right edge bars simultaneously (default: Both Sides), each with independent actions (e.g., Left for Brightness / Media Playback, Right for Volume).
- **Dynamic Island Horizontal Audio Expansion**: Hovering over the compact artwork capsule smoothly morphs it outward horizontally into a Dynamic Island widget featuring song title, artist, live audio visualizer, interactive scrubber bar, and 5-button transport controls, keeping the vertical Edge Bar height permanently compact.
- **Dedicated Media Player &amp; Audio Scrubber**: Standalone `mediaPlayback` action transforms the Edge Bar into a high-precision vertical audio scrubber and the Corner Dial into a tactile media jog wheel.
- Rides flush against your screen border with configurable actions in Settings (`Volume`, `Brightness`, `Keyboard Backlight`, `Pomodoro Timer`, `Keep Awake`, `Media Player & Audio Scrubber`) and 120Hz ProMotion vertical drag/scroll smoothness.
- **Extreme Edge &amp; Dwell Triggering**: Requires moving cursor cleanly to the physical edge (`minX` or `maxX`) with an intentional dwell delay, preventing accidental triggers near app scrollbars.
- **Universal Now Playing Media Controller**: When configured for Volume, reveals an integrated vertical media controller right below the slider with live album artwork, a 5-bar rhythm audio visualizer (automatically idle-gated when overlays are hidden), and vertical transport controls across browsers and native players.
- **Two-Finger Edge Scrubbing**: Seamlessly scrub audio playback (up/right = forward, down/left = backward) inside the expanded Dynamic Island, or hover the outer-edge Volume icon to switch both vertical and horizontal two-finger swipes to system volume adjustment.

### 8. Tactile Detents &amp; Mechanical Acoustics
- **Trackpad Detents**: Emits crisp physical ticks via `NSHapticFeedbackManager` with configurable Light / Medium / Strong intensity as the rotary dial steps through values.
- **Acoustic Feedback**: Low-latency mechanical click sound effects mimicking high-end rotary hardware dials.

### 10. Context-Aware Application Profiles
- Detects the frontmost active application and dynamically reconfigures corner dials and edge actions (add profiles effortlessly via Running Applications or `/Applications` picker in Settings &gt; Hot Corners).

### 11. Menu Bar Control Center &amp; Split-Sidebar Settings Studio
- **296pt Menu Bar Control Center**: Features structured cards for Active Context &amp; Profile, Pomodoro countdown &amp; controls, cached multi-monitor brightness sliders, master audio + keyboard backlight, 6 one-click module toggles, and direct links to Settings (`Command+,`) and User Guide (`Command+?`).
- **8-Category Split-Sidebar Settings**: Interactive Desktop Screen Map, Interactive Liquid Glass Studio (test corner dials live on Midnight/Daylight backdrops with synchronized Light/Dark window themes), Keycap Shortcut Recorders with `ShortcutValidator` conflict checks, Max/Min display clamps + quick presets, and Markdown User Guide viewer.

### 12. Second Dock with 18 Live Widgets, Smart Stacks, Launchpad &amp; Live Window Switcher
- **MacStash Dynamic Second Dock**: An independent, highly customizable dock featuring smooth 120Hz parabolic magnification across pinned and running apps, floating Liquid Glass pill tooltips, launch bounce animations, notification badges, a live Trash tile (drop-to-recycle), minimized window restore tiles, and direct on-dock drag-and-drop reordering or Finder pinning.
- **Screenshot Shelf (`Option+S`)**: Cursor-anchored Liquid Glass capture shelf that reads `com.apple.screencapture` (or custom folder), supports non-activating first-click single/multi-file `NSDraggingSource` drag-out, floating high-res image &amp; muted looping video hover previews, **Auto-Peek Edge Pill** on new captures, and **Local Quick OCR** (`Vision`).
- **Smart Stacks, App Groups &amp; Live App Widget Faces**: Stack multiple widgets into one tile with trackpad scroll-wheel cycling (`SmartStackItem`), organize apps into 2x2 App Group folders with combined badges and inline running workspaces, and flip supported app icons (Calendar, Weather, Music, Spotify, Clock, Reminders, Activity Monitor) directly into live widget faces.
- **Live Window Previews &amp; Global Window Switcher (`Option+Tab`)**: Hover any running app tile for live `ScreenCaptureKit` window thumbnails with on-screen window frame highlights and Focus/Minimize/Close controls, or invoke the global Live Window Switcher (`Option+Tab`, or optional `Cmd+Tab` override) with modifier-release auto-commit.
- **Fullscreen Launchpad (`Control+Option+L`) &amp; Rich Folders**: Searchable fullscreen app launcher with category filter chips, custom folders, keyboard navigation, and inline grid sizing; plus Grid, List, and curved Fan folder popovers with Quick Look (`QLPreviewPanel`) and file drag-out.
- **Curated App Actions, Scripted Tiles &amp; Custom Icons**: Right-click app tiles for curated app commands (New Window/Tab/Private Window/Xcode Run &amp; Test), pin AppleScript/Shell/Menu-Click/System command tiles, override any app icon, and configure per-app or multi-display automatic profile triggers.
- **18 Native Local Widgets with Expandable Popovers**:
  1. *Clock*, *Date*, *Weather* (Open-Meteo), *Now Playing*, *Calendar* (EventKit), *Reminders* (EventKit), *System Stats*, and *Pomodoro*.
  2. *Batteries* (Mac + connected Bluetooth peripherals) and *Photo Frame* (local folder slideshow).
  3. *Search*, *Clipboard*, *Quick Note*, *File Shelf*, *Screenshot*, *Color Picker*, *Unit Converter*, and *Bookmarks* with keyable floating expansion popovers (`WidgetExpansionPanelController`) and live miniature previews in the Widget Gallery.
- **5 Layout Placements &amp; 6 Theme Presets**: Fixed Bottom, Floating Window, Fixed Top, Fixed Left, and Fixed Right; Liquid Glass, macOS Glass, Classic Shelf, Floating Pill, High Contrast, and Clear presets with optional native macOS Dock auto-hide coordination.

---

## How It Works: Fitts's Law &amp; Zero-Pixel Hit-Zones

In human-computer interaction, **Fitts's Law** states that the time required to rapidly move to a target area is a function of the ratio between the distance to the target and the width of the target:

$$\text{MT} = a + b \log_2 \left( \frac{2D}{W} \right)$$

Because the macOS mouse cursor cannot travel beyond the physical boundary of the screen, the display edges and corners effectively have an **infinite target width** ($W = \infty$). This makes screen corners the fastest, most effortless targets on the entire screen:

1. **Zero Acquisition Cost**: You can flick your mouse toward a corner with maximum physical velocity without overshooting.
2. **Dwell Threshold Protection**: MacStash prevents accidental activations with an adjustable dwell delay (default `0.20s`), ensuring normal window management gestures are never intercepted.
3. **Continuous Scrubbing**: Once bloomed, circular arc trigonometry tracks cursor rotation around the corner vertex, granting 360-degree precision control.

---

## Installation

### Method 1: Direct DMG Download (Recommended)
1. Download the latest universal disk image: **[MacStash-v2.22.0.dmg](https://github.com/xt2201/macstash/releases/latest)**.
2. Open the disk image and drag **MacStash** into your `Applications` folder.
3. Launch MacStash from Launchpad, Spotlight, or `Applications`.

> [!NOTE]
> If macOS displays an unsigned developer notice on first launch, open **System Settings &gt; Privacy &amp; Security** and click **Open Anyway**, or run:
> ```bash
> xattr -d com.apple.quarantine /Applications/MacStash.app
> ```

### Method 2: Automatic In-App Updates (Sparkle 2)
MacStash includes built-in background updates powered by **Sparkle 2**. Updates are cryptographically verified using Apple CryptoKit Ed25519 public signatures before installation.
- Check for updates anytime via the Menu Bar &gt; **Preferences &gt; About &gt; Check for Updates**.

---

## Permissions &amp; Privacy

MacStash is committed to absolute user privacy. It operates **100% locally and offline**. It collects zero analytics, performs zero network tracking, and requires no account or cloud registration.

| Permission | System Privilege | Purpose in MacStash | Network Activity |
|---|---|---|:---:|
| **Accessibility** | `AXUIElement` | Anchors floating overlays, Reserve Dock Space, Dock notification badges, window actions, and menu-click scripts. | **None (Offline)** |
| **Screen Recording (Optional)** | `ScreenCaptureKit` | Renders live on-device window thumbnails in Second Dock hover previews and Window Switcher. | **None (Offline)** |
| **Input Monitoring** | `CGEvent` tap | Detects corner hover gestures and global hotkey shortcuts. Does not record keystrokes or text. | **None (Offline)** |
| **Apple Events** | `NSAppleScript` | Coordinates hardware brightness, audio levels, and active application detection. | **None (Offline)** |
| **Calendars & Reminders** | `EventKit` | Reads upcoming events and todos for Calendar and Reminders widgets (100% on-device). | **None (Offline)** |

---

## Shortcuts &amp; Settings

| Shortcut | Action | Scope |
|---|---|---|
| `Control + Option` | Summon Radial App Launcher Wheel (Hold & Release or Toggle) | Global |
| `Option + Space` | Bloom Cursor Radial Palette | Global |
| `Option + S` | Toggle Screenshot Shelf at Cursor | Global |
| `Control + Option + L` | Open Fullscreen Launchpad | Global |
| `Option + Tab` | Open Live Window Switcher | Global |
| `Command + 1..8` | Switch Active Second Dock Profile | Global |
| `Command + ,` | Open MacStash Settings Window | Global / In-App |
| `Command + W` | Close Active Settings or Guide Window | In-App |
| `Command + ?` | Open In-App Markdown User Guide | Global / In-App |
| `Command + Q` | Quit MacStash completely | In-App |
| `Esc` | Dismiss Open Cursor Palette, Corner Dial, or Edge Slider | Overlay |

Record custom global hotkeys with live `ShortcutValidator` conflict detection, adjust dwell delays, pick appearance themes, and explore the Interactive Screen Map anytime in **Settings &gt; Shortcuts / Hot Corners**.

---

## Developer Guide

### Prerequisites
- macOS 14.0 (Sonoma) or newer (Sequoia fully supported).
- Swift 6 compiler toolchain (`xcrun swift --version`).
- Xcode Command Line Tools (`xcode-select --install`).

### Build &amp; Test Workflow

```bash
# 1. Clone repository
git clone https://github.com/xt2201/macstash.git
cd macstash

# 2. Run unit and domain test suite
make test

# 3. Regenerate all brand assets, ICNS, and vector PDFs
./Scripts/render_icons.sh

# 4. Compile release binary and package distribution DMG
./Scripts/build_dmg.sh
```

The output DMG and signed Sparkle ZIP archive will be placed in `dist/`.

---

## Documentation

Full bilingual guides and troubleshooting documentation are available in the repository:
- **[English Guide](Docs/Guide/en/01_getting_started.md)**: Getting Started, Display Brightness, Pomodoro Timer, Troubleshooting, Settings, Shortcuts, FAQ.
- **[Vietnamese Guide](Docs/Guide/vi/01_getting_started.md)**: Hướng dẫn bắt đầu, Độ sáng màn hình, Đồng hồ Pomodoro, Xử lý sự cố, Cài đặt, Phím tắt, FAQ.
- **[Brand &amp; Logo Rationale](Design/Logo/04-rationale.md)**: Visual identity principles, geometry specifications, and color palette.

---

## License

MacStash is open-source software licensed under the **[MIT License](LICENSE)**. All vector designs and brand assets are original works subject to the guidelines in `Design/Logo/LICENSES.md`.
