# Changelog

All notable changes to MacStash are documented in this file.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [2.31.1] - 2026-12-31

### Fixed
- **P0.1 `Cmd + Click`, `Cmd + Drag`, and `Cmd + 2-Finger Scroll/Zoom` Conflicts**:
  - Updated `TrackpadInterceptorFastState` to track `activeTouchCount` instead of a boolean so multi-finger gestures (`scrollWheel`, `magnify`) always pass through when `activeTouchCount >= 2`.
  - Added `ignoredFingerIDs` immunity in `TrackpadPadStateMachine` for fingers already resting (`.touching`) on the trackpad before pressing the trigger modifier.
  - Physical `leftMouseDown` while still armed (before locking onto a button/slider/stroke) now yields immediately so `Cmd + Click` always wins.
  - Changed `Defaults.TrackpadPad.defaultEnabled` to `false` (explicit opt-in) and `defaultActivationDelaySeconds` to `0.12s`.
- **P0.2 Synthetic Key-Chord Self-Suppression Loop**:
  - Tagged `TrackpadPadActionExecutor.postKeyChord` events with `CGEventSource(stateID: .privateState)` and `TrackpadEventInterceptor.syntheticEventMagic` (`0x4D535450`) so `switchTabs`, `switchWindows`, and `sendKeyChord` no longer suppress Trackpad Pad or pollute modifiers with held `Command`.
- **P0.3 Gesture Trainer Double-Recording & Pointer Hijack**:
  - Separated Trainer input channels so raw `MultitouchBridge` capture runs only while the trigger modifier is held (hiding the floating HUD), and local `DragGesture` ignores events during modifier-held capture.
- **P1.1 `MultitouchBridge` Stop/Start Drain Race & `MTActuator` IDs**:
  - Added `lifecycleGeneration` and `pendingStartAfterDrain` so rapid toggle off/on never lets a stale delayed `MTDeviceStop` kill a newly started session.
  - Switched `MTActuator` waveform IDs from `1/15` to stable Force Touch IDs `3/6`.
- **P1.2 `UnistrokeRecognizer` Rotation Math, Bi-Directional Shapes & Caching**:
  - Fixed `optimalCosineDistance` to guard on `hypot(a, b) < 1e-9` and use `atan2(b, a)` clamped to `[-pi/3, pi/3]`.
  - Added `isDirectionAgnostic` (enabled on built-in `Circle` and `Crescent`) and `PreparedGestureLibrary` vector caching.
- **P1.3 State Machine `armedSince` & `pointerSuppressionChanged`**:
  - Preserved `armedSince` across consecutive interactions and always emitted `.pointerSuppressionChanged(false)` when lifting back to `.armed`.
- **P1.4 `AudioManager+Microphone` Async Dispatch & Gain Restore**:
  - Moved CoreAudio `AudioObjectSetPropertyData` onto `hardwareQueue` and preserved the user's actual unmuted input gain.
- **P1.5 Config SSOT**:
  - Removed duplicate `TrackpadPadConfig.isEnabled` (keeping `AppSettings.isTrackpadPadEnabled` as the single source of truth while decoding legacy `v2.31.0` JSON safely).

---

## [2.31.0] - 2026-12-31

### Added
- **Trackpad Pad Virtual Control Surface (`MultitouchBridge`, `TrackpadEventInterceptor`, `TrackpadPadCoordinator`)**:
  - Hold a customizable modifier key (default `Command`) to turn the MacBook Trackpad or external Magic Trackpad into a 4-zone control panel without stealing window focus, releasing back to normal pointer control instantaneously on key-up.
  - Includes a top action button strip (`Screenshot`, `Play/Pause`, `Lock Screen` by default), vertical left/right edge sliders (Brightness & Volume with relative no-jump or absolute tracking), a horizontal bottom bar (Media Scrub, Tab Switch, Window Switch, or Keyboard Backlight), and a center drawing canvas.
  - Dynamic Liquid Glass HUD (`TrackpadPadHUDView`) displays live finger contact dots, zone highlights, glowing stroke trails, percentage readouts, and action confirmation badges across Spaces and fullscreen apps.
- **`$1 Unistroke + Protractor` Gesture Recognizer & 3-Sample Trainer (`UnistrokeRecognizer`, `TrackpadGestureTrainerView`)**:
  - Train custom single-stroke shapes by drawing 3 samples (via mouse drag or directly on the physical trackpad) with live sample consistency scoring and a recognition test canvas.
  - Ships with 4 starter templates (`Crescent` -> Dark Mode, `Circle` -> Keep Awake, `Checkmark` -> Mic Mute, `Bolt` -> Screenshot).
- **Per-App Trackpad Pad Layouts & Extended Actions (`TrackpadPadProfile`, `TrackpadPadAction`, `AudioManager+Microphone`)**:
  - Automatic profile switching via `AppProfileManager` with `General`, `Coding`, `Media`, and `Meeting` presets plus app-attached custom profiles.
  - Added microphone mute toggling via CoreAudio input device controls (`kAudioDevicePropertyMute` with gain fallback) and extended actions for launching apps, opening files/folders/URLs, and sending keyboard shortcuts.
- **ADR-013 & Developer ID Notarization Readiness**:
  - Documented the audited 7th non-public bridge (`MultitouchSupport.framework` runtime `dlopen`/`dlsym`, 96-byte `MTTouch` sanity validation, and `0.12s` drain delay before `MTDeviceStop`) in `DECISIONS.md` and `Docs/Agent/ARCHITECTURE_AND_RELEASE.md`.
  - Added macOS 27+ `"Device Control and Data Access"` permission naming guidance in `SystemPermissionService`.

### Fixed
- **Shortcut Preservation During Modifier Hold**: Pressing any non-modifier key while holding the Trackpad Pad trigger immediately pauses pointer suppression and hides the HUD until the modifier is released, ensuring `Cmd+C`, `Cmd+V`, and `Cmd+Tab` remain unaffected.
- **HUD Stroke Coordinate Alignment**: Moved the live drawing stroke `Canvas` to the top-level HUD coordinate space so stroke trails align pixel-for-pixel with finger contact indicators.

---

## [2.30.1] - 2026-12-29

### Fixed
- **Locked-Out Center Hub Clicks After Hold (`PassThroughHostingView`, `CornerHubPressState`)**:
  - Replaced the nested SwiftUI `DragGesture(minimumDistance: 0)` on `CenterActionBadge` with a deterministic AppKit `mouseDown`/`mouseDragged`/`mouseUp` state machine inside `PassThroughHostingView`. Eliminates the state lock where interrupting a `0.35s` hold left `didTriggerCenterHold == true` and blocked all future taps/holds.
- **Quick Hub vs. Edge Slider / Narrow-Screen Overlap (`ScreenManager`, `CornerQuickHubPolicy`)**:
  - Enforced mutual exclusion between Edge Sliders and active Corner Dials / Quick Hubs so Edge Sliders never open on top of an expanded Quick Hub and dismiss immediately when activating a dial or Quick Hub.
  - Added automatic vertical fallback in `CornerQuickHubPolicy.panelFrame` when horizontal space beside a large dial is insufficient on narrow displays.
- **Quick Hub Fade-Out Race & Dynamic Resize (`CornerQuickHubController`)**:
  - Added `presentationGeneration` guarding to prevent stale fade-out completion blocks from hiding a freshly reopened Quick Hub, and wired `refreshLayout()` when toggling virtual audio devices or loading paired Bluetooth devices asynchronously.
- **Swift 6 Concurrency Warning (`BluetoothManager`)**:
  - Captured immutable snapshots before crossing into `Task { @MainActor in ... }` to eliminate `SendingRisksDataRace` warning.

---

## [2.30.0] - 2026-12-29

### Added
- **Press-and-Hold Center Hub Expansion (`0.35s` Luminous Ring)**:
  - Pressing and holding any corner dial's center badge smoothly compresses it (`0.94x`) and fills a progressive luminous ring around the rim over `0.35s`, then expands its context-aware Quick Hub with a haptic detent.
- **Paired Bluetooth Audio Quick-Connect Chips (`BluetoothManager`)**:
  - Added `pairedAudioDevices` discovery (only queried when opening the Audio Quick Hub) and `toggleDeviceConnection(address:)` to connect or disconnect paired Bluetooth headphones/speakers directly from the Quick Hub.

### Changed
- **Unified Tap-to-Toggle Across All Corners (`CornerQuickHubPolicy`, `CenterActionBadge`)**:
  - Removed the `^` chevron badge from the Volume center hub; tapping any corner center icon now triggers its primary instant toggle (Mute/Unmute for Volume, Blackout for Brightness, Play/Pause for Media, Start/Pause for Pomodoro, Keep Awake, Keyboard Backlight), while press-and-hold (`0.35s`) or right-click opens the Quick Hub.
- **Non-Overlapping Quick Hub Placement & Virtual Audio Grouping**:
  - Repositioned `CornerQuickHubPolicy.panelFrame` cleanly outside `dialSize + dialGap` so the Quick Hub never overlaps the corner dial or edge slider.
  - Grouped virtual audio drivers (Teams, Messenger Loopback, BlackHole) under a collapsible `Virtual` pill so physical speakers, AirPods, and Bluetooth devices remain front and center.

---

## [2.29.0] - 2026-12-29

### Added
- **Zero-Permission Global Hotkeys (`GlobalHotKeyService`, `ShortcutChord`)**:
  - Added Carbon `RegisterEventHotKey` registration in `ScreenManager.syncGlobalHotKeys()` for Screenshot Shelf (`Option+S`), Radial Launcher (non-modifier-only chords), Cursor Palette, and Second Dock (`Control+Option+D`) with zero Accessibility or Input Monitoring prompts.
  - Registered hotkeys now consume the keystroke cleanly (pressing `Option+S` no longer types `ß` into the foreground app) and display live registration status badges in `ScreenshotShelfTab`.
- **Reading-Order OCR & Caching (`ScreenshotOCRService`, `ScreenshotOCRPolicy`)**:
  - Pinned Vision `VNRecognizeTextRequestRevision3` for sharper Vietnamese diacritics (`vi-VN` + `en-US`), passed EXIF `CGImagePropertyOrientation` into `VNImageRequestHandler`, grouped text observations into top-to-bottom / left-to-right visual reading order (`sortInReadingOrder`), and cached results keyed by `path|mtime|size` for instant repeat OCR.
- **Domain Tests (`ShortcutChordAndOCRTests`)**:
  - Added automated assertions covering Carbon chord parsing, compact glyph canonicalization (`⌘⇧Space`, `⌃⌥`), transient file filtering, and visual reading-order OCR clustering.

### Changed
- **CoreServices `FSEvents` Screenshot Watcher (`ScreenshotFolderWatcher`)**:
  - Upgraded directory monitoring from `DispatchSource` vnodes to `FSEventStream` with `kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer` scheduled on a dedicated serial queue, ignoring dotfiles and macOS Sequoia atomic temp files (`.Screenshot...`, `.tmp`, `.crdownload`).
- **Lazy Multi-Representation Drag-and-Drop & Copy (`NativeFileDragSourceView`, `ScreenshotShelfManager+Actions`)**:
  - Upgraded single-image drags to lazy `NSPasteboardItemDataProvider` supplying `public.file-url`, `public.png`, and `public.tiff` simultaneously for seamless drops into Slack, Discord, Chrome, Notion, Messages, Mail, and Finder; centered drag previews on the cursor click point with stacked pile previews for multi-file drags and `animatesToStartingPositionsOnCancelOrFail`.
  - Expanded single-image Copy to include `.fileURL`, `.png`, and `.tiff` representations.
- **Interactive Hover Preview (`ScreenshotHoverPreviewView`, `ScreenshotShelfPanelController`)**:
  - Made image hover previews interactive with a `220ms` hover grace delay and compact quick-action bar (Copy, OCR, Open, Reveal in Finder).

### Fixed
- **Compact Glyph Shortcut Parsing (`ShortcutValidator.canonicalize`)**:
  - Fixed canonicalization of concatenated glyph strings such as `⌘⇧Space` and `⌃⌥` without `+` delimiters.

---

## [2.28.0] - 2026-12-29

### Added
- **Interactive Corner Quick Hub (`CornerQuickHubController`, `CornerQuickHubView`, `CornerQuickHubPolicy`)**:
  - Clicking the center speaker icon on the Volume corner dial now expands a floating Liquid Glass 2.0 Quick Hub anchored cleanly beside the active corner with system volume slider, quick Mute button, **Bluetooth power toggle** (`BluetoothManager` with safe `IOBluetooth` dynamic symbol loading and System Settings fallback), **CoreAudio output device routing** with smart transport-type icon classification (`AirPods`, `Headphones`, `Bluetooth`, `Built-in`, `Display/HDMI`, `USB`, `Virtual`), and a compact Now Playing mini strip.
  - Added context-aware floating Quick Hubs for Display (per-display sliders, `25/50/75/100%` presets, Blackout toggle, Sleep Screen), Pomodoro (mode switcher, duration presets, transport controls), Keep Awake (`15m/30m/1h/2h/5h/inf` presets, sleep mode switch), and Keyboard Backlight (`0/25/50/75/100%` presets).
  - Added full-luminance **Display Blackout (0%)** support in `SoftwareDimmingService`, `CompositeBrightnessService`, and `AppState` (restores previous brightness level on second click, slider drag, hardware F2 press, or app exit).
  - Added `CornerQuickHubPolicyTests` verifying primary click behaviors, hub kind mapping, audio device classification, visible-frame clamping for all four corners, and center badge hit detection.

### Changed
- **Smart Center Icon Actions & Right-Click Shortcuts on Corner Dials**:
  - Volume center click expands Audio & Bluetooth Quick Hub (subtle chevron indicator on rim); right-click performs instant mute/unmute.
  - Brightness center click toggles Display Blackout (`0%` <-> saved level) with moon/`OFF` badge indicator; right-click or satellite opens Display Quick Hub.
  - Media center click toggles Play/Pause immediately with live play/pause glyph; right-click opens Audio & Bluetooth Quick Hub.
  - Timer, Keep Awake, and Keyboard Backlight keep instant primary toggles while exposing expandable Quick Hubs via right-click and dedicated orbital satellites.
- **Audio Output Device Classification (`AudioManager`)**:
  - Added `kAudioDevicePropertyTransportType` inspection, category sorting (AirPods/Bluetooth/Headphones above Built-in and Virtual), and optimistic default switching.

---

## [2.27.1] - 2026-12-29

### Added
- **Velocity-Adaptive 2-Finger Scrubbing (`PrecisionScrubEngine`)**:
  - Replaced linear scroll stepping with a 3-zone velocity curve (`microPrecision` `0.045-0.090 s/pt`, `cruise` `0.090-0.45 s/pt`, `fastSweep` up to `2.2 s/pt`), axis-locking to eliminate diagonal jitter reversals, sub-linear duration scaling (`sqrt(duration / 180s)`), and adaptive haptic detents (`1s / 5s / 15s` with `45ms` debounce).
  - Applied `PrecisionScrubEngine` uniformly across Corner Dials (`PassThroughHostingView`), Edge Sliders (`EdgeSliderHostingView`), Cursor Palette (`CursorPaletteView`), and horizontal scrubber bars (`ScrubberInteractionOverlay` with `horizontalOnly` lock).
- **Real-Time Monotonic Playback Clock (`PlaybackClockAnchor`)**:
  - Added pure anchor-extrapolation clock (`elapsed + (now - anchor) * playbackRate`) powering paused-when-idle 60Hz `TimelineView` updates on `CornerDialView` and `MediaScrubberBarView`, plus live relative scrub delta readouts (`+0:08` / `-0:03`) inside `CenterActionBadge`.
- **Optical Design System Tokens (`DSSurface`, `DSBorder`)**:
  - Introduced neutral adaptive surface and hairline optical border tokens across `MacStashDesignSystem`.

### Changed
- **Liquid Glass 2.0, Bento 2.0 & Calm Pro-macOS Aesthetic Redesign**:
  - Refined `LiquidGlassEngine` and `QuarterCircleGlassBackdrop` with clearer translucency, dual-rim hairlines, top-edge inner light catch, and two-layer contact + ambient shadows while preserving Reduce Transparency fallbacks.
  - Redesigned `MenuBarExtraView` as a Bento 2.0 Control Center (compact status pill header, elevated Hero Hardware Card, artwork-tinted Hero Now Playing Card, gradient-active `11pt` tiles, and understated footer pills).
  - Calmed `SettingsView` sidebar with neutral icon wells illuminating only on the active tab, upgraded `SettingsCard` and `OnboardingView` to hairline inset badges, unified `CenterActionBadge` onto calibrated `DSColor` tokens, and enriched the `AppearanceTab` Sequoia-style ambient mesh stage.

### Fixed
- **Stale Fine-Seek Snapback & MediaRemote Seek Fallbacks (`MediaSessionPolicy`, `NowPlayingManager`, `NowPlayingAdapter`)**:
  - Added `seekOrigin`-aware adaptive confirmation radius so fine seeks (`+2s`) are never overwritten by stale pre-seek player reports during the grace window.
  - Added throttled live streaming preview seeks (`160ms` / `>= 0.75s`) during long trackpad scrubs, multi-tier MediaRemote fallback (`sendCommandToPlayer -> global sendCommand -> MRMediaRemoteSetElapsedTime`), faster post-command re-emits (`80ms / 280ms / 750ms`), and forced `syncNow` when opening media/volume corner dials.
- **Brightness Coalescing & Hardware Sync Grace (`AppState`, `CompositeBrightnessService`)**:
  - Added per-display coalescing brightness writes with a `300ms` readback / `400ms` sync grace window to prevent micro-flicker while dragging, and switched `CompositeBrightnessService` locking to Swift 6-safe `profileLock.withLock`.

---

## [2.27.0] - 2026-12-29

### Added
- **Menu Bar Quick Pomodoro (`MenuBarPomodoroDrawer`, `MenuBarModulesGrid`)**:
  - Added a split Pomodoro quick tile with live countdown readout (`.monospacedDigit()`) and an inline drawer supporting Focus/Short Break/Long Break mode switching, Start/Pause, Skip, Reset, and round dots.
- **Shared Pomodoro Bridge (`PomodoroSharedBridge`, `PomodoroWidget`)**:
  - Synchronized SideDock's Pomodoro widget with the central `AppState.pomodoroEngine` so Menu Bar, Corner Dial, Cursor Palette, Settings, and Second Dock share one authoritative session.
- **Unified Atomic Settings Storage & Full Backup (`SettingsPersistenceService`, `AppProfile`, `DiagnosticsReportBuilder`)**:
  - Upgraded settings persistence to atomic JSON file writes (`~/Library/Application Support/MacStash/settings.json`) with automatic migration from legacy `UserDefaults`, corruption quarantine (`.corrupted.<timestamp>.json`), and unified `appProfiles` (including edge actions) + `secondDockShortcut` in Export/Import JSON.
  - Added sanitized local Diagnostics export in About (`DiagnosticsReportBuilder`, redacting `/Users/<redacted>` paths) wired to `AppLogger.isVerboseDebugEnabled`.
- **Second Dock Global Shortcut & Deep-Link Search (`ShortcutsTab`, `SettingsSearchIndex`, `SettingsView`)**:
  - Added customizable `Control+Option+D` toggle hotkey for Second Dock (audited for conflicts in `ShortcutsTab`) and added deep-search jump links directly to Second Dock panes.

### Changed
- **Idle CPU & Lazy Permissions (`ScreenManager`, `AppState`, `AppDelegate`)**:
  - Replaced unconditional 25Hz cursor polling in `ScreenManager` with event-driven mouse monitors plus an on-demand `0.15s` watchdog active only while an overlay or dwell is live.
  - Started the 1Hz `pomodoroTimer` only while running, switched launch permission checks to passive `checkAllPermissions()`, and preserved user-placed Settings/Guide window positions on reopen.
- **Offline-First & EN/VI Parity (`MediaPlaybackService`, `LocalizationService`, `SettingsRootView`, `StashWidgetBridgeView`)**:
  - Disabled external `lrclib.net` lyrics requests to uphold the strict offline-first policy, removed nested scrolling in the embedded Second Dock settings tab, and completed symmetric EN/VI localization across new controls and accessibility labels.
- **Keep Awake Closed-Lid Hardening (`KeepAwakeManager`, `ClosedLidSleepService`, `KeepAwakeOptionsDrawer`)**:
  - Improved closed-lid helper installation/removal reliability and launch reconciliation without prompting unexpectedly.

### Fixed
- **Typed SideDock Media Command Bridge & Scrubber Seeking (`SideDockMediaCommand`, `NowPlayingManager`, `MediaPlaybackService`, `NowPlayingWidgetTileView`)**:
  - Fixed mismatched command strings (`togglePlayPause`/`nextTrack`/`previousTrack`) so SideDock media controls reliably drive `NowPlayingManager`, added direct drag-to-seek on the expanded widget progress bar, and removed redundant helper launches and `_printChanges()` debug noise.
- **Scroll Quantization Trap & Speed Multiplier (`ScrollDeltaAccumulator`, `DSMotion`, `BrightnessPolicy`)**:
  - Fixed discrete controls (`Keep Awake`, `Timer`) getting stuck on slow trackpad scrolls, fixed the inverted `animationSpeedMultiplier` formula (`baseResponse / clampedSpeed`), wired `brightnessStepFraction` to scroll sensitivity and Displays +/- step buttons, and enforced the master `isEnabled` switch across global hotkeys and auto-peek.
- **Reference Shortcut Accuracy (`ShortcutsTab`)**:
  - Corrected the Dock profile switching reference badge from `Cmd+1-8` to `Ctrl+Opt+1-8` to match actual runtime handling.

---

## [2.26.3] - 2026-12-16

### Fixed
- **170x Faster Screenshot OCR (`ScreenshotOCRService`, `ScreenshotOCRPolicy`)**:
  - Eliminated a ~25-second Apple Vision bottleneck caused by `automaticallyDetectsLanguage = true` without explicit `recognitionLanguages` (which forced Vision to sweep all ~25 supported global scripts per image).
  - Constrained recognition explicitly to `["en-US", "vi-VN"]` plus the user's top preferred language (capped at 3 via `ScreenshotOCRPolicy.resolveRecognitionLanguages`) with `automaticallyDetectsLanguage = false` and cached language lookup, reducing Retina OCR latency from `~25.2s` to `~0.10-0.15s` while keeping `.accurate` mode and full Vietnamese diacritics intact.
  - Added a `3840px` `ImageIO` max-dimension guard for oversized multi-display captures without downscaling standard Retina screenshots.

---

## [2.26.2] - 2026-12-15

### Fixed & Improved
- **Second Dock Hover & 120Hz Magnification Smoothness (`TileContainerView`, `TileView`, `MainWindowView`, `MainWindow`, `DockMagnificationService`, `TileMagnificationState`, `DockMagnificationFringePolicy`)**:
  - Eliminated per-frame full-dock SwiftUI rebuilds by moving `tileFrames` (`TileContainerView`) and `globalTileFrame` (`TileView`) out of `@State` into non-observed reference stores updated via `.onGeometryChange`, preserving per-tile `TileMagnificationSlot` isolation and eliminating async `setContext` re-resolve loops.
  - Isolated `DockChromeMetricsService` observation into `DockChromeBackgroundView`, removed redundant `.compositingGroup()` offscreen rasterization in `MainWindowView`, cached `NSGlassEffectView` (`set_variant:`) updates in `LiquidGlassChromeView.Coordinator`, and skipped hidden updates in `ProfileSwitcherWindowController`.
  - Added `120ms` dwell debouncing and quantized repositioning (`>= 2pt`) to `TileTooltipPopoverPresenter` (`NSPopover`), switched tile background/indicator image lookups to `IconCacheService`, synced `DockMagnificationService` ramp ticks to the display `frameInterval` (120Hz ProMotion), and gated `MainWindowContainerView` pointer fringe via `DockMagnificationFringePolicy` so active magnification stays stable across headroom without polling empty transparent window wings.
- **Menu Bar Popover, App Picker & Media Deduplication (`AppDelegate`, `AppPickerMenu`, `MediaPlaybackService`)**:
  - Improved status item popover visibility/outside-click handling, cached `AppPickerMenu` running apps with workspace launch/terminate observers, and deduplicated unchanged `MediaPlaybackService` snapshots and artwork encodings.

---

## [2.26.1] - 2026-12-11

### Fixed
- **Realtime OCR Feedback Across All Screenshot Shelf Surfaces (`ScreenshotShelfManager`, `ScreenshotOCRService`, `ScreenshotItemTileView`, `ScreenshotEdgePeekView`, `ScreenshotShelfView`, `ScreenshotHoverPreviewView`, `ScreenshotShelfPanelController`)**:
  - Added per-item `OCRItemStatus` (`.processing`, `.succeeded(charCount, preview)`, `.empty`, `.failed`) and structured `ShelfToast` styling so clicking OCR immediately switches the button into an animated spinner and displays live extraction status, followed by a green checkmark and a real-time text snippet preview of the extracted clipboard content (or amber/red status on empty/error).
  - Added full OCR/Copy visual status indicators and timer pause/extension (`+3.0s` after completion) on `ScreenshotEdgePeekView` so Edge Peek never auto-dismisses mid-OCR and clearly confirms results inline.
  - Fixed action-strip hover stability when moving the pointer from tile thumbnails onto quick-action buttons, and simplified `ScreenshotOCRService` to perform synchronous `VNImageRequestHandler.perform([request])` off the main thread without risky continuation wrapping.

---

## [2.26.0] - 2026-12-10

### Added
- **Screenshot Shelf (`ScreenshotShelfManager`, `ScreenshotShelfPanelController`, `ScreenshotShelfView`, `ScreenshotShelfTab`)**:
  - Cursor-anchored Liquid Glass shelf (`Option+S`) for instant preview and native AppKit `NSDraggingSource` drag-out of screenshots and screen recordings into any application without stealing background window focus (`acceptsFirstMouse -> true`, single & multi-select `Cmd`/`Shift` stacked drag-out, auto-fade on drag-out).
  - Automatic `com.apple.screencapture` (`location`) detection with tilde expansion and `~/Desktop` fallback, custom folder override via `NSOpenPanel` + security-scoped bookmark persistence, and lazy TCC folder-access handling with Privacy Settings CTA.
  - Off-main-thread thumbnail decoding (`ScreenshotThumbnailCache` actor: `CGImageSource` downsampling for images; `AVAssetImageGenerator` keyframe-fast + `QLThumbnailGenerator` fallback for videos), floating Hover Preview (`220ms` hover or `Space` with muted looping `AVPlayer`), **Auto-Peek Edge Pill** on new captures, **Local Quick OCR** via Apple Vision (`T`), **Smart Copy** (`Cmd+C`), **Pin to Front** (`P`), **Native Share** (`NSSharingServicePicker`), Quick Capture actions, and full keyboard navigation.

### Changed & Removed
- Reassigned `Option+S` as the default global shortcut for **Screenshot Shelf**, removing `globalToggleDialsShortcut` / `toggleDials()` and the `Control+Option+D` Second Dock shortcut implementation.

---

## [2.25.3] - 2026-12-10

### Changed & Fixed
- **Pro-Grade 7-Band Real-Time Audio Spectrum & Canvas Equalizer (`AudioSpectrumEngine`, `AudioSpectrumStore`, `SystemAudioTapAnalyzer`, `DancingVisualizerView`, `MenuBarNowPlayingCard`)**:
  - Upgraded CoreAudio Process Tap (`CATapDescription`) FFT resolution to `2048` points (`23.4 Hz` per bin), excluded MacStash's own PID to prevent UI tick contamination, added `kAudioTapPropertyFormat` inspection and `kAudioHardwarePropertyDefaultOutputDevice` live restart listeners, moved `vDSP` FFT processing off the real-time `IOProc` thread onto a dedicated `dspQueue`, and added silent-TCC permission detection (`.silentPermissionSuspected`).
  - Replaced coarse 5-bar normalization with a pure 7-band logarithmic dB spectrum pipeline (`35 Hz - 12.5 kHz`) featuring adaptive `-58 dB` AGC floor tracking (`26 dB` dynamic window), bass onset flux boost, and asymmetric attack/decay smoothing (`AudioSpectrumEngine`).
  - Isolated 60Hz updates inside `AudioSpectrumStore` so `DancingVisualizerView` draws crisp, symmetrically centered 7-bar continuous pill waveforms (`2.4pt` width, `22pt` max excursion, zero blur/strokes) via SwiftUI `Canvas` without triggering parent card re-renders, and aligned the equalizer cleanly beside transport controls in `MenuBarNowPlayingCard`.

---

## [2.25.2] - 2026-12-10

### Fixed & Improved
- **Fast & Reliable Album Artwork Sync (`NowPlayingAdapter`, `NowPlayingManager`, `NowPlayingArtworkPolicy`)**:
  - Downsampled large MediaRemote album covers inside `MacStashNowPlaying` via `ImageIO` (`maxPixelSize: 256`, JPEG `0.82`) before Base64 IPC, shrunk IPC payloads by an order of magnitude, and fixed double-`buildPayload` signature cache pollution so `sessions` payloads always retain `artworkBase64` on track transitions.
  - Subscribed to artwork-specific MediaRemote notifications (`kMRMediaRemoteNowPlayingInfoArtworkDidChangeNotification`, `MRNowPlayingInfoArtworkDidChangeNotification`, `kMRMediaRemoteOriginNowPlayingInfoDidChangeNotification`), added bounded fast follow-up retries (`+0.22s`, `+0.55s`) for tracks initially missing cover bytes, merged `globalInfoDict` artwork fallback, and preserved `pendingForceFullSync` across coalesced helper sweeps.
  - Moved JSON parsing, Base64 decoding, `NSImage` rasterization, and `ArtworkTintExtractor` tint extraction off `@MainActor` onto a dedicated `decodeQueue` with track-keyed LRU caching (24 tracks), automatic `.requestRefresh` self-healing on cache misses, transient blank-frame protection for active tracks, and async AppleScript/URLSession artwork fallback for Apple Music and Spotify.

---

## [2.25.1] - 2026-12-10

### Fixed
- **Menu Bar Click-Outside Auto-Dismiss (`AppDelegate`)**: Installed global & local mouse-down dismissal monitors and app-deactivation/workspace-activation observers on `popoverWillShow(_:)` (cleaned up in `popoverDidClose(_:)`), plus post-show `makeKey()`, so clicking anywhere outside the Stash popover (including other background/foreground apps or Desktop) reliably dismisses it like standard macOS menu bar utilities.
- **Popover Height Measurement & Top-Gap Elimination (`MenuBarExtraView`, `MenuBarHardwareCard`, `AppDelegate`)**: Disabled AppKit auto-resizing (`hostingVC.sizingOptions = []`), wrapped `MenuBarExtraView` in a top-aligned scrollable container bound to exact `PopoverContentHeightKey` geometry, and gave multi-monitor display lists an explicit height so the popover never creates a blank top void, never clips Keep Awake options, and never collapses Display Brightness sliders.
- **Keep Awake Badge & Closed-Lid Switch Sync (`KeepAwakeOptionsDrawer`, `KeepAwakeManager`)**: Removed the colliding header badge that truncated `"Đang chống..."`, placed the live `Đang chống ngủ` (`Lid Unlocked`) badge cleanly inside the Closed-Lid Awake card, and synchronized `keepAwakeWhenLidClosed` with live `pmset -g` `SleepDisabled` hardware state.

---

## [2.25.0] - 2026-12-09

### Added & Fixed
- **True MacBook Closed-Lid Keep Awake via `pmset -a disablesleep` (`ClosedLidSleepService`, `KeepAwakeManager`, `AppDelegate`)**: Added real clamshell sleep prevention (`SleepDisabled = 1`) via non-interactive `sudo -n` (when configured) or macOS native Administrator authorization prompt, with live `pmset -g` hardware verification, launch crash recovery, termination teardown, and automatic sleep restoration when deactivated, expired, or below 20% battery.
- **Zero-Truncation Senior Redesign of `KeepAwakeOptionsDrawer`**: Extracted a dedicated Liquid Glass options panel (`Sources/MacStash/Views/MenuBar/KeepAwakeOptionsDrawer.swift`) featuring concise segmented display pills + full contextual caption (fixing the `"Cho phép tắt màn hình (Mac..."` ellipsis truncation), dedicated Closed-Lid Awake card with live `Lid Unlocked` badge and `Restore Normal Sleep` failsafe, and native `.mini` macOS switches for AC/external-display/battery triggers.

---

## [2.24.2] - 2026-12-09

### Changed & Fixed
- **Zero-Lag Menu Bar Popover & Instant Click Reliability (`AppDelegate`, `AppState`, `MenuBarExtraView`, `AudioManager`, `NowPlayingManager`, `NowPlayingHelperBridge`, `DockBadgeService`)**:
  - Switched `statusItem.button` to `.leftMouseDown` / `.rightMouseDown` routing with `StatusItemClickPolicy` (`0.15s` transient close bounce guard) so clicks open/close on the first press with zero `mouseDown`/`mouseUp` race.
  - Presented the Menu Bar popover immediately from cached state and moved hardware queries (`AudioManager.updateVolumeFromHardwareAsync`, `DockBadgeService` LaunchServices lookups, throttled `NowPlayingManager.syncNow`, and `refreshHardwareAsync`) off blocking the initial UI frame.
- **Two-Finger / Right-Click Keep Awake & Amber Status Bar Logo (`AppDelegate`)**: Two-finger tap (`rightMouseDown` or `Control+Click`) directly on the Stash Menu Bar logo toggles Keep Awake ON/OFF with tactile haptic feedback, tinting the Menu Bar icon vibrant amber-orange (`#FF9500`) while active and restoring the adaptive template icon when off.
- **Inline Keep Awake Options Drawer (`MenuBarModulesGrid`)**: Replaced the auto-dismissing `NSMenu` popup inside `KeepAwakeTile` with an expandable inline Liquid Glass drawer (`KeepAwakeOptionsDrawer`) so users can change multiple durations (`15m`–`5h`, `∞`), sleep modes, and smart triggers without closing the Menu Bar popover.

---

## [2.24.1] - 2026-12-09

### Fixed
- **Live Calendar & Reminders Permission State Refresh (`CalendarService`, `RemindersService`, `PermissionsService`, `CalendarWidgetTileView`, `RemindersWidgetTileView`, `WidgetPermissionCTAView`)**: Added `NSApplication.didBecomeActiveNotification` observers, automatic `EKEventStore` reload when TCC authorization transitions to `.fullAccess`/`.authorized`, immediate permission-status re-checking in `ensureFreshEvent()` / `ensureFreshReminders()`, lightweight 1.5s polling while a visible Calendar/Reminders widget is awaiting authorization, and automatic fallback to System Settings when denied.
- **Full macOS Default Dock Sync (`DockSettingsService`, `SideDockPreferences`, `SystemDockVisibilityService`, `SideDockEngineCoordinator`, `BehaviorSettingsView`)**: Synced `autohidesWindow` (`autohide`), `autohideWindowDelay` (`autohide-delay`), `autohideAnimationDuration` (`0.5 * autohide-time-modifier`), `showsRunningApps` (`show-process-indicators`), tile size, magnification, and live `com.apple.dock.prefchanged` updates (filtering out MacStash's `1000.0` hidden sentinel via `userDockSnapshotForSync()`), plus a **Sync with macOS Default Dock** toggle & **Sync Now** button in Settings.

---

## [2.24.0] - 2026-12-09

### Added & Fixed
- **SideDock Permissions Hub & TCC Entitlement Descriptions (`Scripts/Info.plist`, `PermissionsSettingsView`, `PermissionsView`, `TileView`, `SideDockEngineCoordinator`)**: Added `NSCalendarsFullAccessUsageDescription`, `NSCalendarsUsageDescription`, `NSRemindersFullAccessUsageDescription`, `NSRemindersUsageDescription`, `NSLocationWhenInUseUsageDescription`, and `NSLocationUsageDescription` so macOS properly triggers and lists Calendar/Reminders/Weather permissions. Replaced the collapsing grouped `Form` in `PermissionsSettingsView` with localized EN/VI cards, enabled native permission prompts in `PermissionsView` and tapping unpermitted Calendar/Reminders tiles in `TileView`, and added a quick Permissions & Widget Access banner directly inside Settings -> Second Dock.
- **Vorssaint-Style Keep Awake Engine & Clickable Split Tile (`PowerAssertionService`, `KeepAwakeManager`, `MenuBarModulesGrid`)**: Replaced the non-responsive invisible `Menu` overlay in `KeepAwakeTile` with a native click-to-toggle primary button + AppKit `NSMenu` dropdown trigger (`15m`, `30m`, `1h`, `2h`, `5h`, `Indefinite ∞`). Upgraded `PowerAssertionService` and `KeepAwakeManager` to support dual sleep prevention modes (`Keep Display & Mac Awake` vs `Allow Display Sleep`), session persistence across relaunches, smart AC power & external display triggers, and automatic 20% low-battery cutoff protection via `IOKit.ps`.
- **Two-Finger Horizontal Trackpad Swipe on All Sliders & Scrubbers (`TactileHardwareSlider`, `ScrubberInteractionOverlay`, `ScrollInputPolicy`)**: Added AppKit `.scrollWheel` two-finger horizontal swipe adjustment (with macOS Natural Scrolling support, momentum filtering, vertical `ScrollView` pass-through, and haptic notch detents) plus modal `window?.trackEvents` click/drag tracking to Volume, Display Brightness, Keyboard Backlight, and Audio Scrubber bars.

---

## [2.23.2] - 2026-12-09

### Fixed
- **Menu Bar Popover Top-Bar Overlap Prevention (`AppDelegate`)**: Synchronizes `NowPlayingManager.shared.syncNow()` before measuring popover content, anchors directly to `NSStatusBarButton` on the active screen, caps popover height safely within `visibleFrame.height - 56`, and enforces `clampPopoverWindow(on:)` both synchronously and on the next runloop pass (plus on `hasMedia` changes) so the popover never overlaps the macOS top menu bar.
- **Quick Module Toggles Sync & Live Actions (`MenuBarModulesGrid`, `AppState`, `SideDockManager`)**: Forwarded `sideDock.objectWillChange` and `radialLauncher.objectWillChange` in `AppState`, synced `SideDockManager.config.isDockVisible` with `SideDockEngineCoordinator.shared.$isDockVisible`, fixed Cursor Palette ("La bàn") to invoke `ScreenManager.shared.showCursorPalette()` / `dismissCursorPalette()` instead of a no-op boolean toggle, and dismissed the popover cleanly before presenting Radial Launcher or Cursor Palette.
- **Symmetrical 2-Column Module Grid & Uniform Liquid Glass Pills**: Replaced manual `HStack` rows with a strict 2-column `LazyVGrid` (`GridItem(.flexible(minimum: 0))`) and shared `ModuleTileChrome` (`32pt` height, matching corner radius/background/border) across all 6 quick utility buttons including `KeepAwakeTile`.

---

## [2.23.1] - 2026-12-08

### Fixed
- **Pin Active Session on Transport Interaction (`NowPlayingManager`)**: Clicking Play/Pause, Next, Previous, or Scrub now pins `manualPinnedSessionID` for the current interaction so pausing one playing source while another source is playing no longer auto-switches away mid-click.
- **AppleScript Transport Sync**: `togglePlayPause`, `nextTrack`, and `previousTrack` for scriptable desktop players (`Music` / `Spotify`) now execute directly via AppleScript and trigger a delayed `syncNow()` right after completion so playback state updates cleanly without affecting other browser players.

---

## [2.23.0] - 2026-12-08

### Added & Changed
- **Real-Time CoreAudio FFT Beat Visualizer (`SystemAudioTapAnalyzer`)**: Added idle-gated macOS 14.2+ `CATapDescription` / `AudioHardwareCreateProcessTap` + `Accelerate` (`vDSP`) 5-band live FFT spectrum analyzer (`40Hz–9kHz`) with seamless rhythm-envelope fallback and `NSAudioCaptureUsageDescription`.
- **Apple Music Player Resolution & Strict PID Isolation (`NowPlayingAdapter`)**: Reused real `MRClient` objects with explicit `setPlayer(nil)` so `com.apple.Music` (player `"Music"`) resolves accurately alongside browser and Electron players; removed cross-PID global command fallbacks so Play/Pause/Seek stay strictly scoped to the targeted player PID; added lightweight `"sync"` snapshot command.
- **Modular Audio Architecture & Default-to-Playing Policy**: Extracted `ArtworkTintExtractor` and `NowPlayingHelperBridge` from `NowPlayingManager`, upgraded `MediaSessionSelectionPolicy` to default unpinned sessions back to actively playing sources (prioritizing `isActiveSystemClient`) upon opening Menu Bar / Edge Dynamic Island (`syncNow()` / `clearManualSessionPin()`), and added multi-source app labels (`appName • artist`).

---

## [2.22.2] - 2026-12-08

### Changed & Fixed
- **Clean Unified Audio Scrubber (`MediaScrubberBarView`) & Full-Card Swipe**: Extracted a shared Liquid Glass `MediaScrubberBarView` used identically across `MenuBarNowPlayingCard`, `EdgeMediaIslandView`, and `EdgeMediaControlView` (with pointing-hand hover cursor and modal `trackEvents`), and extended `VerticalSwipePagerBackground` across the entire Now Playing card bounds.
- **Zero-Flicker Play/Pause & Realtime Multi-Session Sync**: Eliminated cross-PID `globalIsPlaying` bleed in `NowPlayingAdapter`, added explicit `Play(0)` / `Pause(1)` fallback when a player (such as `WebKit.GPU`) lacks `TogglePlayPause(2)`, isolated per-PID command routing, stabilized carousel session ordering, clamped paused timestamp extrapolation, shortened helper sync cadence to `1.5s`, prevented cross-session artwork cache bleed, and added deterministic Play/Pause and seek reconciliation in `MediaSessionSelectionPolicy`.

---

## [2.22.1] - 2026-12-08

### Fixed
- **AppKit Modal-Tracking Audio Scrubber (`ScrubberInteractionOverlay`)**: Replaced SwiftUI `DragGesture(minimumDistance: 0)` in `MenuBarNowPlayingCard`, `EdgeMediaIslandView`, and `EdgeMediaControlView` with a native AppKit `ScrubberTrackNSView` (`acceptsFirstMouse`, `window?.trackEvents` modal loop) so single clicks and continuous drags work reliably inside both `NSPopover` and `.nonactivatingPanel`.
- **Two-Finger Swipe Session Switching (`SwipeScrollNSView`)**: Switched `VerticalSwipePagerBackground` to a hit-test-transparent (`hitTest -> nil`) local `scrollWheel` event monitor (`NSEvent.addLocalMonitorForEvents`) so vertical two-finger swipes work anywhere over the Now Playing card header without blocking buttons or conflicting with edge volume/scrub scrolling.
- **Multi-Session Deduplication, Auto-Switch & Visualizer Responsiveness**: Stopped speculative `NSWorkspace` `com.apple.WebKit.GPU` helper scanning in `NowPlayingAdapter` and added `MediaSessionSelectionPolicy` in `MacStashCore` to collapse duplicate WebKit GPU mirrors, auto-switch away from paused tracks when another session starts playing, register `"edgeIsland"`/`"edgeControl"` visualizer consumers, and tighten 30fps equalizer curves (`easeOut(duration: 0.03)`).

---

## [2.22.0] - 2026-12-08

### Added
- **Multi-Audio Session Support & Two-Finger Swipe Carousel**: Upgraded `NowPlayingAdapter` and `NowPlayingManager` (`NowPlayingSession`) to track all active media clients simultaneously, and added `VerticalSwipePagerBackground` + `MediaSessionDotsIndicator` (`MediaSessionSwipeModifier.swift`) to both `MenuBarNowPlayingCard` and `EdgeMediaIslandView` for smooth vertical swipe switching with haptic detents and PID-targeted transport/seek routing.

### Fixed
- **Live 30fps Beat Equalizer & Browser Seeking**: Hooked `AppDelegate` `NSPopoverDelegate` (`popoverWillShow` / `popoverDidClose`) to `NowPlayingManager.setVisualizerConsumer("menubar", active:)`, prioritized `isPlaying` ahead of `hasTitle` with `activePID` / bundle-ID matching in `NowPlayingAdapter`, preserved default `MRPlayer` on `MRPlayerPath` and checked `responseStatuses` for reliable browser seeking, and switched `DancingVisualizerView` bar transitions to `.linear(duration: 0.04)`.

---

## [2.21.4] - 2026-12-08

### Fixed
- **Menu Bar Live Beat Visualizer**: Added ref-counted `NowPlayingManager.setVisualizerConsumer(_:active:)` so `MenuBarNowPlayingCard` activates the 30fps rhythm engine while visible without conflicting with Edge Slider / Corner Dial overlays, expanded its `DancingVisualizerView` frame to `24x16`, and raised the beat volume floor (`0.68`).
- **Menu Bar Interactive Audio Scrubber**: Replaced the read-only progress bar in `MenuBarNowPlayingCard` with a full click/drag scrubber (`previewInteractiveScrub` + `commitInteractiveScrub`) with live `MM:SS` time readouts.

---

## [2.21.3] - 2026-12-07

### Changed
- **Streamlined Menu Bar Popover**: Removed the redundant Active Context card (`MenuBarHeaderAndContextCard`) and Pomodoro Focus card (`MenuBarPomodoroCard.swift` deleted) from `MenuBarExtraView` for a tighter, distraction-free Control Center.
- **Footer & Audio Selector Alignment**: Added concise `"menubar.quitShort"` (`"Quit"` / `"Thoát"`) to eliminate footer truncation and left-aligned the audio output device pill under the volume slider in `MenuBarHardwareCard`.

---

## [2.21.2] - 2026-12-07

### Changed
- **Menu Bar Control Center Polish**: Widened popover to `328pt`, refined Vietnamese tile labels (`"Thanh cạnh"`, `"La bàn"`) with `.minimumScaleFactor(0.84)` to eliminate text truncation, localized default profile badge (`"Mặc định (Toàn cục)"`), separated `DancingVisualizerView` from artist text in `MenuBarNowPlayingCard`, replaced neon Pomodoro controls with translucent Liquid Glass pills, unified card corner radii (`DSRadius.md`), and condensed `MenuBarFooterBar` into a single horizontal action strip.
- **Color-Coded `TactileHardwareSlider`**: Added `TactileHardwareSlider` in `MacStashDesignSystem` for Volume (Blue/Red), Brightness (Amber), and Keyboard Backlight (Teal) with instant click-to-jump and 120Hz dragging, and aligned the Audio Output selector pill in `MenuBarHardwareCard`.

---

## [2.21.1] - 2026-12-07

### Fixed
- **Radial Launcher Filter & Selection Stability**: Preserved filtered selection across `Tab` mode switches, clamped `selectedIndex` on item removal, refreshed running app snapshots after async `NSRunningApplication.terminate()`, and synced wedge rotation on `activeItems.count` changes.
- **Dynamic Island Audio Output Menu Isolation**: Replaced SwiftUI `Menu` with deterministic `AudioOutputPopupButton` (`NSMenu.popUp`) guarded by `EdgeSliderInteractionState.isAudioOutputMenuOpen` so choosing an output device never triggers hover-collapse.
- **Cursor Compass Animation & Readout Fit**: Animated `CompassWedgeShape` smoothly via `.rotationEffect` and prevented `"Indefinite"` / `"Vô thời hạn"` truncation in the center hub.
- **Menu Bar & SideDock Settings Polish**: Synced `MenuBarNowPlayingCard` live playback position on appear, added brightness preset cycling to multi-monitor icons in `MenuBarHardwareCard`, removed double-nested card chrome around `Form` views in `EmbeddedSideDockSettingsView`, and expanded `SettingsSearchIndex`.

---

## [2.21.0] - 2026-12-07

### Added
- **Radial Launcher Type-to-Filter, Smart Center Hub & Slot Context Menu**: Added live type-to-filter HUD pill (`Backspace` / `Esc`), mini-icon + keycap readout in the center hub, per-slot right-click context menu (Open, Reveal in Finder, Hide App, Quit App, Remove), bi-directional preview-to-list hover sync, drag-and-drop palette reordering, duplicate shortcut key warnings, and one-click running app import in `RadialLauncherTab`.
- **Magnetic Compass Cursor Palette**: Added 90-degree magnetic polar sector wedge glow (`CompassWedgeShape`) and dynamic center readout hub aligned with `DSMotion` and `respectReduceMotion`.
- **Dynamic Island & Menu Bar Command Center**: Added artwork-driven ambient glow, floating scrub timestamp pill, and inline CoreAudio output switcher to `EdgeMediaIslandView`; added `MenuBarNowPlayingCard`, Cursor Palette quick-toggle tile, and brightness preset cycling to `MenuBarExtraView`.
- **Deep-Search Settings & SideDock Unification**: Added `SettingsSearchIndex` for deep option search across all 9 tabs (`Cmd+F`, `Cmd+1..9`), and unified `EmbeddedSideDockSettingsView` inside `SettingsCard` with full EN/VI localization.
- **Reusable `AppPickerMenu`**: Extracted shared `AppPickerMenu` component and `PickedApp.bundleURL` in `MacStashUIComponents`.

### Fixed
- **Localization & Design System Parity**: Fixed `"corners.browseApp"` raw key in `RadialLauncherTab` (`"corners.browseApps"`), added missing EN/VI keys (`corners.action.toggle`, `general.turnOffKeepAwake`, `settings.enableHotCorners`, `menubar.keepAwakeIndefinite`), fixed `CircularLiquidGlassModifier` caustic `endRadius` scaling on large discs, and consolidated `KeycapBadgeView` and `SearchInputField` usage.

---

## [2.20.1] - 2026-12-07

### Fixed
- **Radial Launcher Release-Time Ray-Cast & Keyboard/Mouse Isolation**: Recomputes polar slot selection from `NSEvent.mouseLocation` at the exact instant of Hold & Release key-up, bypasses the 12ms mouse throttle while the wheel is open, and guards against the 40ms `cursorTrackingTimer` overwriting Arrow/`A–Z` keyboard selection when the mouse is stationary.
- **File/Folder Activation vs Trigger Modifier Conflict**: Switched Reveal in Finder modifier to `Command` (`Cmd+Click` / `Cmd+Return`) so holding `Control+Option` never hijacks file/folder opening into Reveal in Finder.
- **Reliable App Activation & Running Snapshot Stability**: Uses `NSWorkspace.shared.openApplication` for `.standard` items (reliably unminimizing windows and opening Finder windows), resolves moved apps by `bundleIdentifier` fallback, and preserves stable UUIDs across `Running Apps` snapshots.

### Changed
- **120Hz Rotating Wedge, Entrance Bloom & Full-Wedge Click**: Replaced snapping wedge redraws with GPU-accelerated shortest-path `rotationEffect`, added a `0.18s` Liquid Glass entrance bloom, centered running indicator dots cleanly below each icon, and made the entire highlighted wedge clickable.

---

## [2.20.0] - 2026-12-07

### Added
- **Radial App Launcher & Switcher (Launchy-Style)**: Added a native Liquid Glass radial wheel launcher (`RadialLauncherView`, `RadialLauncherManager`, `RadialWheelGeometry`, `RadialLauncherStorage`) summoned by holding `Control+Option` (or switching to Toggle mode in Settings).
- **Custom Palette & Running Apps Modes**: Launch pinned apps, files, and folders from fixed radial muscle-memory slots, or press `Tab` / click the center hub to switch to live **Running Apps** mode with running dot indicators.
- **Flick, Click & Keyboard Navigation**: Supports Hold & Release flick selection with polar ray-casting and center dead-zone cancellation, Arrow keys, `1–9` direct slot launch, `A–Z` instant letter jump, `Enter` to launch, and `Esc` to dismiss.
- **Dedicated Settings Tab (`App Launcher`)**: Live wheel preview, placement (`At Cursor` / `Screen Center`), trigger style (`Hold & Release` / `Toggle`), wheel/icon/dead-zone sliders, drag-and-drop palette manager, per-item launch behaviors (`Standard`, `Hide Other Apps`, `Toggle Hide if Active`), and JSON export/import.
- **Modifier-Only Shortcut Recording**: Enhanced `ShortcutRecorderView` and `ScreenManager` to record and trigger modifier-only hotkeys such as `Control+Option`, with chord protection so `Control+Option+D` and `Control+Option+1..8` never misfire.

### Fixed
- **Localization**: Added missing `"corners.action.timer"` localization string in EN/VI for Hot Corners assignment menus.

---

## [2.19.0] - 2026-12-07

### Removed
- **Stash Shelf & Quick Scratchpad Removal**: Completely removed the legacy Stash Shelf (`StashShelfView`, `StashShelfManager`, `StashShelfStorage`, `StashItem`, `StashIconCache`) and Quick Scratchpad (`ScratchpadView`, `ScratchpadManager`, `ScratchpadStorage`) edge drawer features, along with `LeftEdgeContainerView`, `StashShelfHostingView`, drag-shake detection, drawer dwell/hide timers, and associated Settings, Corner Dial, Edge Slider, Menu Bar, and Shortcut controls.

### Changed
- **Focused Core Architecture & Backward-Compatible Settings**: Streamlined `AppState`, `ScreenManager`, `ScreenOverlayInstance`, `Defaults`, `ControlAction`, and `LocalizationService` around Corner Dials, Edge Sliders, Cursor Palette, and Second Dock. Added safe `ControlAction` JSON decoding fallback so legacy `settings.json` entries referencing `stashShelf` or `scratchpad` decode cleanly as `.none`.

---

## [2.18.1] - 2026-12-01

### Fixed
- **Native macOS Dock Restoration (`SystemDockVisibilityService`)**: Fixed an issue where disabling Second Dock or quitting MacStash could leave the native macOS Dock permanently hidden. Added snapshot sanitization against sentinel `autohide-delay` values, plist state fallback recovery, explicit `cfprefsd` synchronization (`CFPreferencesSynchronize`), and `killall Dock` fallback.
- **Unified Second Dock Settings & Dead Code Cleanup**: Embedded `SideDockEngine`'s `EmbeddedSideDockSettingsView` directly into **Settings > Second Dock**, removing split-brain `DockConfigStore` UI (`SideDockUI`) and 19 unused legacy files in `SideDockSystem`.
- **Lifecycle, Concurrency & Media Stability**: Fixed infinite `requestedSettingsTab` RunLoop cycle in `AppDelegate`, added `applicationWillTerminate(_:)` to restore display gamma LUTs, flush persistence, and terminate `NowPlayingManager`, fixed `currentSystemPresentationOptions` fullscreen suppression, `StashItem.isExistingFile` web URL false positives, `NowPlayingManager` EOF CPU busy-loop, and exact bundle ID matching for Music/Spotify.
- **Windowing, Accessibility & Localization**: Fixed floating edge slider panel leaks, `CornerQuadrantCard` single-edge toggle dead branches, `MacStashInteractivePanel.canBecomeMain`, `MainWindow` horizontal Dock bounds over `visibleFrame`, `WidgetSettingsPanelController` focus stealing, `WidgetExpansionWindowController` reuse/dismissal, `ClipboardWidget` concealed-type filtering, `SearchWidget` search fallback, and EN/VI localization parity.

### Security
- **Signed External Widget Verification**: Replaced `xattr -cr` quarantine stripping in `ExternalWidgetLoader` with Apple code signature validation (`SecStaticCodeCheckValidityWithErrors`), and enforced HTTPS, mandatory SHA-256 verification, and Zip-Slip path checks in `MarketplaceClient`.

---

## [2.18.0] - 2026-11-12

### Added
- **Full `SideDockEngine` Architecture (Modern Second Dock + Bundled Resources)**: Replaced the basic Second Dock runtime with the high-performance `SideDockEngine` architecture (`SideDockEngineCoordinator`, `MainWindow` / `MainWindowController`, `TileStore`, `SideDockPreferences`, `ThemeManager`, `MenuCatalogService`, `WindowReservationService`, `WindowSwitcherService`, `LaunchpadOverlayService`, `LiveGlassBackdrop`, and bundled `MenuCatalog`, `BundledThemes`).
- **18 Unified Widgets Inside SideDock Gallery & Smart Stacks (`StashWidgetBridgeView`)**: Bridged all 9 MacStash-exclusive local widgets (`Clock`, `Pomodoro`, `File Shelf`, `Clipboard History`, `Quick Note`, `Screenshot`, `Color Picker`, `Unit Converter`, and `Bookmarks`) directly into SideDock's `WidgetKind`, `WidgetCatalog`, `DockEditorOverlayWindowController`, hover-expansion popovers (`WidgetRegistry.shared.makeExpandedView`), Smart Stacks, and per-tile widget settings (`StashWidgetSettingsEditorView`).
- **Live NowPlaying Media Sync Bridge**: Connected MacStash's `NowPlayingManager` directly to `SideDockEngineCoordinator.updateNowPlaying(...)` and routed media transport commands (`toggle`, `play`, `pause`, `next`, `previous`, `seek`) back to `NowPlayingManager` without bundling an extra MediaRemote framework.

### Changed
- **Unified Settings & Facade (`SideDockManager` + `SettingsView`)**: Rewired `SideDockManager` in `SideDockSystem` as a lightweight facade delegating to `SideDockEngineCoordinator.shared`, integrated native `DockSettingsTabView` directly inside the MacStash **Second Dock** settings tab alongside quick Launchpad / Edit Dock / Dedicated Window header controls, removed duplicate Launchpad/Window Switcher global hotkey interceptors from `ScreenManager`, and added theme/catalog resource staging to `Scripts/build_dmg.sh`.

---

## [2.17.0] - 2026-11-12

### Added
- **Second Dock High-Precision Physics & Direct Manipulation (`SideDockCore` + `SideDockUI`)**: Implemented continuous parabolic cosine magnification across pinned and unpinned running apps, directional edge lift for all 4 screen edges, zero-clipping magnification headroom, launch bounce spring animations, floating Liquid Glass pill tooltips with debounced hover switching, Trash tile with live item counter (`TrashMonitor`) and drop-to-recycle, Minimized Windows restore strip, and direct drag-and-drop tile reordering / Finder app & folder pinning.
- **Smart Stacks, App Groups & Live Widget Faces**: Added `SmartStackItem` (trackpad scroll-wheel cycling, pagination dots, auto-rotate intervals, `SmartStackEditorSheet`), `AppFolderItem` (2x2 mini-icon grid, combined notification badges, inline running workspace, `AppFolderEditorSheet`), and `AppWidgetFaceRegistry` allowing Calendar, Weather, Music, Spotify, Clock, Reminders, and Activity Monitor icons to swap into live widget faces.
- **Live Hover Window Previews & Global Window Switcher (`SideDockSystem`)**: Added `WindowRegistryService`, `WindowPreviewPanelController`, `WindowHighlightOverlay`, and `WindowSwitcherController` (`Option+Tab` default, optional `Cmd+Tab` override) powered by macOS 14 `ScreenCaptureKit` thumbnails, on-screen window frame highlights, modifier-release auto-commit, and quick Focus/Minimize/Close controls.
- **Fullscreen Searchable Launchpad**: Added `LaunchpadService` and `LaunchpadOverlayController` (`Control+Option+L` or Launchpad tile) featuring instant search, category filter chips, custom folders, keyboard arrow navigation, and an inline grid inspector.
- **Curated App Actions, Scripted Actions & Custom Icons**: Added `CuratedMenuCatalog` (browser/IDE/Xcode/Finder/terminal actions in tile context menus), `ActionExecutionService` (system commands, AppleScript, Shell, URL, and Accessibility menu-click sequences), `CustomIconStorage`, `DockBadgeMonitor` (Accessibility-based Dock badges), and `ProfileTriggerEngine` (automatic profile switching by active app or display count).
- **2 New Native Widgets & Expandable Widget Popovers (`SideDockWidgets`)**: Added `BatteriesWidget` (Mac + Bluetooth peripherals) and `PhotoFrameWidget` (local folder slideshow), plus `WidgetExpandedDetailView` / `WidgetExpansionPanelController` with on-demand key focus for typing inside Search and Quick Note, and live miniature previews in `WidgetGalleryView`.

### Changed
- **Modular Second Dock Settings Refactor**: Split `DockSettingsTabView` into 6 focused sections (`DockPlacementSection`, `DockBehaviorSection`, `DockAppearanceSection`, `DockProfilesSection`, `DockItemsEditorSection`, `DockShortcutsAndPermissionsSection`) plus `AppFolderEditorSheet`, `SmartStackEditorSheet`, and `ActionEditorSheet`.
- **Rich Folder Popovers & Dock Themes**: Added Grid, List, and curved Fan presentation modes with Quick Look (`QLPreviewPanel`) and file drag-out in `FolderPopoverView`, plus 6 theme presets (`liquidGlass`, `macosGlass`, `classicShelf`, `floatingPill`, `highContrast`, `clear`) and 4 running indicator styles (`dot`, `pill`, `glow`, `none`) in `SideDockGlassBackdrop`.
- **Schema v2 Persistence Migration**: Upgraded `DockConfigStore` (`SideDockFileConfig` version 2) with automatic v1-to-v2 migration and unit tests in `SideDockLayoutEngineTests`, `SideDockConfigStoreTests`, and `SideDockWidgetTests`.

---

## [2.16.12] - 2026-11-12

### Fixed
- Stale Album Artwork on Volume Edge Bar (`NowPlayingArtworkPolicy` + `NowPlayingManager` + `NowPlayingAdapter`): Fixed an issue when playing tracks without embedded artwork in Apple Music (`com.apple.Music`) or other media players where the Volume Edge Bar (`EdgeSliderView` and `EdgeMediaIslandView`) continued displaying the previous track's album cover and extracted accent tint. Removed the overly restrictive `newTitle.isEmpty && !newPlaying` guard, extracted pure transition logic into `MacStashCore/Domain/NowPlayingArtworkPolicy.swift`, emitted explicit `hasArtwork` / `artworkUnchanged` flags from `NowPlayingAdapter`, cleared stale artwork in both helper and fallback paths, and added unit tests in `NowPlayingArtworkTests`.
- Cleaner Edge Bar Artwork Capsule (`EdgeSliderView`): Removed the colored playback status dot overlay from the corner of the Edge Bar audio artwork thumbnail for a cleaner cover presentation.

---

## [2.16.11] - 2026-11-12

### Fixed
- Radial Dial Corner Balance & Polar Clearance Symmetry (`CornerDialMetrics` + `CornerDialView`): Fixed the visual imbalance where the circular Center Action Hub appeared too far from the screen corner and too close to the outer framing arc line. Refined `edgeWallMargin` to `4.0pt - 8.0pt` proportional scaling (`dialSize * 0.035`), bringing the circular hub closer to the physical corner vertex with comfortable wall clearance, and aligned `hubHaloArcRadius` to be equidistant between the hub and the outer track (`badgeOuterRadius + badgeCornerInnerMargin`), achieving 1:1 radial symmetry between screen corner and framing arc across all dial sizes (100pt - 250pt).

---

## [2.16.10] - 2026-11-12

### Fixed
- Eliminated Infinite Volume Icon Flicker in Dynamic Island (`EdgeSliderView`): Removed the `44x95` transparent overlay that overlapped the bottom volume button inside the `98pt`-tall `EdgeMediaIslandView`, rebuilt Mode B inside an anchored `ZStack` with an 8pt hover gap bridge strictly above the `98pt` island (`0pt` overlap), isolated `.scaleEffect` inside `volumeButton`'s fixed `28x26` frame, and debounced initial mount-frame hover right under Mode A's artwork trigger.
- Tight Edge Bar Auto-Hide & Immediate Background Click Pass-Through (`CornerGeometry.isPointInActiveEdgeSlider` + `ScreenManager` + `EdgeSliderHostingView`): Tightened Mode A's horizontal interactive bounds from `340pt` to the actual `~74pt` bar width (`68pt` pass-through surface), matched Mode B bounds to the exact `98pt` island band + active vertical volume column, immediately released mouse interception when cursor exits the visible bar, shortened hide delay to `0.12s`, and guarded active drag/scrub gestures against premature dismissal.

---

## [2.16.9] - 2026-11-12

### Fixed
- Dynamic Island Volume Icon Hover Hiding & Seamless Baseline Mode Return: Moving cursor away from the Dynamic Island volume icon now immediately hides the dropped-in vertical volume slider. Moving cursor upward from the volume icon into the vertical volume bar seamlessly collapses the audio scrubber island and returns to the initial baseline vertical volume bar (Mode A) directly under the cursor.

---

## [2.16.8] - 2026-11-12

### Fixed
- Audio Edge Bar Top Action Button Clipping: Streamlined vertical media transport controls in Mode A baseline bar to 3 compact controls (Previous, Play/Pause, Next) with unified 6pt spacing, reducing column height by 54pt. Adjusted baseline bottom inset to 60.0pt, giving generous 71pt headroom inside the 440pt panel and completely eliminating top button clipping.
- Dynamic Island Volume Icon Hover Stability & Zero-Jitter Latching: Latched the dropped-in vertical volume slider to stay open as long as the cursor remains anywhere inside the expanded Dynamic Island or volume column. Replaced the jarring bottom-up entry animation with an anchored scale-and-fade transition, removed container-level spring animations that previously shook the island, and smoothed the volume icon hover scaling to eliminate flickering and jitter.
- Synchronized Scroll & Hit Bounds: Aligned `islandBandRect` in `EdgeSliderHostingView` and `isCursorInIslandVolumeButton` in `ScrollInputPolicy` with the 60.0pt baseline inset and expanded island dimensions.

---

## [2.16.7] - 2026-11-12

### Fixed
- In-Place Dynamic Island Audio Expansion (Zero Vertical Jump): Anchored the expanded Dynamic Island (`EdgeMediaIslandView`) strictly to the baseline position of the album artwork thumbnail (`baselineBottomInset = 76.0pt`). When hovering the artwork capsule to scrub audio, the Dynamic Island now expands horizontally in-place directly under the cursor instead of shifting 115pt upward to the vertical center.
- Seamless Hover Bridge & Volume Column Dropdown: Anchored the popped-up vertical volume slider above the in-place island, allowing users to move between audio scrubbing and volume adjustment without moving the island or causing jitter.
- Synchronized Hit Zone & Geometric Detection: Re-aligned `islandBandRect` in `EdgeSliderHostingView` and `isCursorInIslandVolumeButton` in `ScrollInputPolicy` with the in-place island coordinates, preventing hover loss and ensuring precise two-finger trackpad audio scrubbing.

---

## [2.16.6] - 2026-11-12

### Fixed
- Edge Bar Vertical Centering & Screen Placement: Symmetrically centered both Left and Right Edge Sliders at the exact vertical center of the screen (`(frame.height - panelHeight) / 2.0`) in `ScreenOverlayInstance`. Aligned `EdgeSliderView` content to vertical center (`.trailing` / `.leading`) inside its interactive panel, eliminating the downward offset where the bar previously appeared ~110pt below screen center.
- Edge Slider & Drawer Interaction Coordination: Resolved dwell timer competition between Edge Sliders and Left Edge Drawer (`StashShelf`) when both share the same edge in `ScreenManager`. Extreme-edge cursor dwell now activates the Edge Slider cleanly at the vertical center, while file drag-and-drop seamlessly opens Stash Shelf, and Edge Sliders are paused while the drawer is open.
- Symmetrical Dynamic Island Hit Zone: Re-anchored `islandBandRect` in `EdgeSliderHostingView` to match the centered Mode B layout and centered volume stack geometry.

---

## [2.16.5] - 2026-11-12

### Fixed
- Horizontal Two-Finger Trackpad Scrubbing Polarity: Unified scroll-delta normalization in `ScrollInputPolicy` (`MacStashCore`) per AppKit `NSEvent` axis conventions (`+1` left / `-1` right un-inverted; inverted under macOS Natural Scrolling), fixing rightward two-finger swipes scrubbing audio backward across Dynamic Island (`EdgeSliderHostingView`), Corner Dials (`PassThroughHostingView`), and Cursor Palette (`CursorPaletteView`).
- Dynamic Island Volume Icon Hover Routing: Included `isVolumeButtonHovered` plus a deterministic volume-button bounds fallback in `EdgeBarScrollPolicy` and `EdgeSliderHostingView`, so hovering over the Dynamic Island volume icon immediately commits any active audio scrub and switches both vertical (up/down) and horizontal (right/left) two-finger swipes to volume adjustment.

---

## [2.16.4] - 2026-11-12

### Fixed
- Critical Post-Update Launch Hang (`v2.16.3` Regression): Eliminated an infinite synchronous `AttributeGraph` main-thread re-evaluation loop (100% CPU hang at startup) triggered when SwiftUI evaluated `CornerDialView.body` -> `AppState.getValue(for: .keyboardBrightness)` -> `KeyboardBrightnessManager.updateBrightnessFromHardware()`, which unconditionally assigned `@Published var brightness` during `View.body` evaluation.
- Side-Effect-Free SwiftUI Value Getters: Made `AppState.getValue(for:displayID:)` strictly pure with zero `@Published` writes by introducing pure read paths `KeyboardBrightnessManager.currentHardwareBrightness()` and `CompositeBrightnessService.readBrightnessLevel(for:)`.
- Redundant Hardware Sync Notifications: Guarded `@Published` assignments in `KeyboardBrightnessManager.updateBrightnessFromHardware()`, `CompositeBrightnessService.syncHardwareBrightness(for:)`, and `AudioManager.updateVolumeFromHardware(force:)` with change thresholds so periodic background syncs never emit spurious `objectWillChange` events when hardware values are unchanged.

---

## [2.16.3] - 2026-11-12

### Changed
- Vertical Two-Finger Trackpad Scrubbing in Dynamic Island: Swiping vertically up or down with two fingers while hovering over the expanded Dynamic Island audio panel now scrubs playback smoothly (matching Edge Bar volume up/down ergonomics) and completely isolates audio scrubbing from master volume so swiping up never accidentally alters system volume. Volume adjusts only when explicitly moving the pointer onto the dropped-down vertical volume column.
- Smooth Hover Bridge for Dynamic Island Volume Bar: Added a 0.28s grace bridge between the outer-edge Volume button and the dropped-down vertical volume slider, plus explicit L-shaped transparent hit pass-through in `EdgeSliderHostingView`.

### Fixed
- MediaRemote `SeekToPlaybackPosition` Command ID (`48` -> `24`): Fixed `NowPlayingAdapter` sending unrecognized MediaRemote command `48` instead of `24` (`SeekToPlaybackPosition`), added PID targeting, `kMRMediaRemoteOptionPlaybackPosition` / `kMRMediaRemoteOptionSkipInterval` symbol lookup, `hasElapsedTime` presence tracking, post-seek elapsed grace protection against stale snapshots, and AppleScript desktop fallback for Spotify and Apple Music.
- Scrubber Thumb Position Alignment: Fixed `.scaleEffect(...)` applied after `.offset(x:)` in `EdgeMediaIslandView` (which multiplied X translation by 1.25x during scrubbing); thumb scaling now executes prior to exact `.position(x:y:)` centering, locking the dot and progress fill cleanly to the track center from 0% to 100%.
- AppKit `hitTest` Coordinate Conversion Across All Overlays: Fixed unflipped-to-flipped coordinate conversion (`convert(point, from: superview)`) inside `PassThroughHostingView`, `EdgeSliderHostingView`, `StashShelfHostingView`, and `SideDockHostingView`, resolving missed corner-dial arc/satellite clicks and stabilizing Edge Bar coordinates.
- Multi-Edge Symmetry, Hardware Sync & Escape Dismiss: Added missing Escape key handling for Left Edge Slider and active Corner Dials, symmetric reactive visualizer gating for Left Edge Slider and `.mediaPlayback` mode, non-overlapping Left Drawer vs Left Edge Slider vertical placement, keyboard backlight hardware sync, smooth `.mediaPlayback` dial drag preview, and Conditional CoreAudio Mute fallback without spurious AppleScript invocations.

---

## [2.16.2] - 2026-11-12

### Fixed
- Edge Bar Disappearing on Audio Artwork Hover: Hovering the album artwork opened the Dynamic Island but dismissed the whole Edge Bar after a fraction of a second. The interactive panel (340x340pt) was shorter than the full bar layout, so the artwork fell outside the hit zone used by the auto-hide logic. The panel is now 340x440pt, defined once in `Defaults.EdgeSliders` and shared by the panel frame and the hit rect.
- Edge Panel Auto-Resize: SwiftUI content can no longer resize the Edge Bar window (`sizingOptions = []`), keeping the hit zone and the visible bar permanently aligned.

---

## [2.16.1] - 2026-11-12

### Added
- Two-Finger Trackpad Audio Scrubbing: Swiping left or right with two fingers over the Edge Bar or Dynamic Island smoothly scrubs backward or forward through the audio track, with duration-adaptive physical scaling, 120fps visual feedback, and tactile 5-second haptic detent ticks.
- Dynamic Island Extreme-Edge Volume Button: Placed a dedicated Volume Logo button at the screen-outermost edge of the Dynamic Island (to the right of Next on right edge, to the left of Previous on left edge); hovering reveals the vertical volume slider flush against the screen border with matching album art glass tint.
- Corner Dial Media Playback Swipe Scrubbing: Swiping on a hot corner configured with the Media Playback action scrubs track progress with identical physics and haptic detents.

### Changed
- Settings Card Layout & Anti-Clipping Standards: Replaced horizontal segmented pickers in SettingsCard across Hot Corners, General, Appearance, and Displays tabs with clean vertical full-width stacks and independent left/right edge configuration rows, preventing string truncation and card overflow in all languages.

### Fixed
- Corner Dial Center Badge & Satellite Overlap: Overhauled radial geometry with mathematically guaranteed polar clearances across all dial sizes (110pt to 250pt), ensuring Play/Pause and seek satellites never intersect the Center Action Badge or arc track.
- Audio Scrubber Real-Time Synchronization: Resolved state reset bug where live playback position reset to 0:00 on mouse hover; incoming helper payloads now preserve active playback time while live player position periodically synchronizes via AppleScript and timestamp projection.

---

## [2.16.0] - 2026-11-11

### Added
- Dynamic Island Horizontal Audio Expansion in Edge Bar: Hovering over the compact album artwork capsule fluidly morphs it horizontally into an expanded Dynamic Island widget featuring song title, artist, live audio visualizer, interactive scrubber bar, and complete 5-button transport controls (Previous, -10s, Play/Pause, +10s, Next), keeping the vertical Edge Bar height permanently compact.
- Dual Edge Bars (Left & Right Simultaneous Support): Users can now independently enable and configure both Left and Right edge bars simultaneously (default: Both sides enabled), each with its own action assignment (e.g. Left Edge for Brightness / Media Playback, Right Edge for Volume).
- Dedicated Media Player & Audio Scrubber Action (`mediaPlayback`): Introduced a standalone control action for both Hot Corners and Edge Bars, turning the corner dial into a dedicated media jog wheel and the edge slider into an interactive audio track scrubber.

### Changed
- Edge Bar Vertical Footprint: Vertically streamlined the Edge Bar down from 476pt to a clean ~260pt by delegating extended media playback and scrubbing to the horizontal Dynamic Island capsule.
- Edge Slider Settings Experience: Added Edge Placement picker (Both Sides, Left Only, Right Only) and independent Left Edge Action and Right Edge Action pickers in Settings.

### Fixed
- Hot Corner Volume Satellite Overlap: Repositioned satellite controls (Rewind 10s, Play/Pause, Forward 10s) to a dedicated inner orbit radius with ample breathing room, eliminating visual overlap with the outer volume arc track.

---

## [2.15.0] - 2026-11-11

### Added
- Real-Time Audio Scrubbing & Seeking: Added fine-grained audio seeking and transport controls on both Hot Corners and Edge Bars, including interactive progress scrubbers, Skip Forward 10s (`goforward.10`), Skip Backward 10s (`gobackward.10`), and live `elapsed / total` timestamps.
- Direct Hot Corner File Drop: Dragging files directly onto the hot corner assigned to Stash Shelf immediately adds them to the shelf with tactile detents and audio feedback.
- Hot Corner Utility Satellite Controls: Added quick satellite micro-buttons for Keep Awake (Indefinite toggle & turn off), Stash Shelf (Open shelf drawer & clear items), and Scratchpad (Open note drawer & copy notes).
- Edge Bar Utility Cards: Replaced meaningless 0-100% volume-style tracks with dedicated interactive preview cards for Scratchpad, Stash Shelf, and stepped presets (OFF, 15m, 30m, 1h, 2h, ∞) for Caffeine / Keep Awake.

### Changed
- Automatic Utility Panel Activation: Assigning any corner or edge to Scratchpad or Stash Shelf automatically ensures the underlying overlay panels exist and activate without manual configuration friction.

### Fixed
- Live Physical Brightness & Volume Hardware Sync: Eliminated split-brain caching where physical Mac keyboard adjustments (e.g. lowering brightness from 100% to 80% with F1/F2 keys) were ignored by hot corner dials. Calling `getValue(for: .brightness)` now queries hardware directly, accompanied by a 1.5s background sync and immediate sync on corner/edge hover and dwell.
- Mute & Silent Sync: Real-time CoreAudio mute and volume reflection on corner dials and edge bars during rapid physical key presses.

---

## [2.14.0] - 2026-11-11

### Added
- Split-Sidebar Settings Window (`880x640`): Redesigned Settings into an 8-category macOS Sequoia sidebar layout (`SettingsView`) with live sidebar badges, master switch header, and grouped `SettingsCard` sections across all tabs.
- Interactive Desktop Map & `AppPickerHelper` (`HotCornersTab`): Clickable 4-corner + edge + drawer screen diagram, per-app profile enable toggle, Running Applications dropdown, and `/Applications` NSOpenPanel picker.
- Interactive Liquid Glass Studio (`AppearanceTab`): Live Midnight/Daylight corner dial preview supporting corner switching, action selection, direct arc scrubbing with haptics, and synchronized Light/Dark theme override (`.macStashTheme`).
- General Modules Matrix & Defaults (`GeneralTab`): 6-tile live status grid with quick toggles, Default Keep Awake Duration selector, and passive foreground permission checks.
- Display Max Clamp & Presets (`DisplaysTab`), Pomodoro Focus Ring Hero & Mode Switcher (`PomodoroTab`), Interactive Keycap Shortcut Recorders & `ShortcutValidator` conflict audit (`ShortcutsTab`), and Sparkle 2 status badges + JSON export banners (`AboutTab`).
- Menu Bar Control Center (`MenuBarExtraView`), Rich Markdown Renderer (`UserGuideView`), and Vector `OnboardingView` with inline language switching and live permission badges.
- Per-Widget Configuration (`WidgetConfigSheet`): Customize Weather city (Open-Meteo geocoding) & °C/°F units, Clock analog/digital/flip style, seconds, 24h format & timezone, Date flags, System Stats CPU/RAM/battery sensors, Pomodoro intervals, and Bookmarks CRUD.
- Adaptive Light/Dark `LiquidGlassMaterial` & `SideDockGlassBackdrop` glass layers across all floating overlays and widgets.

### Changed
- Persistent Second Dock Hosting (`SideDockRootWrapper`): Prevents live widgets from resetting timer/scroll/state when running apps change, and adds smooth 1:1 mouse-screen floating dock dragging (`beginFloatingDrag`/`updateFloatingDrag`/`endFloatingDrag`).
- Dynamic Cursor Palette: Added per-sector progress rings and hover + two-finger scroll scrubbing (`PaletteScrollInterceptor`).
- Stash Shelf & Scratchpad: Unified padding, search filter (`>= 4` items), clipboard paste, hover action buttons, double-click open, and Send-to-Stash transfer.
- Efficiency: Gated `NowPlayingManager` 30fps beat visualizer while overlays are closed and reduced idle `AudioManager` polling to `2.5s`.

### Fixed
- Symmetric Vertical Edge Triggers (`ScreenManager` & `CornerGeometry`): Resolved reversed Left/Right edge dwell timers, hide timers, and outside-click dismissal so Left Edge Slider and Right Edge Drawer work reliably.
- `AppState` Synchronization: Eliminated split-brain drift between `@Published settings` and mirrored runtime properties (`isEnabled`, `dialRadiusPoints`, `edgeSliderPosition`, `drawerEdgePosition`, `hapticIntensity`, brightness min/max clamps).
- Accurate Delta CPU & EventKit Reactivity: Switched `SystemStatsWidget` to `CPUTickSample.deltaPercent` real delta tick utilization and added `EKEventStoreChanged` refresh observers for Calendar & Reminders widgets.
- Edge Trigger Reveal/Hover Logic: Updated `EdgeTriggerManager` to `NSEvent.mouseLocation` and decoupled `autoHide` from `hideOnWindowHover` / `hideInFullscreen`.

---

## [2.13.1] - 2026-11-10

### Fixed
- Settings Window Layout Clipping: Expanded NSWindow content rect to 760x620 with resizable style mask matching SwiftUI content frame, eliminating edge-clipping of leading characters, buttons, and the About tab.
- Second Dock Settings Lost Content: Removed redundant nested ScrollView inside DockSettingsTabView, resolving content jump, viewport clipping, and blank void areas.
- Localization Key Fallbacks: Synchronized all 98 runtime localization keys into LocalizationService catalog, resolving raw key strings across Menu Bar Extra (keepAwake, stash, notes, hideDock, checkForUpdates) and Second Dock settings.
- Tab Bar Label Truncation: Streamlined tab bar labels and applied adaptive scaling with minimum scale factor, ensuring all 8 settings tabs fit cleanly without truncation in English and Vietnamese.

---

## [2.13.0] - 2026-11-10

### Added
- Modular Feature Architecture: Every major MacStash capability (Corner Dials, Edge Sliders, Stash Shelf, Quick Scratchpad, Second Dock, Cursor Radial Palette, Pomodoro Timer, Keep Awake) now features independent user-controllable toggles.
- Configurable Screen Edge Placements: Users can now customize the screen edge for Edge Sliders (Left Edge or Right Edge) and Drawer Utilities (Left Edge or Right Edge) with automatic collision avoidance and symmetrical spring animations.
- Second Dock Complete Localization: Added full bilingual localization (English and Vietnamese) for Second Dock settings tab, widget gallery, profile manager, and backdrop selector.
- Onboarding Redesign: Upgraded the first-launch onboarding experience with complete English and Vietnamese localization and interactive permission check indicators.

### Changed
- Default Feature States: Left Edge Bar Shelf (Stash Drop Shelf) and Quick Scratchpad are now disabled by default to keep the desktop completely clean and unobstructed out of the box.
- Expanded Settings Window: Increased settings window dimensions to 720x600 with adaptive tab bar to prevent label clipping and eliminate scroll collisions across languages.

### Fixed
- Text Jitter and Typography Polish: Applied monospacedDigit across numeric readouts, sliders, and timers in Settings and Corner Dials to eliminate horizontal text jitter during adjustments.
- Eliminated Hardcoded Strings: Removed hardcoded language ternaries and raw strings across HotCornersTab, AppearanceTab, ShortcutsTab, AboutTab, CornerDialView, and MenuBarExtraView into String Catalog.
- User Guide Markdown Formatting: Upgraded UserGuideView to natively parse and render Markdown headings, bold text, bullet points, and code spans cleanly.

---

## [2.12.0] - 2026-11-10

### Added
- Hot Corner Screen Target Selection: Users can now choose whether hot corners activate on the built-in Mac screen only, external displays only, or across all displays (defaults to built-in Mac screen).
- Second Dock Applications & Items Management: Added an item manager section in Settings to add custom apps from `/Applications`, reorder apps and widgets, and add separators.

### Fixed
- Shelf and Scratchpad Auto-Dismiss on Mouse Exit: Restored continuous cursor tracking timer, fixed false active drop target state, and integrated native AppKit mouse tracking areas so Stash Shelf and Quick Scratchpad automatically and smoothly dismiss when the mouse leaves the drawer zone (unless explicitly pinned).
- Second Dock Interactivity: Resolved mouse click hit-testing in `SideDockHostingView` and enabled `acceptsFirstMouse` on the non-activating floating panel, making all dock buttons, app icons, widgets, and menus instantly responsive.
- Second Dock Default Apps: Fixed ability to delete and edit default apps (Safari, Terminal) via on-dock context menu and via the Settings item manager, and corrected the default application bundle path.
- Stash Shelf Drag-Out & File Copy: Fixed dragging files out from Stash Shelf to Finder/Desktop by registering native `UTType.item` file representations, made the entire card row draggable, and updated the copy button to copy actual file objects (`NSURL`, `NSFilenamesPboardType`) to the clipboard ready for pasting in Finder.
- Quick Scratchpad Keyboard Shortcuts: Added native macOS Edit menu in `AppDelegate` and key equivalent dispatch in `MacStashInteractivePanel`, restoring standard shortcuts (Command+A, Command+C, Command+V, Command+X, Command+Z, Shift+Command+Z) in Scratchpad text editor.

---

## [2.11.1] - 2026-11-09

### Added
- Phase 2 Live Widgets Expansion: Added 6 new local utility widgets bringing the built-in library to 16 widgets: Clipboard History (auto-updating local pasteboard monitor with quick copy), Quick Note (instant dock scratchpad with word counter), Screenshot Launcher (one-click area, full-screen, and screen recorder tools), Color Picker (system `NSColorSampler` with HEX/RGB copy), Unit Converter (offline conversion for length, temperature, weight, and currency reference rates), and Bookmarks (instant web launchers).
- Profile Export & Import: Added complete `.sidedock-profile` JSON export and import capabilities (`DockProfileTransferService`), enabling users to share, migrate, and backup customized dock workspaces with automatic ID collision protection.
- Reserve Dock Space: Integrated accessibility window geometry coordinator (`ReserveSpaceManager`) that automatically repositions and resizes frontmost non-desktop application windows when fixed dock layouts are active.
- Multi-Display Target Selection: Added target monitor picker in Settings allowing the dock to bind to specific external displays or dynamically follow the active screen.
- Vertical Dock Orientation: Added vertical scrollable layout support for Fixed Left and Fixed Right placements with responsive drag handles and dividers.
- Fullscreen Auto-Hide & Reveal: Added fullscreen app detection with customizable dwell edge reveal and hover fadeout (0.15 alpha).

---

## [2.11.0] - 2026-11-09

### Added
- Second Dock (Auxiliary Live Widget & Application Dock): Introduced a customizable auxiliary dock running alongside macOS native Dock without interception or overlap, supporting both Fixed Bottom (docked above native Dock with >= 0px clearance) and Floating window layouts.
- Live Widget Framework & Registry: Standardized `DockWidget` architecture powering 10 local live widgets: Clock (digital, analog, flip), Date (untruncated month and weekday), Weather (Open-Meteo offline-first weather without mandatory GPS), Now Playing (Apple Music & Spotify controller with freshness TTL), Calendar (next upcoming event with countdown and meeting join buttons), Reminders (upcoming checklist with fast toggle and task addition), System Stats (CPU, RAM, battery metrics via kernel mach APIs and IOKit), Pomodoro timer, Search bar (instant Spotlight launcher), and File Shelf (drag-and-drop holding tray).
- Multi-Profile Dock Management: Switch between up to 8 independent dock workspaces (Default, Focus, Coding, Media) via built-in switcher or hotkeys, with real-time profile duplicate, rename, and isolation.
- Glass Backdrop Themes: System-adaptive Light Glass, Dark Glass, Liquid Glass, and Clear frameless visual appearances with customizable scale, tile spacing, and edge offsets.
- Click Pass-Through & Edge Auto-Hide: Native non-activating `NSPanel` (`.canJoinAllSpaces`) that does not steal focus, passes clicks on empty/transparent regions directly to underlying windows, and supports proximity auto-hide with 0.0-3.0s configurable reveal delay.

---

## [2.10.0] - 2026-11-09

### Added
- Flush Corner Dial Alignment: Anchored all 4 corner dials flush against the physical monitor corners with zero offset, directing window shadow padding exclusively towards the display interior.
- Stash Shelf Local Disk Persistence: Added persistent JSON storage (`StashShelfStorage`) preserving stashed files, links, and snippets across reboots and app updates.
- Drawer Pinning & Clear Undo: Added Pin toggle buttons to both Stash Shelf and Scratchpad headers to keep drawers open during multi-window workflows, plus instant Undo recovery for cleared items.
- High-DPI Retina Icon Cache: Upgraded `StashIconCache` with high-resolution 2x backing bitmap representations for crystal-clear icon rendering on Retina displays.
- Scratchpad Debounce & Zero-Allocation Counter: Optimized text saving with a 400ms debounce to eliminate main-thread disk I/O freezes, and replaced array-allocating string splits with an O(N) zero-allocation scalar word counter.
- Left Edge Extreme Dwell Trigger: Calibrated left edge activation to match the precision behavior of Right Edge Bar — requires pushing the cursor flush against the physical left screen edge with dwell detection before sliding open.

### Changed
- Zero-Obtrusion Left Edge: Removed the persistent thin peek handle along the left screen border, allowing 100% unobstructed clicks and interactions with underlying background applications and left-docked panels.

### Fixed
- Eliminated Ghost Corner Dwell Pop: Re-verified cursor position strictly against hot corner sensitivity radius upon dwell timer completion, preventing dials from popping open after the cursor has left the corner.
- Background Application Click Pass-Through: Throttled mouse tracking events to eliminate task churn, and scoped corner panel hit testing to within dial radius + 5pt so transparent window margins pass all mouse clicks through to underlying apps.
- Left Drawer Hit-Testing & Window Clipping: Expanded left edge NSPanel to 410pt and aligned hit-testing bounds to 352pt (Shelf) and 382pt (Scratchpad), fixing unclickable buttons on the right edge of drawers.
- Direct Image Drops: Added support for dropping raw image representations (TIFF/PNG from browsers and screenshots) directly onto Stash Shelf.

---

## [2.9.9] - 2026-11-09

### Added
- Tactical HUD Precision Instrument Hub: Re-engineered Corner Dial center action hubs with studio-grade optical glass bezels, multi-color hierarchical SF Symbols, and precision micro-typography with tabular digits.
- Inner Concentric Guide Ring: Introduced a laser-etched concentric guide arc framing the center hub into the radial dial, unifying radial perspective across all 4 quadrants.

### Fixed
- Stash Shelf Auto-Dismiss on Mouse Exit: Implemented continuous boundary monitoring in `ScreenManager` that automatically schedules a smooth auto-close timer when the cursor exits the left shelf drawer into the workspace, while safely preserving openness during active drag-and-drop operations.
- Multi-Monitor Menu Bar Popover Screen Targeting: Fixed AppKit bug where clicking the menu bar app icon on a secondary/Mac screen mistakenly dropped down the popover on the external monitor. Ensured anchor windows are strictly created on the clicked monitor coordinate space with post-presentation bounding verification.
- Radial Dial Mathematical Symmetry & OCD Balance: Re-aligned the central hub along the exact 45° diagonal axis of symmetry, maintaining uniform clearance to both adjacent screen borders (19pt) and balanced distance to the arc track.
- Symmetrical 4-Quadrant Tick Marks: Upgraded dial tick count to 21 with major indicator lines placed symmetrically at 0%, 25%, 50%, 75%, and 100%, and removed rogue white meniscus tick artifacts.

---

## [2.9.8] - 2026-11-09

### Fixed
- Fixed Right Edge Bar not opening on multi-monitor / external displays: Eliminated per-instance dwell timer cancellation in `ScreenManager` cursor tracking, allowing the extreme edge dwell detector to inspect all screens and schedule dwell without non-candidate displays immediately cancelling it.
- Fixed boundary clipping on physical screen edges: Replaced open-interval `CGRect.contains` check with an inclusive boundary test (`x >= maxX - 2.5 && x <= maxX + 1.0`), guaranteeing that cursors pushed directly to `maxX` on external displays are reliably detected.
- Per-display Right Edge Bar activation: Scoped edge slider expansion and hit-testing interactivity strictly to the active target display (`appState.activeDisplayID`), ensuring edge panels on other connected displays stay idle without intercepting underlying application clicks.
- Improved multi-display outer boundary geometry: Enhanced `isOuterRightEdge` and `isOuterLeftEdge` in `CornerGeometry` to use robust interval overlap checks that reliably handle vertically offset or differently sized external displays.

---

## [2.9.7] - 2026-11-09

### Added
- The Liquid Docking Bay (Stash Shelf): Elevated the left-edge drop shelf with interactive liquid ripple aura on file hover, frosted glass item tiles with 3D hover lift, and circular glass micro-action pills.
- Drag-and-Drop Drop Target Feedback: Added animated drop indicator banner when dragging files over populated shelf items and expanded dropped type recognition to support legacy file lists and string URLs.
- Bidirectional Shake-to-Summon Gesture: Upgraded shake detection to monitor both horizontal and vertical mouse direction reversals with a responsive 12pt threshold and 0.75s window.

### Fixed
- Stash Shelf Performance & Lag Elimination: Replaced synchronous LaunchServices icon extraction and disk queries during SwiftUI view passes with high-performance in-memory caching (`StashIconCache`). Isolated item hover state inside dedicated `StashItemCardView` subviews to eliminate full-list view invalidations, maintaining silky-smooth 120 FPS scrolling and interaction.
- Stash Shelf Drag Latency Fix: Replaced `NSItemProvider(contentsOf:)` with `NSItemProvider(object: url as NSURL)` in `createItemProvider`, eliminating synchronous temporary file copy operations on the main thread and making dragging files out of the shelf instantaneous. Removed conflicting double-tap recognizer delays on draggable cards.
- Left-Edge Peek Handle & Hover Hit-Testing: Fixed narrow 4pt hit zone clipping that caused rapid hovering/collapsing jitter. Unified hit-test and hover bounds across `ScreenManager`, `StashShelfHostingView`, and `LeftEdgeContainerView` (44pt width, 84pt height), allowing single-click opening and rock-solid button interactions.

---

## [2.9.6] - 2026-11-09

### Added
- Apple Liquid Glass Design System: Re-architected all floating overlay panels with high-fidelity optical realism (`LiquidGlassMaterial`), featuring multi-layer frosted refraction, dual-path specular rim bevels reflecting 135° virtual light, caustic ambient color halos, and soft depth shadows.
- Sculpted Liquid Glass Radial Corner Dials: Transformed the 4 corner hot vertex dials with 3D sculpted quarter-circle glass backdrops, luminous fluid arc gauges with droplet meniscus heads, laser-etched tick marks that illuminate as liquid sweeps across them, and floating glass jewel action badges.
- Crystal Tube & Dynamic Now Playing Aura: Re-architected the vertical edge slider into a precision crystal tube with glowing fluid volume (`LiquidVerticalTrack`), and infused the Now Playing controller with dancing fluid visualizers and real-time album artwork aurora reflections.
- Floating Glass Writing Slate (Scratchpad): Refined ephemeral scratchpad drawer with translucent glass surface, glowing emerald accent rim, and floating capsule word/char counter.
- Liquid Glass Compass (Cursor Radial Palette): 4 magnetic fluid petals expanding toward cursor with surface tension on Ultrawide monitors.
- Interactive Liquid Glass Studio Stage (Preferences): Added real-time interactive preview canvas in Settings > Appearance, allowing live testing of dial radius, glass opacity, fluid scrubbing, and tactile haptic/sound detents.

---

## [2.9.5] - 2026-11-09

### Fixed
- Fixed menu bar popover overlapping the macOS menu bar: Replaced obsolete hardcoded `350pt` content size with dynamic intrinsic sizing (`updatePopoverContentSize`) computed prior to popover presentation. This anchors the popover window strictly below the status item button and ensures all content expansion flows downwards without covering the top menu bar or protruding off-screen.
- Enhanced status item click detection: Added button window frame boundary verification with margin inset to guarantee clicks on the menu bar status icon are reliably routed to the physical status button without spawning misaligned anchor panels on external displays.

---

## [2.9.4] - 2026-11-09

### Fixed
- Fixed Right Edge Slider premature expansion: Removed hover state expansion from the 80pt slider container and tightened edge detection strictly to the physical display boundary (`<= 2.0pt`) with a 150ms intentional dwell delay, completely eliminating unintended slider popouts when moving mouse near the right margin.
- Fixed bidirectional macOS Silent / Mute synchronization: Added CoreAudio property listeners for `kAudioDevicePropertyMute` and scalar volume, alongside a 0.5s background polling synchronization to instantly reflect system-level mute changes.
- Added 1-Click Silent / Unmute toggle: Clicking the volume icon on the Right Edge Slider or the center action badge on the Bottom-Right corner dial now immediately toggles system mute/unmute with tactile haptic and audio feedback.
- Restored visual silent feedback: When muted, both the corner dial and right edge slider drop to 0 level, display a red `speaker.slash.fill` icon, and show a clear `MUTE` label.

---

## [2.9.3] - 2026-11-09

### Fixed
- Fixed corner dial swipe directions: Unified physical gesture dynamics across all 4 screen corner dials (Bottom-Right volume, Top-Right brightness, Bottom-Left timer, Top-Left keyboard brightness). Swiping fingers UP or RIGHT now consistently and intuitively increases values, while swiping DOWN or LEFT decreases values.
- Fixed radial gauge filling orientation: Corrected Bottom-Left and Top-Right radial gauges so that 0% starts at the lowest perimeter and rises upward to 100%, perfectly synchronizing visual arc filling with natural finger swiping.
- Resolved local application running state: Replaced running application in `/Applications/Stash.app` with fresh universal binary release, preventing obsolete 2.9.1 instances from exhibiting old detached hover boxes.

---

## [2.9.2] - 2026-11-09

### Fixed
- Fixed Right Edge Bar clipping on screen edge: Eliminated layout overflow from detached flyout card in media controls, restoring crisp 8pt margins and unclipped rounded borders on both left and right sides.
- Fixed glitchy floating artwork card: Replaced overflowing detached hover box with native macOS tooltips and click-to-activate gesture on album artwork.
- Streamlined Edge Media Controller to strict 50pt column width, guaranteeing zero layout shifts or rightward drift.

---

## [2.9.1] - 2026-11-09

### Fixed
- Fixed vertical centering of Right Edge Bar: Edge slider is now precisely centered on the physical screen height across all display configurations.
- Fixed buttery-smooth slide-in and slide-out animation: Kept slider content in view hierarchy so spring exit animations glide off-screen smoothly without popping out abruptly.
- Fixed reliable auto-hide when cursor departs edge: Integrated native AppKit `NSTrackingArea` with `mouseExited` callbacks and reduced expanded hit zone from 260pt to the exact 80pt slider body, ensuring instant auto-hide when moving into background applications.

---

## [2.9.0] - 2026-11-09

### Changed
- Extreme Edge Trigger & Dwell Delay for Right Edge Bar: Right Edge Slider now strictly requires the cursor to reach the physical screen edge (`x >= maxX - 3.0`) with a 180ms intentional dwell delay, completely eliminating accidental triggers when interacting with window scrollbars or controls in background applications.
- Natural Directional Scrolling for Corner Dials: Synchronized trackpad and scroll wheel vectors with macOS Natural Scrolling via `event.isDirectionInvertedFromDevice`. Swiping fingers UP or RIGHT now naturally turns up volume on Bottom-Right corner dial and adjusts values across all quadrants.
- Two-Axis Vector Projection: Added horizontal scroll delta (`scrollingDeltaX`) support across corner dials, enabling fluid two-finger lateral scrubbing along the radial arc.

### Fixed
- Fixed background application click blockage on left and right edges: Collapsed edge hosting views now strictly return nil for hit-testing and restrict peek handle hit zones to 64pt centered strips, keeping Finder sidebars, Slack workspaces, and browser scrollbars 100% responsive.
- Fixed unclickable controls on Stash Shelf: Granted Key Window capability to Stash Shelf when active, ensuring immediate first-click responses for all action buttons and enabling keyboard shortcuts (Esc to close, Space to open).
- Added Outside-Click Auto-Dismiss: Clicking anywhere outside Stash Shelf, Scratchpad, or expanded Right Edge Slider immediately collapses the overlays and returns window focus to the underlying application.
- Added Double-Click to Open: Double-clicking any file, image, or link on Stash Shelf immediately launches it in the default macOS application.

---

## [2.8.1] - 2026-11-09

### Fixed
- Fixed fatal crash on startup (`could not load resource bundle: from /Applications/Stash.app/MacStash_MacStash.bundle`): Eliminated usage of SPM's auto-generated `Bundle.module` in favor of standard macOS `Bundle.main` resource loading, preventing launch assertion failures in standalone application bundles.
- Excluded unhandled resource folder from SPM executable target to prevent unwanted bundle accessor synthesis and ensure robust code signing conformance.
- Enhanced Corner Dials first-mouse responsiveness: Ensured immediate interaction on first click across all corner dials without requiring an initial window focus click.

---

## [2.8.0] - 2026-11-07

### Added
- Shake-to-Summon Drag Gesture: Wiggling or shaking the mouse cursor back and forth while dragging any file, image, or text snippet instantly summons the Stash Shelf right where you need it with tactile haptic feedback.
- Drag Proximity Auto-Bloom: Approaching the left screen edge while holding a dragged item smoothly expands the frosted glass drop zone with zero delay.
- Non-Intrusive Edge Peek Affordance: Replaced permanent floating edge bars with an ultra-sleek, 3.5pt resting glass notch that expands into an interactive launcher only on intentional hover.
- Immediate First-Mouse Interaction: Integrated `InteractiveHostingView` and `MacStashInteractivePanel` across all floating overlays, ensuring buttons (Clear All, Copy Path, Reveal in Finder, Delete, Close) trigger reliably on the very first click without discarded activation clicks.
- Key Window Focus for Quick Scratchpad: Scratchpad now dynamically gains key window focus on summon, allowing seamless typing, text selection, and keyboard shortcuts (`Cmd+A`, `Cmd+C`, `Cmd+V`, `Cmd+Z`, `Esc`).
- Copy All Files & Total Size Metrics: Added one-click "Copy All" and live formatted total file size (`X items · Y MB`) in Stash Shelf header.

### Fixed
- Fixed background app click blockage: Floating edge overlay panels now strictly set `ignoresMouseEvents = true` when idle, eliminating all mouse interception and ensuring full interactivity in underlying macOS applications (Finder sidebar, Safari tabs, Xcode editor, Terminal).
- Fixed Stash Shelf card gesture conflicts: Separated the draggable file body (`.onDrag`) from trailing action buttons so clicking Reveal in Finder, Copy Path, or Remove works instantaneously without being swallowed by drag recognizers.

---

## [2.7.0] - 2026-11-06

---

## [2.6.0] - 2026-11-06

### Added
- Tactile Stash Drop Shelf: the core namesake feature of MacStash. A frosted glass drop shelf sliding smoothly from the left screen edge to hold files, images, links, and text snippets when dragging across spaces, displays, or apps.
- Keep Awake (Caffeine) Radial Timer: hardware power assertion engine preventing screen and system sleep with preset dial notches (15m, 30m, 1h, 2h, and Indefinite), tactile mechanical detents, and Menu Bar quick status badge.
- Quick Scratchpad Drawer: ephemeral glassmorphic notepad on the left screen edge with live word and character counters, automatic local persistence, and quick copy/clear actions.
- Cursor Radial Palette: summons floating radial dials directly centered at the mouse cursor via global shortcut (`Option + Space`) for instant control without traversing across Ultrawide or multi-monitor screens.
- Global shortcuts for Cursor Palette (`Option+Space`), Stash Shelf (`Control+Option+S`), and Scratchpad (`Control+Option+N`).

---

## [2.5.0] - 2026-11-06

### Added
- EdgeBar Action Selector in Settings: easily customize edge slider actions (Volume, Brightness, Keyboard Backlight, Pomodoro Timer, or Disabled).
- Universal Now Playing Media Controls: integrated vertical media module below Volume slider featuring live album artwork and vertical playback buttons (Previous on top, Play/Pause in middle, Next at bottom).
- Dancing Audio Waveform Visualizer: 5-bar animated audio equalizer in vibrant amber-orange gradient synchronized with playback and volume levels, smoothly resting on pause.
- Floating Track Details Tooltip: hover over album artwork to preview full track title, artist name, and album.
- Settings toggles for Now Playing Media Controls and Dancing Visualizer under Volume.

---

## [2.4.0] - 2026-11-06

### Added
- Two-finger trackpad scroll adjustment (option in Settings > Hot Corners > Interaction Gestures) to seamlessly tune volume, brightness, backlight, and Pomodoro timer without clicking and dragging.
- Instant click-to-activate corner dials across all 4 screen corners without waiting for dwell delay.
- Option to toggle outer-only corner triggering under Settings > Hot Corners (`onlyOuterCorners`), defaulted to false so every corner on multi-monitor setups works out of the box.
- Independent per-display brightness control via the right-edge vertical slider on external screens.

### Fixed
- Fixed suppressed corner dials and edge sliders on secondary screens caused by inner screen seam perimeter filtering.
- Fixed Menu Bar control popover failing to expand downwards when clicking the app icon on external displays.
- Automatic anchor window creation and cleanup when toggling the menu bar popover across different displays.

---

## [2.3.5] - 2026-11-06

### Added
- Dynamic version inspection across Settings, About tab, and localization layers.
- Automated version consistency test suite enforcing semver compliance across 6 source-of-truth locations.
- Resilient release packaging script with safe fallbacks for optional PDF generation tools.

---

## [2.3.4] - 2026-11-06

### Added
- Guaranteed Pomodoro completion notifications on macOS via UNUserNotificationCenter foreground presentation delegates.
- Audible alert chime and trackpad haptic detents upon interval completion.
- Dock icon attention bounce request when focus or break sessions finish.

---

## [2.3.1] - 2026-11-06

### Added
- Integrated satellite micro-buttons (Reset and Skip mode) directly inside the Pomodoro Corner Dial quadrant for immediate one-click actions.
- Round progression indicators with clean circular pips inside the center badge showing completed vs total intervals.
- Status bar title now retains countdown visibility while a session is paused.

### Changed
- Edge Slider is now completely hidden when idle (100% transparent and pushed off-screen with 0 pixels visible), smoothly gliding into view upon hovering near the screen edge.
- Idle Pomodoro dial arc precisely tracks the configured duration on the 60-minute dial without jumping to 100% on mouse release.

### Fixed
- Fixed gesture touch conflict on Corner Dial CenterActionBadge where clicking Play/Pause was misidentified as a radial drag, jumping session duration to 24 or 23 minutes.
- Fixed duration scrubbing in CornerDialView: drag events within radius 58 are ignored to protect the Play button, and minimum drag distance is enforced.
- Fixed Pomodoro settings synchronization where saving preferences would reset custom scrubbed minutes back to 25.

---

## [2.3.0] - 2026-11-06

### Added
- Industry-standard 1-click in-place background auto-update engine powered by Sparkle 2 (`SPUStandardUpdaterController`).
- Cryptographic update signature verification using Apple `CryptoKit` with Ed25519 (EdDSA) and automated `appcast.xml` feed synchronization.
- Release packaging pipeline producing universal distribution DMG installers and signed update ZIP archives.
- Automated GitHub Actions release workflow building universal binaries, signing archives, and publishing releases on tag pushes.
- Audio output device selector dropdown in Menu Bar extra popover for switching between connected headphones, speakers, and external displays.
- Quick mute toggle button integrated directly into the Menu Bar speaker icon and Corner Dial center badge.
- Multi-monitor brightness controls in Menu Bar extra popover displaying independent sliders, monitor names, and device icons.
- Persistent display brightness profiles saving user brightness levels and hardware control methods per display UUID.
- Application Profiles management in Settings > Hot Corners allowing custom corner and edge control mappings per app.
- Edge Sliders right-edge gesture slider with outer screen boundary geometry and pass-through hit testing.
- Dynamic global hotkey parser and real-time conflict detection against macOS system reserved combinations.
- Comprehensive JSON backup and restore capturing both application preferences and custom application profiles.

### Changed
- Migrated deprecated AudioHardwareService APIs to modern CoreAudio AudioObject APIs with zero compiler warnings.
- Cleaned obsolete toggle dock shortcut references and synchronized string catalogs across English and Vietnamese.

### Fixed
- Fixed Swift 6 strict concurrency compiler warnings across AppearanceManager, SystemPermissionService, and AutoUpdateManager.
- Fixed Volume dial center badge to display MUTE indicator and toggle mute state upon tap.
- Fixed unlocalized Active Method label in DisplaysTab.
