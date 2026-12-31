# Release Notes & Changelog

## Version 2.31.1 (2026-12-31)

### Trackpad Pad Safety, Shortcut Isolation & Recognizer Upgrades

- **`Cmd + Click`, `Cmd + Scroll`, and `Cmd + Pinch` Protection**: Trackpad Pad now defaults to opt-in (`OFF`) with a `0.12s` activation delay, ignores fingers already resting on the trackpad before pressing the trigger modifier, always lets multi-finger scroll/zoom gestures pass through, and yields immediately on physical `leftMouseDown` while armed.
- **No Self-Suppression on Synthetic Key Chords**: `switchTabs`, `switchWindows`, and `sendKeyChord` now post tagged private-state `CGEvent`s so consecutive swipes never cancel the HUD or pollute modifiers with a held `Command` key.
- **Cleaner Gesture Trainer**: Separated local canvas dragging from modifier-held raw trackpad capture to eliminate double-recorded samples and pointer hijacking while naming or saving gestures.
- **Hardened Hardware & Recognizer**: Fixed rapid `stop -> start` drain races in `MultitouchBridge`, updated Force Touch `MTActuator` waveform IDs (`3/6`), fixed 90-degree rotation math (`hypot`/`atan2`), added bi-directional recognition for `Circle` and `Crescent`, cached prepared gesture vectors, and moved CoreAudio mic mute writes off the main thread.

---

## Version 2.31.0 (2026-12-31)

### Trackpad Pad Control Surface, Custom Shape Gestures & Per-App Layouts

- **Modifier-Activated Trackpad Pad**: Hold `Command` (configurable in Settings) to transform your MacBook Trackpad or external Magic Trackpad into a 4-zone virtual control panel with a top button strip, vertical brightness/volume sliders, a customizable bottom horizontal bar, and a center gesture canvas. Pressing any key (such as `Cmd+C`, `Cmd+V`, or `Cmd+Tab`) immediately suppresses Trackpad Pad so system shortcuts work normally.
- **Live Liquid Glass HUD**: Renders real-time finger positions, active zone highlights, glowing stroke trails, and confirmation badges on a non-activating floating panel across all Spaces and fullscreen apps.
- **`$1 Unistroke + Protractor` Shape Trainer**: Teach custom shapes by drawing 3 samples (mouse drag or live trackpad capture) with consistency scoring and test mode. Ships with starter shapes for Dark Mode (`Crescent`), Keep Awake (`Circle`), Mic Mute (`Checkmark`), and Screenshot (`Bolt`).
- **Per-App Presets & CoreAudio Mic Mute**: Automatically switches pad layouts by active app (`General`, `Coding`, `Media`, `Meeting`, or custom app attachments) and adds CoreAudio microphone mute toggling, app launching, URL/file opening, and key-chord actions.
- **macOS 27 Permission Guidance**: Updated Accessibility guidance to note macOS 27's `"Device Control and Data Access"` naming.

---

## Version 2.30.1 (2026-12-29)

### Reliability Fixes: Tap/Hold State Machine, Zero-Overlap Enforcement & Dynamic Resizing

- **Reliable Repeated Taps & Holds**: Moved center badge tap (`Mute / Blackout / Play-Pause`) and `0.35s` press-and-hold detection from nested SwiftUI gestures into a deterministic AppKit state machine (`PassThroughHostingView` + `CornerHubPressState`) so clicks never lock up after opening the Quick Hub.
- **Mutual Exclusion Against Edge Slider Overlap**: Edge Sliders now dismiss cleanly when a Corner Dial or Quick Hub opens and stay suppressed while the hub is visible. Added automatic vertical fallback layout for narrow displays / large dials.
- **Dynamic Quick Hub Sizing & Fade Race Fix**: Added generation-guarded dismissal animations and live panel height resizing when expanding `Virtual` audio drivers or loading paired Bluetooth chips.

---

## Version 2.30.0 (2026-12-29)

### Press-and-Hold Quick Hub, Unified Tap-to-Toggle & Zero-Overlap Audio Controls

- **Unified Tap-to-Toggle + `0.35s` Press-and-Hold**: Removed the `^` chevron indicator from the Volume corner hub. Tapping any corner's center icon now immediately toggles its primary action (Mute/Unmute, Display Blackout, Play/Pause, Pomodoro, Keep Awake, Keyboard Backlight), while pressing and holding (`0.35s`) fills a luminous rim ring and smoothly opens its Quick Hub.
- **Zero-Overlap Quick Hub Positioning**: Anchored Quick Hub panels cleanly outside the corner dial's outer radius (`dialSize + dialGap`) so they never overlap the dial or edge sliders.
- **Cleaner Audio & Bluetooth Controls**: Grouped virtual audio drivers (Teams, Loopback, BlackHole) into a collapsible `Virtual` pill and added quick Connect/Disconnect chips for paired Bluetooth audio devices.

---

## Version 2.29.0 (2026-12-29)

### Pro Screenshot Shelf: Zero-Permission Hotkeys, FSEvents, Rev3 OCR & Universal Drag-and-Drop

- **Zero-Permission Global Hotkeys (`Carbon RegisterEventHotKey`)**: Screenshot Shelf (`Option+S`), Cursor Palette, and Second Dock (`Control+Option+D`) now register natively through Carbon without Accessibility or Input Monitoring prompts, consuming keystrokes cleanly so `Option+S` never types `ß` into active apps.
- **`FSEvents` Screenshot Watcher**: Replaced `DispatchSource` with file-granular CoreServices `FSEventStream` monitoring that reliably catches macOS Sequoia atomic screenshot renames while ignoring dotfiles and temporary staging files.
- **Reading-Order Vision OCR (`Revision 3`) & Result Cache**: Pinned `VNRecognizeTextRequestRevision3` with EXIF orientation support for sharper Vietnamese diacritics, visual row/column reading-order sorting, and instant repeat lookup caching.
- **Universal Drag-and-Drop & Copy (`fileURL + PNG + TIFF`)**: Dragging or copying a screenshot now lazily provides file URL, PNG, and TIFF representations so drops work seamlessly in Slack, Discord, Chrome, Notion, Mail, and Finder. Previews anchor to the cursor without jumping, and multi-file drags display stacked fan previews.
- **Interactive Hover Preview**: Image hover previews now stay interactive with a smooth grace window and built-in Copy, OCR, Open, and Reveal buttons.

---

## Version 2.28.0 (2026-12-29)

### Interactive Corner Quick Hub, Bluetooth Control & Smart Corner Actions

- **Expandable Audio & Bluetooth Quick Hub**: Clicking the Volume corner center icon now opens a floating Liquid Glass 2.0 Quick Hub beside the corner dial with a system volume slider, quick Mute button, **Bluetooth power toggle** (via safe `IOBluetooth` lookup with System Settings fallback), **CoreAudio output device switcher** with smart category icons (AirPods, Headphones, Built-in, Display/HDMI, USB), and a compact Now Playing strip.
- **Smart Center Icon Actions Across Every Corner**:
  - **Brightness**: Click toggles true **Display Blackout (`0%`)** and remembers your previous brightness (restores automatically on second click, slider drag, hardware F2, or app quit). Right-click or tap the satellite button for per-display sliders, presets, and Sleep Screen.
  - **Media Playback**: Click toggles **Play/Pause** immediately with a live glyph; right-click opens the Audio & Bluetooth Quick Hub.
  - **Pomodoro, Keep Awake & Keyboard Backlight**: Instant primary toggle on click, plus right-click or satellite buttons for expandable Quick Hubs with presets and mode switches.
- **New Orbital Satellites & Right-Click Precision**: Added clean satellites for Display, Keyboard Backlight, and silent Volume states while preserving the `-10s / Play-Pause / +10s` layout during active media playback.

---

## Version 2.27.1 (2026-12-29)

### Real-Time Corner Sync, Pro 2-Finger Scrubbing & Liquid Glass 2.0 Redesign

- **60Hz Real-Time Corner & Scrubber Sync (`PlaybackClockAnchor`)**: Audio corner dials and scrubbers now extrapolate smoothly from monotonic `MediaRemote` anchors (`elapsed + dt * playbackRate`) inside idle-paused 60Hz `TimelineView` loops, paired with live scrub delta readouts (`+0:08` / `-0:03`), instant seek confirmation checks (`seekOrigin`), and multi-tier `MediaRemote` seek fallbacks.
- **Velocity-Adaptive 2-Finger Scrubbing (`PrecisionScrubEngine`)**: Slow two-finger drags move in surgical sub-second increments (`1s` haptic ticks) while fast flicks sweep quickly across long tracks (`15s` ticks), with axis locking to prevent diagonal reversals and `sqrt(duration)` scaling.
- **Zero-Flicker Brightness Coalescing**: Coalesced per-display brightness updates with a brief hardware readback grace period eliminate slider micro-jitter when dragging rapidly.
- **Liquid Glass 2.0, Bento 2.0 & Calm Pro-macOS Redesign**: Refined translucent glass with dual-rim hairlines and layered shadows, upgraded the Menu Bar popover into a Bento 2.0 Control Center, unified `CenterActionBadge` onto calibrated `DSColor` tokens, and calmed the Settings sidebar with neutral icon wells that illuminate only on the active tab.

---

## Version 2.27.0 (2026-12-29)

### Comprehensive UI/UX Polish, Unified Backend Wiring & Idle Efficiency

- **Menu Bar Quick Pomodoro & Cross-Surface Sync**: Added a split Pomodoro quick tile with an inline Focus/Break drawer in the Menu Bar popover, synchronized live with Corner Dials, Cursor Palette, Settings, and SideDock's Pomodoro widget via `PomodoroSharedBridge`.
- **Reliable SideDock Media Controls & Seeking**: Fixed the typed `SideDockMediaCommand` bridge between Second Dock and `NowPlayingManager`, enabled click/drag seeking directly on the Now Playing widget progress bar, and disabled external `lrclib.net` lyrics requests to stay strictly offline-first.
- **Unified Atomic Storage & Diagnostics Export**: Migrated settings persistence to atomic JSON (`~/Library/Application Support/MacStash/settings.json`) with corruption quarantine, automatic `UserDefaults` migration, full `appProfiles` + edge-action backup/restore, and sanitized Diagnostics export in About.
- **Smoother Scroll Physics, Speed Scaling & Hotkeys**: Added `ScrollDeltaAccumulator` for reliable slow trackpad scrolling on Keep Awake and Timer, fixed the inverted `animationSpeedMultiplier` curve, wired `brightnessStepFraction` to Displays controls, added customizable `Control+Option+D` toggle for Second Dock, and fixed the `Ctrl+Opt+1-8` profile shortcut reference.
- **Lower Idle CPU & Lazy Permissions**: Switched `ScreenManager` to event-driven cursor tracking with on-demand watchdogs, ran Pomodoro timers only while active, deferred permission prompts until explicitly requested, removed nested scrolling in Second Dock settings, and preserved Settings window positions.

---

## Version 2.26.3 (2026-12-16)

### Instant ~100ms Screenshot OCR

- **Eliminated Multi-Second OCR Delay**: Replaced Vision's unconstrained all-script auto-detection sweep with explicit `ScreenshotOCRPolicy` language scoping (`en-US`, `vi-VN`, and top system preference) plus cached language lookup, accelerating Retina screenshot OCR from ~25s to ~100-150ms without sacrificing `.accurate` quality or Vietnamese diacritics.

---

## Version 2.26.2 (2026-12-15)

### Second Dock 120Hz Hover Smoothness & Popover Polish

- **Zero-Jitter Second Dock Hover & Magnification**: Eliminated per-frame full-dock rebuilds, offscreen glass re-compositing, and synchronous tooltip `NSPopover` churn so gliding across Second Dock tiles stays locked at native display refresh rates (up to 120Hz ProMotion).
- **Stable Headroom Tracking**: Refined pointer fringe bounds via `DockMagnificationFringePolicy` so hovering onto the upper edge of magnified icons never collapses them out from under the cursor, while ignoring empty transparent edges.
- **Menu Bar & Media Sync Reliability**: Improved menu bar popover click-outside timing, cached running app picker lists, and deduplicated unchanged media playback/artwork updates.

---

## Version 2.26.1 (2026-12-11)

### Realtime OCR Feedback & Edge Peek Reliability

- **Instant Spinner & Result Confirmation**: Clicking the OCR button (or pressing `T`) now immediately shows an active spinner on the tile, Edge Peek pill, and shelf status bar, then switches to a green checkmark with a live snippet preview of the extracted clipboard text (or clear amber/red feedback when empty or unreadable).
- **Edge Peek Smart Timer & Inline Status**: Auto-Peek pills now show live Copy/OCR status inline, pause countdown during OCR processing, and extend visibility after completion so you never have to test `Cmd+V` to confirm extraction.

---

## Version 2.26.0 (2026-12-10)

### Screenshot Shelf: Instant Preview, Native Drag-Out & Quick OCR

- **Cursor-Anchored Screenshot Shelf (`Option+S`)**: Summon a Liquid Glass filmstrip or grid of your recent screenshots and screen recordings directly beneath your cursor without stealing focus from Slack, Figma, or your browser.
- **Automatic `com.apple.screencapture` & Lazy TCC**: Automatically reads your macOS screenshot folder (with `~` expansion and `~/Desktop` fallback), supports custom folders with security-scoped bookmarks, and guides permission recovery cleanly if macOS Files & Folders access is restricted.
- **Native Drag-Out & Hover Preview**: Drag single or `Cmd`/`Shift` multi-selected images and videos straight into any app on first click (with automatic shelf fade-out during drag), or hover/`Space` for a high-resolution preview or muted looping video player.
- **Workflow Micro-Features**: Includes **Auto-Peek Edge Pill** when new captures arrive, **Local Quick OCR** via Apple Vision (`T`), **Smart Copy** (`Cmd+C`), **Pin to Front** (`P`), **Native Share**, and full keyboard navigation.
- **Shortcut Cleanup**: Removed the legacy Corner Dials toggle (`globalToggleDialsShortcut`) and `Control+Option+D` shortcut, assigning `Option+S` to Screenshot Shelf.

---

## Version 2.25.3 (2026-12-10)

### 7-Band Real-Time Spectrum Engine & Balanced Canvas Equalizer

- **True 2048-Point CoreAudio FFT & Logarithmic Spectrum**: Replaced the coarse 512-point visualizer math with a 2048-point off-IOProc `vDSP` FFT pipeline (`35 Hz - 12.5 kHz` across 7 logarithmic bands), self-PID exclusion, output-device switch auto-recovery, and `-58 dB` adaptive AGC floor tracking so quiet and loud streams animate across the full bar range.
- **Balanced 7-Bar Canvas Equalizer & 60fps Store Isolation**: Redesigned `DancingVisualizerView` as a sharp, symmetrically centered 7-bar SwiftUI `Canvas` pill waveform (`22pt` dynamic range) aligned cleanly beside playback transport controls in `MenuBarNowPlayingCard`, `EdgeMediaIslandView`, and `EdgeMediaControlView`, powered by `AudioSpectrumStore` with zero parent-card re-render overhead.

---

## Version 2.25.2 (2026-12-10)

### Instant & Reliable Album Artwork Sync

- **Fast Off-Main Artwork Pipeline**: Large album covers are downsampled directly inside the MediaRemote helper (`256px` JPEG via `ImageIO`), and Base64 decoding plus dominant color extraction now run completely off `@MainActor`.
- **Zero Lost Covers on Track Switches**: Fixed `sessions` payload deduplication races, added MediaRemote artwork-change observers plus `+0.22s`/`+0.55s` fast retries, added self-healing `refresh` recovery when a client cache falls out of sync, and kept a 24-track LRU artwork cache across renderer PID changes.
- **Music & Spotify Artwork Fallback**: Added automatic background AppleScript / URLSession artwork recovery for Apple Music and Spotify whenever MediaRemote omits cover art.

---

## Version 2.25.1 (2026-12-10)

### Click-Outside Auto-Dismiss, Top-Gap Fix & Clean Closed-Lid Switch Sync

- **Reliable Click-Outside Popover Dismissal**: Clicking anywhere outside the Stash Menu Bar popover (or switching apps) now dismisses it immediately and consistently across all Spaces and displays.
- **Zero Blank Top Space & Intact Display Sliders**: Exact dynamic height tracking inside `MenuBarExtraView` prevents blank vertical gaps when expanding the Keep Awake drawer, keeps multi-monitor brightness sliders visible, and smoothly scrolls if height approaches screen limits.
- **Zero Badge Truncation & Synced Closed-Lid Toggle**: Moved the `Lid Unlocked` badge directly into the Closed-Lid Awake row and synced the switch state with live `pmset -g` status.

---

## Version 2.25.0 (2026-12-09)

### True Closed-Lid MacBook Keep Awake & Redesigned Options Drawer

- **Closed-Lid Mode (`pmset -a disablesleep`)**: MacBooks now stay genuinely awake even with the lid shut (with live hardware `SleepDisabled` badge, automatic restoration on deactivation/battery cutoff/exit, and crash recovery on launch).
- **Senior Zero-Truncation Keep Awake Drawer**: Redesigned the inline Keep Awake panel with short segmented mode pills, multi-line captions without ellipsis cutoff, native mini toggles, and a dedicated Closed-Lid Awake switch.

---

## Version 2.24.2 (2026-12-09)

### Zero-Lag Menu Bar Clicks, Two-Finger Awake Toggle & Inline Keep Awake Drawer

- **Instant Menu Bar Opening & Click Reliability**: Eliminated main-thread CoreAudio, LaunchServices, and MediaRemote pipe blocking on Menu Bar clicks and fixed `.transient` close-bounce races so the popover opens smoothly on every click.
- **Two-Finger Menu Bar Toggle & Amber Status Icon**: Right-click (two-finger tap) the Stash Menu Bar logo to toggle Keep Awake immediately; the Menu Bar logo highlights in vibrant amber while Keep Awake is active.
- **Inline Multi-Option Keep Awake Drawer**: Expanding Keep Awake inside the Menu Bar opens an inline Liquid Glass options panel so you can adjust presets, sleep mode, and smart triggers continuously without the popover closing.

---

## Version 2.24.1 (2026-12-09)

### Live Calendar/Reminders Permission Sync & Full macOS Default Dock Sync

- **Instant Calendar & Reminders Refresh After Grant**: Calendar and Reminders widgets now detect TCC authorization changes immediately on app activation or within 1.5s while visible on the desktop, reloading events without restarting MacStash.
- **Full macOS Default Dock Synchronization**: SideDock now mirrors your default macOS Dock `autohide`, `autohide-delay`, `autohide-time-modifier` animation speed, and process indicators automatically (including live `com.apple.dock.prefchanged` updates and a **Sync Now** control in Settings -> Second Dock -> Behavior).

---

## Version 2.24.0 (2026-12-09)

### SideDock Permissions, Vorssaint-Grade Keep Awake & Two-Finger Slider Swipe

- **SideDock Permissions Hub & Calendar/Reminders Prompts**: Added full macOS privacy usage descriptions (`Info.plist`), an inline Permissions banner inside Settings -> Second Dock, redesigned localized Permissions cards, and direct prompt triggering when clicking unpermitted Calendar or Reminders tiles.
- **Clickable Keep Awake & Smart Power Management**: Keep Awake in the Menu Bar now toggles on/off with one click and provides an AppKit dropdown for timers (`15m`–`5h`, `∞`), sleep modes (`Display & Mac` vs `System Only`), AC power / external display auto-triggers, automatic 20% battery cutoff protection, and session resume across app restarts.
- **Two-Finger Swipe on Sliders & Audio Scrubbers**: Swipe left or right with two fingers directly over Audio Volume, Display Brightness, Keyboard Backlight, and Audio Scrubber tracks to adjust smoothly with tactile haptic detents.

---

## Version 2.23.2 (2026-12-09)

### Menu Bar Popover Positioning, Quick Toggle Sync & Grid Symmetry

- **Zero Menu Bar Overlap**: Menu Bar popover now anchors directly below the status bar item with strict `visibleFrame.maxY` clamping and pre-measurement sync, preventing it from overlapping the macOS top menu bar on MacBook notch displays.
- **Live Quick Module Sync**: Fixed Cursor Palette and Radial Launcher quick actions to dismiss the popover and open cleanly, and synchronized Second Dock visibility across `SideDockManager`, `SideDockEngineCoordinator`, and the Menu Bar grid.
- **Uniform 2-Column Pill Grid**: Rebuilt the Menu Bar quick modules grid with equal-width `LazyVGrid` columns and consistent `32pt` Liquid Glass pill styling across all 6 tiles, including Keep Awake.

---

## Version 2.23.1 (2026-12-08)

### Per-Session Transport Pinning & AppleScript Playback Sync

- **No More Auto-Switch on Pause**: Interacting with Play/Pause, Next, Previous, or Scrubber now pins the active session for that open interaction, preventing the card from jumping to another playing app when you pause the current track.
- **Direct Desktop Player Transport**: Apple Music and Spotify Play/Pause/Next/Previous route directly via AppleScript with post-command `syncNow()` so two concurrent audio sources never cross-trigger.

---

## Version 2.23.0 (2026-12-08)

### Apple Music Detection, Per-PID Controls & Live Audio FFT Visualizer

- **Apple Music & Strict Multi-Player Isolation**: Fixed `MRPlayer` resolution for Apple Music (`com.apple.Music`) and strictly isolated `Play`, `Pause`, and `Seek` commands per player PID so toggling one player never controls another.
- **Default-to-Playing Sync & Real Beat Spectrum**: Menu Bar and Edge Dynamic Island automatically focus actively playing audio upon opening, display the source app when multiple players are active, and analyze live system audio frequencies via CoreAudio Process Tap + `vDSP` FFT (with smooth fallback if unavailable).

---

## Version 2.22.2 (2026-12-08)

### Realtime Playback Sync, Play/Pause Isolation & Clean Scrubber Refactor

- **Zero-Flicker Play/Pause & Multi-Player Accuracy**: Eliminated cross-tab `isPlaying` bleed for browser subprocesses, added explicit Play/Pause command translation for `WebKit.GPU` clients, stabilized multi-session dot order, and sped up live playback sync to 1.5s.
- **Unified Scrubber & Full-Card Two-Finger Swipe**: Consolidated all three scrubber surfaces into a single shared `MediaScrubberBarView` with pointing-hand hover feedback and enabled vertical two-finger session switching anywhere on the Now Playing card.

---

## Version 2.22.1 (2026-12-08)

### Reliable Scrubber Tracking, Swipe Switching & Session Deduplication

- **Native AppKit Audio Scrubber**: Upgraded horizontal scrubbers in the Menu Bar card and Edge Bar media views with native `mouseDown` / `trackEvents` tracking so click-to-seek and drag-scrubbing respond immediately inside popovers and non-activating panels.
- **Rock-Solid Two-Finger Swipe & Session Auto-Focus**: Switched two-finger swipe detection to a transparent local scroll monitor, eliminated duplicate `com.apple.WebKit.GPU` ghost sessions, automatically switched focus when a newly active player starts playing, and sharpened 30fps equalizer bar animation.

---

## Version 2.22.0 (2026-12-08)

### Multi-Audio Carousel, Two-Finger Swipe & Live Beat Fix

- **Multi-Audio Switching with Two-Finger Swipe**: When multiple audio apps or browser players are active, swipe up or down with two fingers on the Menu Bar Now Playing card or Edge Dynamic Island to switch between sources with a smooth vertical transition and page indicator dots.
- **Reliable Browser Seeking & 30fps Beat Equalizer**: Fixed `NSPopover` visualizer lifecycle, prioritized active playing clients over paused tracks, improved `MediaRemote` seek fallback for browsers, and refined 30fps equalizer bar animation.

---

## Version 2.21.4 (2026-12-08)

### Menu Bar Interactive Scrubber & Live Beat Equalizer

- **Interactive Audio Scrubbing**: Added click-and-drag scrubbing with live `MM:SS` readouts directly in the Menu Bar Now Playing card.
- **Live 30fps Beat Visualizer**: Activated the rhythm engine via ref-counted visualizer consumers whenever the Menu Bar popover is open.

---

## Version 2.21.3 (2026-12-07)

### Streamlined Menu Bar Control Center

- **Cleaner Layout**: Removed the redundant Active Context and Pomodoro cards from the Menu Bar popover, fixed Quit button truncation (`Quit ⌘Q`), and left-aligned the audio output selector pill.

---

## Version 2.21.2 (2026-12-07)

### Menu Bar Control Center Polish & Tactile Hardware Sliders

- **Zero Truncation & Clean Hierarchy**: Widened Menu Bar popover to `328pt`, condensed footer actions into a single horizontal strip, localized the default profile badge, and added clean spacing between artist names and the audio visualizer.
- **Color-Coded `TactileHardwareSlider` & Glass Pomodoro**: Replaced generic blue sliders with color-coded capsule sliders (Blue for Volume, Amber for Brightness, Teal for Keyboard) and restyled Pomodoro controls to match Liquid Glass.

---

## Version 2.21.1 (2026-12-07)

### Stability, Menu Isolation & Layout Fixes

- **Radial Launcher & Compass Polish**: Preserved filtered selection across mode switches, synced wedge rotation when filter counts change, smoothed 90-degree compass wedge rotation, and prevented center hub text truncation.
- **Dynamic Island Audio Menu & Menu Bar Sync**: Prevented Dynamic Island hover-collapse while selecting an audio output device, synced Menu Bar Now Playing progress on open, and unified brightness preset clicks across multi-monitor setups.
- **Embedded SideDock Settings Layout**: Removed nested card borders around grouped `Form` panes in **Settings > Second Dock** and expanded `SettingsSearchIndex`.

---

## Version 2.21.0 (2026-12-07)

### Pro HUDs, Menu Bar Command Center & Deep-Search Settings

- **Next-Gen Radial Launcher & Magnetic Compass**: Added live type-to-filter (`Backspace`/`Esc`), smart center hub with mini app icon and keycap badge, right-click slot actions (Open, Reveal in Finder, Hide/Quit, Remove), drag-and-drop reordering with preview hover sync in Settings, and a 90-degree magnetic polar wedge on `CursorPaletteView`.
- **Dynamic Island & Menu Bar Command Center**: Added artwork ambient aura, floating scrub timestamp pill, and audio output switcher to `EdgeMediaIslandView`, plus a live **Now Playing** mini-card and Compass quick launch inside the Menu Bar popover.
- **Deep-Search Settings & SideDock Unification**: Added `Cmd+F` deep option search and `Cmd+1..9` tab shortcuts across Settings, unified Second Dock settings inside `SettingsCard` with complete EN/VI translations, and fixed missing localization keys (including `"corners.browseApps"`).

---

## Version 2.20.1 (2026-12-07)

### Radial Launcher Precision, Smoothness & Reliability

- **Exact Flick-and-Release Accuracy**: Recomputes polar selection at the exact instant of key release and isolates keyboard navigation (`Arrows`, `A–Z`) from stationary mouse timer ticks.
- **120Hz Rotating Wedge & Entrance Bloom**: GPU-accelerated shortest-path wedge rotation, smooth entrance bloom, centered running dots, and full-wedge click support.
- **Reliable App/File Launching**: Fixed `Control+Option` modifier interference when opening files/folders (`Command`-click reveals in Finder) and improved window unminimization on activation.

---

## Version 2.20.0 (2026-12-07)

### Radial App Launcher & Switcher (Launchy-Style)

- **Hold `Control+Option` Radial Wheel**: Summon a Liquid Glass radial wheel directly at your cursor or screen center to launch pinned apps, files, and folders, or switch between running applications.
- **Hold & Release or Toggle Modes**: Flick toward any slot and release `Control+Option` to launch immediately, or return to the center dead-zone to cancel. Press `Tab` (or click the center hub) to switch between **Palette** and **Running Apps**, or use Arrow keys, `1–9`, and `A–Z`.
- **Dedicated `App Launcher` Settings Tab**: Customize wheel radius, icon size, dead-zone, drag-and-drop palette items, per-app launch behaviors (`Standard`, `Hide Other Apps`, `Toggle Hide`), and JSON export/import.

---

## Version 2.19.0 (2026-12-07)

### Streamlined Architecture & Edge Drawer Removal

- **Removed Stash Shelf & Quick Scratchpad**: Completely removed the Stash Drop Shelf and Quick Scratchpad edge drawer features, shake-to-summon gesture, and associated hotkeys and settings to keep MacStash focused, lightweight, and distraction-free.
- **Focused Control Surface**: Streamlined General, Hot Corners, and Shortcuts settings, Corner Dials, Edge Sliders, and Menu Bar Control Center around Corner Dials, Edge Sliders, Cursor Palette, and Second Dock.
- **Safe Settings Migration**: Existing `settings.json` configurations referencing legacy shelf or scratchpad actions automatically migrate to `Disabled` (`.none`) without affecting other preferences.

---

## Version 2.18.1 (2026-12-01)

### Reliability, Native Dock Restoration & Unified Settings

- **Reliable Native macOS Dock Restoration**: Turning off Second Dock or quitting MacStash now deterministically restores your original macOS Dock preferences (`autohide`, delay, bouncing, and launch animation), even if a previous session exited unexpectedly.
- **Unified Second Dock Settings**: Consolidated all Second Dock configuration directly onto `SideDockEngine` inside **Settings > Second Dock** so every toggle and layout change takes effect immediately.
- **Core, Security & UI Polish**: Added Apple code signature verification (`SecStaticCodeCheckValidityWithErrors`) and mandatory SHA-256 + Zip-Slip checks for external widgets, fixed fullscreen suppression and `NowPlaying` CPU/AppleScript edge cases, prevented focus-stealing popovers, and expanded accessibility labels and EN/VI localization.

---

## Version 2.18.0 (2026-11-12)

### Complete `SideDockEngine` Architecture & 18 Unified Widgets

- **Full `SideDockEngine` Architecture**: Upgraded Second Dock to run on the full `SideDockEngine` windowing, magnification, live glass backdrop (`LiveGlassBackdrop`), Menu Catalog, Bundled Themes, Launchpad (`Control+Option+L`), Live Window Switcher (`Option+Tab`), Space Reservation, and Interactive Dock Editor engine.
- **18 Exclusive MacStash Widgets Unified**: Integrated `Clock`, `Pomodoro`, `File Shelf`, `Clipboard History`, `Quick Note`, `Screenshot`, `Color Picker`, `Unit Converter`, `Bookmarks`, `Weather`, `Batteries`, `System Stats`, `Photo Frame`, `Search`, `Calendar`, and `Now Playing` directly as native `WidgetKind` items across the Widget Gallery, Smart Stacks, hover-expansion popovers, and per-tile settings.
- **Synchronized Now Playing & Unified Settings**: Bridged `NowPlayingManager` live metadata, artwork, and playback commands to the Second Dock's Now Playing widget and unified all configuration directly inside **Settings > Second Dock**.

---

## Version 2.17.0 (2026-11-12)

### Next-Gen Second Dock: Fluid ProMotion Overhaul

- **Parabolic Magnification, Floating Pill Tooltips & Direct Drag-and-Drop**: Hovering across pinned apps or running apps produces a smooth 120Hz cosine magnification wave with directional edge lift, instant floating glass tooltips, launch bounce animations, Trash drop-to-recycle, Minimized Windows restore tiles, and direct on-dock drag reordering or Finder drop-to-pin.
- **Smart Stacks, App Groups & Live App Widget Faces**: Stack multiple widgets into a single tile with two-finger scroll cycling (`SmartStackItem`), bundle apps into 2x2 `AppFolderItem` groups with combined notification badges, and flip supported app icons (Calendar, Weather, Music, Spotify, Clock, Reminders, Activity Monitor) into live widget faces.
- **Live Window Previews & Global Window Switcher (`Option+Tab`)**: Hover any running app tile to see live `ScreenCaptureKit` window thumbnails with on-screen frame highlights and Focus/Minimize/Close controls, or press `Option+Tab` (with optional `Cmd+Tab` override) for a global live Window Switcher with modifier-release commit.
- **Fullscreen Launchpad (`Control+Option+L`)**: Searchable app launcher with category filter chips, custom folders, keyboard arrow navigation, and inline grid sizing.
- **18 Local Widgets, Expandable Popovers, Curated App Menus & Custom Icons**: Added **Batteries** (Mac + Bluetooth peripherals) and **Photo Frame** widgets, expandable floating popovers with full keyboard input, per-app curated context actions (New Window/Tab/Private Window/Xcode Run & Test), custom AppleScript/Shell/Menu-Click action tiles, custom app icons, and automatic profile triggers.

---

## Version 2.16.12 (2026-11-12)

### Edge Bar Stale Artwork Fix for Tracks Without Cover Art

- **Instant Placeholder Reset**: Fixed an issue in Music and other media players where switching from a song with album art to a song without cover art left the old album artwork and color tint stuck on the Volume Edge Bar and Dynamic Island. Tracks without artwork now immediately switch to the clean musical note placeholder and default accent tint.
- **Cleaner Audio Thumbnail**: Removed the colored corner dot indicator from the Edge Bar artwork thumbnail for a distraction-free album cover appearance.

---

## Version 2.16.11 (2026-11-12)

### Radial Dial Corner Balance & Polar Clearance Symmetry

- **Balanced Center Action Hub Positioning**: Fixed the visual imbalance where the circular Center Action Hub appeared pushed too far from the screen corner and cramped right against the outer arc line. Refined screen wall air margin to a proportional 4.0pt - 8.0pt scale, nestling the circular hub closer to the physical corner vertex.
- **Radial Symmetry Between Corner & Framing Arc**: Aligned the outer framing halo arc to maintain exact 1:1 radial clearance with the corner air margin (`badgeCornerInnerMargin`), giving the circular button balanced visual breathing room on both sides across all dial sizes (100pt - 250pt).

---

## Version 2.16.10 (2026-11-12)

### Zero-Flicker Volume Icon & Tight Edge Bar Auto-Hide / Click Pass-Through

- **Eliminated Volume Icon Hover Flicker**: Fixed the hover loop where hovering the Dynamic Island volume icon flickered continuously between the audio scrubber and vertical volume bar. Hovering the album artwork cleanly opens the Dynamic Island while keeping the vertical bar hidden, hovering the volume icon reveals the volume slider above the island cleanly, moving sideways dismisses it, and moving straight up returns smoothly to Mode A.
- **Tight Horizontal Hit Zone & Instant Click Pass-Through**: Tightened Mode A's interactive bounds to hug the narrow visible 56pt bar (~74pt with margin instead of the full 340pt panel). Moving your pointer just outside the bar immediately hides it and passes all clicks straight through to apps underneath.

---

## Version 2.16.9 (2026-11-12)

### Dynamic Island Volume Dismissal & Seamless Mode A Return

- **Immediate Volume Slider Dismissal**: Moving the cursor away from the volume icon (into the audio scrubber or transport buttons) now cleanly dismisses the vertical volume slider preview, leaving the Dynamic Island unobstructed.
- **Natural Transition to Baseline Volume Bar**: Moving the cursor upward from the volume icon onto the vertical volume bar smoothly collapses the audio scrubber island and returns directly to the baseline vertical volume bar (Mode A) right under the pointer.

---

## Version 2.16.8 (2026-11-12)

### Edge Bar Clipping Elimination & Dynamic Island Volume Stability

- **Eliminated Audio Edge Bar Top Clipping**: Streamlined the baseline audio bar controls to 3 compact transport buttons with optimized spacing, saving 54pt of vertical space. Combined with a 60pt baseline inset, the top action button now sits comfortably inside the panel with over 70pt of headroom, completely eliminating clipping.
- **Rock-Solid Volume Slider Hover & Zero-Jitter Interaction**: Once revealed, the vertical volume slider stays open seamlessly while navigating inside the Dynamic Island or volume column. Replaced the jumpy entry motion with an anchored scale-and-fade animation and isolated animations so the island never shakes when adjusting volume.
- **Aligned Interaction Hit Zones**: Updated geometric detection bounds for two-finger trackpad audio scrubbing and volume control to match the new 60pt baseline.

---

## Version 2.16.7 (2026-11-12)

### In-Place Dynamic Island Audio Expansion & Zero-Jump Polish

- **In-Place Horizontal Audio Expansion**: When hovering over the album artwork thumbnail to scrub audio, the Dynamic Island now smoothly expands horizontally right where the artwork capsule is. It no longer spontaneously shifts upward to the screen center, keeping your pointer directly inside the controls.
- **Stable Volume Column Dropdown**: Moving to the volume button smoothly reveals the vertical volume slider above the island while the Dynamic Island remains solidly anchored in place.
- **Accurate Trackpad Scrubbing Hit Zone**: Refined the interaction area and volume button detection coordinates, guaranteeing 100% reliable two-finger scrubbing without hover loss.

---

## Version 2.16.6 (2026-11-12)

### Edge Bar Vertical Centering & Screen Placement Symmetries

- **Symmetrical Vertical Centering for Edge Sliders**: Both Left and Right Edge Sliders are now positioned at the exact vertical center of the screen. Inside the panel, the slider content is vertically centered instead of anchored to the bottom, ensuring the slider appears right at the cursor position without any vertical displacement.
- **Harmonious Edge Slider and Drawer Coexistence**: Resolved dwell timer overlap between Edge Sliders and Left Edge Drawer when sharing an edge. Normal cursor dwell now reveals the Edge Slider at the vertical center, dragging files from Finder smoothly opens Stash Shelf to receive drops, and Edge Sliders stay hidden while the drawer is open.
- **Symmetrical Dynamic Island Hit Zone**: Updated the hit testing area for the expanded Dynamic Island and dropped-in volume slider to match the vertically centered layout.

---

## Version 2.16.5 (2026-11-12)

### Dynamic Island Two-Finger Scrub & Volume Hover Fixes

- **Fixed Horizontal Two-Finger Scrub Direction**: Swiping right with two fingers on the expanded Dynamic Island audio scrubber (as well as Corner Dials and Cursor Palette) now seeks forward accurately under both Natural Scrolling ON and OFF, matching vertical up/down scrub ergonomics.
- **Volume Icon Hover Mode Switching**: Moving the pointer onto the Dynamic Island's outer-edge Volume icon immediately switches two-finger swiping (both up/down and right/left) from audio scrubbing to system volume control, while moving back to the scrubber immediately restores audio seeking.

---

## Version 2.16.4 (2026-11-12)

### Critical Launch Stability Hotfix

- **Fixed App Hang After Updating to v2.16.3**: Resolved an infinite SwiftUI view re-evaluation loop at startup caused by mutating `@Published` keyboard backlight state inside `CornerDialView`'s rendering pass. MacStash now launches instantaneously with near-zero idle CPU usage.
- **Pure Hardware Read Architecture**: Separated non-mutating hardware reads (`currentHardwareBrightness()` and `readBrightnessLevel(for:)`) for SwiftUI rendering from periodic hardware syncs, and guarded audio/brightness/keyboard publishers against redundant updates when physical values have not changed.

---

## Version 2.16.3 (2026-11-12)

### Audio Scrubbing Mechanics, Scrubber Alignment & Hit-Testing Audit

- **Vertical Two-Finger Audio Scrubbing in Dynamic Island**: Once hovered over audio to reveal the Dynamic Island panel, vertical two-finger swipes (up = forward, down = backward) scrub playback directly without accidentally changing system volume. System volume adjusts only when explicitly moving the pointer into the dropped-down volume bar.
- **Exact Trackpad Seeking Engine**: Fixed the underlying MediaRemote `SeekToPlaybackPosition` command (`24`), added targeted player PID routing, Spotify/Apple Music AppleScript fallback, and seek-grace synchronization so scrubbed positions stick accurately.
- **Sub-Pixel Scrubber Dot Alignment**: Fixed scrubber thumb scaling order so the circular indicator always stays aligned with the progress bar fill and current timestamp from 0% to 100%.
- **Overlay Coordinate & Full-System Polish**: Unified coordinate conversion in `hitTest` across all corner dials, drawers, edge bars, and SideDock; added Escape key dismissal for Left Edge Slider and dials; prevented Left Drawer and Left Slider overlap; and added keyboard backlight hardware synchronization.

---

## Version 2.16.2 (2026-11-12)

### Edge Bar Stability Fix

- **Edge Bar no longer disappears when hovering the audio artwork**: The interactive area of the Edge Bar is now tall enough to contain the full bar, so opening the Dynamic Island audio controls keeps the bar on screen.
- **Stable Edge Bar window size**: The Edge Bar window keeps a fixed size so its hit zone always matches what you see.

---

## Version 2.16.1 (2026-11-12)

### Two-Finger Trackpad Audio Scrubbing, Settings Polish & Dial Clearance

- **Two-Finger Trackpad Audio Scrubbing**: Hovering over the Edge Bar media island or a corner dial allows two-finger horizontal trackpad swiping to scrub backward or forward through the current track. Features natural scrolling inversion, duration-adaptive physical scaling, 120fps visual feedback, and tactile 5-second haptic detent ticks.
- **Dynamic Island Outer-Edge Volume Dropdown**: Placed a dedicated Volume Logo button at the screen-outermost edge of the Dynamic Island (to the right of Next on the right edge, to the left of Previous on the left edge). Hovering reveals the matching vertical volume slider flush against the screen border with artwork glass tint.
- **Settings Card Anti-Clipping Standards**: Overhauled Segmented Pickers in SettingsCard across Hot Corners, General, Appearance, and Displays tabs into full-width vertical stacks with independent left/right edge configuration rows, preventing text clipping and card border overflow in all languages.
- **Corner Dial Polar Non-Overlap Guarantee**: Mathematically re-engineered center badge and satellite coordinates to guarantee >= 8.0pt clearance at standard dial sizes and >= 3.0pt clearance down to 110pt, eliminating any overlap between Play/Pause and the Center Action Badge.
- **Live Scrubber Time Synchronization**: Fixed playback position reset bug on hover; live player position continuously reflects active Spotify, Music, or system media playback with monotonic timestamps.

---

## Version 2.16.0 (2026-11-11)

### Dynamic Island Audio, Dual Edge Bars & Standalone Media Scrubber

- **Dynamic Island Horizontal Audio Expansion in Edge Bar**: Hovering over the compact artwork capsule smoothly morphs it outward horizontally into a Dynamic Island widget featuring song title, artist, live audio visualizer, interactive scrubber bar, and 5-button transport controls, keeping the vertical Edge Bar height permanently compact.
- **Dual Edge Bars (Simultaneous Left & Right Support)**: You can now enable and configure both Left and Right edge bars simultaneously (default: Both Sides), each with its own independent action assignment (e.g. Left Edge for Brightness / Media Scrubber, Right Edge for Volume).
- **Dedicated Media Player & Audio Scrubber Action**: Added a standalone `mediaPlayback` control action for Hot Corners and Edge Bars, turning the corner dial into a dedicated media jog wheel and the edge slider into an interactive audio track scrubber.
- **Hot Corner Volume Satellite Overlap Fix**: Repositioned volume satellite controls (Rewind 10s, Play/Pause, Forward 10s) to an inner orbit radius with ample breathing room, eliminating visual overlap with the outer volume arc track.

---

## Version 2.15.0 (2026-11-11)

### Real-Time Hardware Sync, Audio Scrubbing & Utility Corners

- **Live Hardware Synchronization**: Synchronously queries physical display brightness and master CoreAudio volume directly from macOS private frameworks and hardware services. Keyboard brightness adjustments (e.g. F1/F2 keys) and volume keys immediately update hot corner dials and edge bars without state drift.
- **Audio Seeking & Transport Controls**: Added full audio scrubbing support to both Edge Bars and Corner Dials. Includes interactive draggable seek bar, Skip Forward 10s (`goforward.10`), Skip Backward 10s (`gobackward.10`), and live time readouts (`1:24 / 3:45`) supporting Apple Music, Spotify, and system media.
- **Hot Corner File Drop & Utility Satellites**: Dragging files to a hot corner mapped to Stash Shelf immediately stores them. When hovering utility corners, satellite micro-controls provide 1-click access to open full drawers, copy notes, toggle indefinite caffeine, or clear items.
- **Edge Bar Utility Cards**: Edge Bars mapped to Scratchpad, Stash Shelf, or Caffeine display dedicated quick cards and stepped presets (OFF, 15m, 30m, 1h, 2h, ∞) rather than generic sliders.
- **Auto-Provisioned Utility Panels**: Configuring any corner dial or edge bar to Scratchpad or Stash Shelf automatically mounts the required edge panels without requiring separate manual activation.

---

## Version 2.14.0 (2026-11-11)

### Major UI/UX Overhaul & Architecture Improvements

- **Modern Split-Sidebar Settings Window**: Replaced the legacy tab bar with a structured 8-category Sequoia-style sidebar showing live status dots, a global header master toggle, and grouped card sections (`SettingsCard`) across General, Hot Corners, Second Dock, Appearance, Displays, Pomodoro, Shortcuts, and About.
- **General & Hot Corners Upgrades**: Added a 6-module quick overview matrix, Default Keep Awake duration picker, Interactive Desktop Screen Map (clickable 4 corners + Edge Slider + Stash/Scratchpad drawer), and graphical `AppPickerHelper` menus for Running Applications and `/Applications` browsing.
- **Interactive Liquid Glass Studio**: Added an interactive corner dial preview stage in Appearance supporting Midnight/Daylight backdrops, corner switching, action switching, direct drag scrubbing with haptics, and synchronized Light/Dark window themes.
- **Menu Bar Control Center Popover**: Upgraded the Menu Bar menu into a clean `296pt` card layout with active context summary, Pomodoro ring controls, cached display sliders, 6 quick module toggles, and direct User Guide (`Command+?`) navigation.
- **Displays, Pomodoro, Shortcuts & About**: Added Max Hardware Brightness Clamp, 25/50/75/100% Quick Presets, Live Pomodoro Focus Ring Hero with manual mode selection, interactive Keycap Shortcut Recorders with `ShortcutValidator` conflict checks, Sparkle 2 status feedback, and richer Onboarding and Markdown User Guide views.
- **Second Dock & Widget Customizer**: Added per-widget configuration sheets (`WidgetConfigSheet` for Weather city search/units, Clock analog/digital/flip style & timezone, Date, System Stats sensors, Pomodoro durations, Bookmarks CRUD), persistent widget hosting state (no timer/clock resets on running-app changes), smooth 1:1 Floating Drag positioning, running indicator dots, and true delta CPU measurement (`CPUTickSample`).
- **Critical Symmetry & Efficiency Fixes**: Resolved Left/Right vertical edge detection asymmetry in `ScreenManager` using `CornerGeometry`, fixed `AppState` settings/mirrored property sync, gated 30fps Media Visualizer timers when overlays are closed, reduced idle audio polling to `2.5s`, and honored display brightness min/max hardware clamps everywhere.

---

## Version 2.13.1 (2026-04-17)

### Bug Fixes & Interaction Polish

- Fixed horizontal trackpad scroll responsiveness on corner dials and normalized right/left edge slider swipe handling.
- Refined dial glass contrast across bright desktop backgrounds.
