# Yapper: Architecture and Design Notes

This is the development log for Yapper. It covers the decisions behind each module, what was rejected and why, what is verified and what is not, and the manual test checklist. For an overview and build instructions, see the [README](../README.md).

## Status
Local macOS menu-bar app with strictly on-device transcription and formatting. This document is the source of truth for design decisions; revise it when they change.

## Approved shortcut change (implemented, see Shortcut slice)
The push-to-talk gesture is **hold any key combination the user records** (default fn (Globe) + Shift), replacing an earlier Carbon hot-key shortcut and, later, a modifier-only, listen-only design. A Core Graphics event tap sees modifier changes and key down/up events; it compares key codes and modifier flags with the configured shortcut and never reads characters. With Accessibility it is an active HID-level tap that swallows the shortcut's own ordinary keys while the shortcut is held (so fn + N does not also open Notification Center); without it, it only listens. Require Input Monitoring permission, show status clearly, and request permissions only after an explicit user action in the menu. Do not activate the tap without permission. Test the state machines through an injected event source; real hardware behavior and permission UX require manual verification.

## Goal
Build a small native macOS menu-bar app that lets the user invoke a global shortcut, dictate speech, and insert the resulting transcript into the currently focused application. Audio must not be sent to a server.

## Non-goals for the prototype
- Accounts, cloud backend, sync, billing, or analytics
- AI rewriting, style transfer, app-aware context, or custom vocabulary UI
- Persistent audio or transcript history
- Windows or mobile support
- Multiple speech-engine implementations before the first end-to-end path works

## Platform and technology
- Native macOS app using Swift, SwiftUI for app/settings UI, and AppKit where macOS integration requires it.
- Use Apple system frameworks for microphone capture, speech recognition, global shortcut handling, and text insertion.
- Evaluate Apple's modern SpeechAnalyzer/Transcriber API on the target macOS version. Keep the speech capability behind an app-owned protocol. If availability or reliability blocks the prototype, use Apple's SFSpeechRecognizer only when `supportsOnDeviceRecognition` is true and set the request to require on-device recognition. Never silently fall back to network transcription.
- Set the deployment target after confirming the chosen speech API and the user's intended macOS compatibility. Initial development/testing is on the user's macOS 26.6.2 machine.

## Architecture
Keep a single app target with small, cohesive modules and explicit boundaries. Avoid premature microservices, plugin systems, generic frameworks, and unnecessary dependencies.

### Modules and responsibilities
1. **AppShell** — app lifecycle, menu-bar entry point, composition root, dependency wiring.
2. **Dictation** — state machine and use case coordinating idle → recording → transcribing → completed/failed/cancelled.
3. **AudioCapture** — microphone permission, audio session/capture lifecycle, audio buffer or temporary-file ownership; no speech-recognition policy.
4. **SpeechTranscription** — protocol plus Apple Speech implementation; reports availability and typed errors; enforces on-device-only behavior.
5. **Shortcut** — hold-a-key-combination push-to-talk (default fn (Globe) + Shift): Core Graphics key event tap gated by Input Monitoring, filtering (swallows the shortcut's keys) with Accessibility, listen-only without; emits paired press/release events. No dependency (see Shortcut slice).
6. **TextInsertion** — deliver completed text to the focused app via a clearly isolated pasteboard/accessibility adapter. Request and explain Accessibility permissions; do not inspect surrounding app text.
7. **Preferences** — persist only user settings (locale, modes, the push-to-talk shortcut; optional launch-at-login later); use platform storage and avoid storing audio/transcripts.
8. **StatusUI** — recording/transcribing/error feedback and basic settings. UI observes state; it does not own audio or speech logic.

### Dependency direction
`AppShell` wires concrete adapters into `Dictation`. `Dictation` depends on protocols for capture, transcription, and insertion. Platform adapters depend on Apple frameworks. UI sends user intents to the coordinator and renders observable state. Keep protocol surfaces small and driven by real seams; do not create interfaces for every type.

## Core behavior
1. User grants microphone and speech-recognition permissions with clear explanations.
2. Shortcut press starts capture and visible recording feedback.
3. Shortcut release stops capture and finalizes the recording.
4. Audio is transcribed on-device only. Unsupported locale, unavailable model/service, denied permission, and recognizer errors are surfaced clearly; no network fallback.
5. On successful non-empty transcription, insert text into the previously focused application.
6. Cancellation, empty audio, app focus changes, insertion failure, and repeated shortcut events are handled without leaving capture active or losing the UI state.
7. Raw audio and transcript are discarded after insertion or failure; no history in the first version. Exception: with Audio output enabled, the exported `.m4a` is kept in the temp folder for up to 24 h (see Audio output).

## Quality and engineering practices
- Keep business coordination testable without microphone, OS permissions, or UI.
- Use Swift concurrency deliberately; isolate UI state to `@MainActor`; define cancellation and resource cleanup explicitly.
- Prefer value types for domain state and typed errors over stringly typed status/error handling.
- Add tests around observable behavior, state transitions, and failure cases. Use hardware/manual checks only for OS integration seams.
- Do not over-mock platform behavior; test app-owned logic with fakes and verify platform adapters through focused integration/manual checks.
- Add only dependencies that solve a demonstrated platform gap; record the reason and license.
- Keep privacy claims precise: app code must require on-device recognition and must not upload audio, while documenting any Apple system behavior relevant to the selected API.
- Add formatting/lint tooling only after checking available Swift tooling and selecting a compatible configuration; do not add a noisy or redundant toolchain.

## Delivery workflow
1. **Plan (current):** agree on scope, platform, privacy, and architecture; keep this file updated.
2. **Scaffold:** inspect installed Xcode/Swift tooling, create the minimal app/project structure, domain types, protocols, and empty function signatures only. No production behavior in this phase. Build the empty scaffold to catch project/configuration issues.
3. **Implement:** one vertical module/slice at a time. For each behavior, write a focused failing test first, run it to confirm the expected failure, implement the smallest change, rerun the test and relevant suite, then refactor while green. Start with dictation coordination/state transitions, then speech, capture, shortcut, insertion, and UI integration.
4. **Verify:** run the full test suite and configured formatter/linter/build checks after each meaningful slice. Resolve real compiler/test/lint failures before moving to the next module. Manually verify permissions, offline behavior, shortcut, and insertion in a second app.

## First milestone / acceptance criteria
- A native macOS menu-bar app launches and exposes clear status.
- A configurable or documented prototype shortcut starts and stops dictation.
- Microphone capture and transcription complete using on-device recognition only.
- Text is inserted into a focused text field in another app, or a clear actionable error is shown.
- Permissions denied, unsupported on-device locale, cancellation, and transcription failure leave the app in a recoverable state.
- Tests cover the coordinator's primary transitions and key failure paths; build succeeds with no unexplained warnings.
- No backend, network transcription, persistent audio, or transcript-history feature is present.

## Verified during scaffold
- Tooling: Xcode 27.0 (27A266a), Swift 6.4, macOS 27.0 SDK, host macOS 26.6.2. `swift format` ships in the Xcode toolchain; SwiftLint/xcodegen/tuist are not installed.
- Speech API: `SpeechAnalyzer`, `SpeechTranscriber`, and `AssetInventory` exist in the SDK, annotated `@available(anyAppleOS 26, *)`, including `analyzeSequence(from: AVAudioFile)`. Scaffold targets SpeechAnalyzer with deployment target **macOS 26.0**. Runtime findings are in the Speech slice section.
- Project: hand-written Xcode project (`objectVersion 77`, file-system synchronized groups), app target + hosted Swift Testing target, shared `Yapper` scheme, Swift 6 language mode. Not sandboxed (text insertion into other apps); hardened runtime with audio-input entitlement.
- Lint/format: `swift format lint --strict` with repo `.swift-format` (4-space indent, 120 columns). No extra dependency.
- Capture hands the transcriber a temporary audio file (`CapturedAudio`), discarded after each session.
- Build output must live outside `~/Desktop` (File Provider adds xattrs that make codesign fail). Use the default DerivedData or `-derivedDataPath ~/Library/Developer/Xcode/DerivedData/<name>`.

## Dictation slice (implemented, test-first)
- `DictationCoordinator` covered by 19 Swift Testing cases using in-memory fakes (`YapperTests/Support/DictationTestDoubles.swift`).
- Semantics: `completed`/`failed`/`cancelled` are the last outcome, not a lock; a new `start()` is allowed from any inactive state (`DictationState.isActive` = recording or transcribing). Press while active, release while not recording, and cancel while inactive are ignored.
- Insertion target is captured at start; no target fails with `.noInsertionTarget` before the mic opens. Accessibility not trusted fails with `.textInsertion(.accessibilityPermissionDenied)` before the target check and before the mic opens (never prompts). Whitespace-only transcripts fail with `.emptyTranscript`.
- Captured audio is discarded after every transcription attempt (success, failure, cancel) before the terminal state is published.
- Cancel during transcription drops the result (no insertion), even if the transcriber later errors.
- Contract for AppShell: await each `handle(_:)` call before the next shortcut event (serialize events).

### Open design issues (resolve before/with the relevant slice)
- `start()` sets `.recording` only after `startCapture()` returns, so a release arriving during that await is ignored. Safe only while events are serialized; a `.starting` state or deferred release is needed if not. (Resolved for shortcut input by `ShortcutEventDispatcher`, which queues the release until `start()` returns; covered by a test with the real coordinator.)
- Cancel during transcription does not stop the transcriber's work; it only drops the result. Real cancellation needs the coordinator to own a `Task` and the adapter to honor cooperative cancellation (`TranscriptionError.cancelled`).
- If `stopCapture()` throws, the capture adapter must guarantee it released the microphone; the coordinator does not call `cancelCapture()` in that path. (Resolved in the AudioCapture slice: `MicrophoneCapture.stopCapture()` releases the input and deletes the file before throwing.)
- `startCapture()` fails with `.permissionDenied` when microphone permission is `.notDetermined`, so the prompt never appears mid-press. AppShell/StatusUI must call `requestPermission()` up front (onboarding) and use `permissionStatus()` to tell "not asked yet" from "denied" when showing the error.
- `prepare(for:)`/`availability(for:)` are not used by the coordinator; AppComposition owns readiness and the user-confirmed download (see AppShell slice). The coordinator does not block recording when the model is missing; transcription then fails with `.modelUnavailable` and the menu offers the download.

## Speech slice (implemented, test-first)
- `SpeechAnalyzerMapping` (pure): asset status -> `TranscriptionAvailability`, framework errors -> `TranscriptionError`, final segments -> `Transcript`. 13 unit tests.
- `SpeechAnalyzerTranscriber` (adapter): `SpeechTranscriber` with no volatile results/alternatives/attributes, `SpeechAnalyzer.analyzeSequence(from: AVAudioFile)` + `finalizeAndFinish(through:)`, results collected in a child task. 11 integration tests against the real framework; model-dependent ones run only when the locale is already installed. Audio fixtures are generated locally (`/usr/bin/say`, silent/zero-frame WAV); no microphone, no network audio.
- Policy: `availability(for:)` and `transcribe` never download. Only `prepare(for:)` calls `AssetInventory.assetInstallationRequest` + `downloadAndInstall()`, and only when availability is `.modelNotInstalled`. UI must get user opt-in before calling `prepare` (it can download models from Apple).
- Error mapping: `CancellationError` -> `.cancelled`; SFSpeechError `cannotAllocateUnsupportedLocale` -> `.unsupportedLocale`; `noModel`/`assetLocaleNotAllocated`/`tooManyAssetLocalesAllocated` -> `.modelUnavailable`; anything else (incl. unreadable file) -> `.recognitionFailed(description)`.
- Cancellation: cancelling the calling task forwards to `cancelAndFinishNow()` and cancels the collector; verified by a test (and a mutation check: without forwarding the test fails).

### Verified at runtime (host macOS 26.6.2, Xcode 27 SDK, deployment 26.0)
- `SpeechTranscriber.isAvailable == true`; 30 supported locales (de, en, es, fr, it, ja, ko, pt, yue, zh variants). `maximumReservedLocales == 5`.
- Installed before this work: en-AU/CA/GB/IE/IN/NZ/SG/US/ZA. Unsupported identifiers (`xx_YY`, `tlh`) resolve to nil / `.unsupported`; reserving one throws SFSpeechError 15.
- `AssetInventory.status(forModules:)` reports `.supported` (not `.installed`) for a locale listed in `installedLocales` until the process reserves it, yet analysis works without reserving. Hence availability treats "in `installedLocales`" as ready. Reservations from unbundled CLI probes did not persist across processes.
- Real transcription of locally synthesized speech works: en_AU and en_US, 22.05 kHz AIFF from `say`, ~0.4 s for 4 s audio, ~1.5 s for 42 s audio. Final results arrive as sentence segments with leading spaces.
- No speech-recognition permission prompt or error occurred for SpeechAnalyzer in a CLI probe or the hosted test app. Not yet checked: behaviour in a signed app launched outside Xcode, and whether `NSSpeechRecognitionUsageDescription` is still needed. `TranscriptionError.permissionDenied` is currently never produced by this adapter.
- Silence (2 s) -> zero results. Zero-frame file: `analyzeSequence` returns nil and the results sequence never finishes even after `cancelAndFinishNow()` (hang). Adapter short-circuits zero-frame files to an empty transcript.
- `SpeechAnalyzer` does not react to Swift task cancellation by itself; explicit forwarding is required.
- `AssetInstallationRequest.progress.totalUnitCount` is 0 right after creation even when a download is needed. Do not use it to decide whether a download will happen; check availability first.

### Not verified / limitations
- Offline operation: not tested with networking disabled. Analysis ran locally with assets already present, but "fully offline" is unproven, and first use of a locale needs a model download from Apple.
- `prepare(for:)` download path is untested by automation (would download models). Needs a manual, user-approved run.
- Microphone-captured audio not yet exercised end to end; capture-format audio (48 kHz stereo, via the capture pipeline) from synthetic TTS is verified. Accuracy on real voices unknown.
- Probe side effect: an aborted `downloadAndInstall()` for fr_FR during probing still completed system-side; fr-BE/CA/CH/FR assets are now installed. There is no app-level uninstall API; the system manages these assets.
- Readiness UX decided: AppComposition checks `availability` at start and whenever the menu opens; `prepare` runs only after a two-step user confirmation (see AppShell slice).

## AudioCapture slice (implemented, test-first)
- `MicrophoneCapture` (actor, replaces the `AVAudioEngineCapture` scaffold; same `AudioCapturing` contract, coordinator unchanged). Injected: `MicrophoneAuthorizing` (real: `SystemMicrophoneAuthorization`, `AVCaptureDevice` audio TCC), `AudioInputSource` (real: `AudioEngineInput`), recordings directory (default `$TMPDIR/Yapper-Recordings/`).
- `AudioEngineInput`: fresh `AVAudioEngine` per session, tap on input bus 0 in the device's native format; 0 channels / 0 Hz -> `.noInputDevice`; `engine.start()` errors -> `.engineFailed(description)`.
- `RecordingFile`: one CAF per session (`recording-<UUID>.caf`), written from the tap thread under a `Mutex`; write errors are kept and reported by `finish()` as `.storageFailed`. Duration = frames / sample rate.
- Lifecycle guarantees (unit-tested with `FakeAudioInput`, generated buffers, temp directories): start requires `.authorized` and never prompts; start while capturing -> `.alreadyCapturing`; stop/cancel when idle -> `.notCapturing` / no-op; any start failure releases the input and deletes the file; stop always releases the input, and on write failure deletes the file; cancel releases and deletes; `discard` deletes only files this instance returned; leftover `recording-*.caf` from a crashed run are deleted on init. New error case: `AudioCaptureError.storageFailed(String)`.
- Tests: 15 lifecycle (`MicrophoneCaptureTests`), 5 file (`RecordingFileTests`), 1 permission mapping, 1 integration (`CapturedAudioTranscriptionTests`: synthesized speech converted to 48 kHz stereo Float32, delivered in 4096-frame chunks through capture, transcribed by the real SpeechAnalyzer from the temp CAF; no microphone).
- Hardware (opt-in, not run by automation): `MicrophoneHardwareTests` is skipped unless `TEST_RUNNER_YAPPER_MICROPHONE_TESTS=1` is set for `xcodebuild test` (env forwarding verified with a throwaway probe). It requests mic permission (prompt on first run), records ~1 s from the default input, and plays `say` through the speakers to check mic -> file -> transcript.

### Not verified / limitations
- `AudioEngineInput` and `SystemMicrophoneAuthorization.request()` have never run against real hardware/TCC. Needs the user-triggered hardware test plus a manual check in the signed app.
- Device changes mid-recording (`AVAudioEngineConfigurationChange`, unplugged/switched input) are not handled; the engine stops delivering and the partial recording is kept.
- Whether AVAudioEngine on macOS delivers silence or fails when permission is revoked mid-session is unknown; the permission check happens only at start.
- Files are plain CAF in `$TMPDIR` (not encrypted); privacy relies on immediate deletion and crash-leftover cleanup.

## Shortcut slice: hold any key combination, default fn (Globe) + Shift (implemented, test-first)
Replaces the earlier Carbon `RegisterEventHotKey` shortcut (control-option-command-F19). Carbon cannot fire on modifier-only combinations, so the user approved an event tap plus Input Monitoring. The Carbon registrar, mapping, validation, `DictationShortcut`, and their tests were deleted; no second shortcut path remains.

The first configurable version (below, "Superseded") allowed modifier chords only and never swallowed anything. User feedback (15 Dec): the shortcut must be any combination of held keys (fn + N, Control + Option + Space, F5, Right Option, A + S, fn + Shift + K), and fn + N opened Notification Center because the tap only listened. This section describes the rework.

### Model (decided)
- `KeyCode`: a virtual key code (`kVK_*`, layout-independent position). `isRecordable` excludes modifier codes, Caps Lock (a toggle) and Esc (reserved for cancel).
- `ModifierKey`: fn plus left and right Control, Option, Shift and Command. Left and right are different keys, so Right Option alone can dictate while Left Option keeps typing ⌥ characters. The unprefixed cases (`control`, `option`, `shift`, `command`) are the left keys and keep the raw values older builds stored. Behaviour change: the default fn + Shift now means fn + left Shift (right Shift no longer triggers it).
- `KeyChord`: `modifiers: Set<ModifierKey>` + `keys: Set<KeyCode>`. Used both for "held now" and for a shortcut's keys. `apply(KeyInput)` updates held state; `keycaps` / `displayName` order modifiers fn, ⌃, ⌥, ⇧, ⌘ (left before right), then ordinary keys in `KeyNames` order.
- `KeyNames`: pure table, key code -> name ("N", "Space", "F5", "←", "Return", "Keypad 5", ...), printable flag, display order. Not layout-aware: letters are named by their US keycap. Unknown codes are "Key <n>". Modifier names/symbols are on `ModifierKey` ("Right Option" / "Right ⌥").
- `PushToTalkShortcut`: a validated `KeyChord`, non-empty, recordable keys only. No other rule (the old "at least two keys, or fn alone" is gone). `isSinglePrintableKey` drives an inline warning. Codable as `{"modifiers":["fn","shift"],"keys":[45]}`; the old plain array `["fn","shift"]` decodes as the same (left) modifiers with no keys, so stored values migrate transparently and are re-saved in the new form on the next save. Invalid data throws and `AppPreferences` falls back to the default without losing other settings.

### Matching rule (decided, `PushToTalkGesture`)
- Press once when the held modifiers are exactly the shortcut's modifiers and every ordinary key of the shortcut is down. A larger modifier chord (an app's ⌃⌥⌘ shortcut) never fires a ⌃⌥ push-to-talk, and Shift + F5 never fires F5.
- Ordinary keys outside the shortcut do not block a press. Reason: key-ups can go unseen (Secure Input hides key events from taps; Tab into a password field is enough), and a stale "held" key must not disable push-to-talk until that key is pressed again.
- Once pressed, extra keys (modifiers or not) are ignored; release once when any shortcut key goes up. `reset()` / `change(to:)` pair an outstanding press as before; a new shortcut presses only on a later input.

### Swallowing the shortcut's keys (decided, `KeyConsumption`)
- Pure policy from (key input, claim) to `.pass` / `.consume`. Claim is `.none`, `.keys(shortcut.keys)` while the gesture is held, or `.all` while recording.
- Modifier changes (`flagsChanged`) always pass, so system modifier state never breaks; a modifier-only shortcut swallows nothing.
- A claimed key's key-down is swallowed and remembered; its autorepeats and key-up are swallowed too, even if the claim ended in between (shortcut released or changed mid-hold). Autorepeats of a claimed key whose first key-down got through (A in A + S, pressed before S) are swallowed, but its key-up passes, pairing the key-down apps already saw. Nothing outside the claim is swallowed.
- The monitor applies the gesture first, so the key-down that completes fn + N is already claimed. While recording, every ordinary key is swallowed (so recording fn + N does not open Notification Center), and Esc is reported as cancel.
- After a tap re-enable, swallowed keys that are no longer down are forgotten, so their next keystroke reaches apps whole.

### Tap modes and permissions (decided)
- `KeyTapMode.filtering`: `CGEvent.tapCreate` at `.cghidEventTap`, `.headInsertEventTap`, `.defaultTap` (active), so it runs ahead of system shortcuts. macOS creates an active keyboard tap only for a process trusted for Accessibility. `.listenOnly`: `.cgSessionEventTap`, tail-append, `.listenOnly` (Input Monitoring only, as before). Both subscribe to `flagsChanged`, `keyDown`, `keyUp`.
- Input Monitoring still gates everything (`PushToTalkMonitor.start` throws `.permissionDenied` without it). `AppComposition` asks for consuming keys only when Accessibility is `.authorized` (it already reads that for text insertion). The monitor tries a filtering tap and falls back to listen-only if macOS refuses it; `consumesKeys` reports which is running.
- `refreshStatus()` reads Accessibility before syncing the tap. When the Accessibility grant changes, the tap is reinstalled in the matching mode (a held press is released, paired; a recording ends). A filtering tap that macOS refused despite the grant is not retried on every refresh, only when the grant changes again (`tapRequestedConsumingKeys`), so opening the menu never kills a recording.
- Listen-only status: the Accessibility permission row shows "Without it, your shortcut's keys also reach other apps." (or "Your shortcut's keys also reach other apps." if granted but refused) when push-to-talk is on, listen-only, and the shortcut has an ordinary key (`StatusPresentation.shortcutKeysNote`).
- Disabled tap: re-enable, then resync from `currentKeys(among:)`: modifiers from `flagsState(.combinedSessionState)`, ordinary keys from `keyState(.hidSystemState)` (a swallowed key never reaches the session state), querying only keys already known to be held or swallowed. If re-enable fails: release if held, stop, report `.eventTapDisabled`.

### Recording (decided, `ShortcutRecorder`)
- Input is `CaptureInput`: `.held(KeyChord)` after every non-repeat key change, or `.escape`. The chips show `held` live. On the first release (new held set is not a superset of the previous one), the previous set (the peak) is committed, any number of keys. Esc cancels. A release that leaves nothing recorded (a key down before recording began) is ignored. Keys down before recording count once another key changes.
- UI: no rejection message any more; the only inline message is the plain-key warning under the current shortcut ("Typing N will start dictation instead."). The "Reset to fn + Shift" link and `resetPushToTalkShortcut()` were removed; fn + Shift is only the first-launch default.

### Superseded: modifier-only configurable shortcut
- `PushToTalkShortcut` (pure value): a `Set<ModifierKey>` (fn, Control, Option, Shift, Command; ordinary keys are never modelled). Failable init enforces validity: at least two modifiers, or fn alone. A single ordinary modifier (Shift alone etc.) is rejected so normal typing never dictates. `default` = fn + Shift. `displayName` "fn + Shift", `symbolForm` "fn  ⇧", both in Apple's display order (fn, ⌃, ⌥, ⇧, ⌘). Codable as an ordered array of key names (`["fn","shift"]`); decoding an invalid set throws.
- Persisted as `AppPreferences.pushToTalkShortcut` (same JSON blob in UserDefaults). Missing/invalid/unreadable value -> default without losing other settings; the legacy Carbon `shortcut` key is ignored. `AppComposition` exposes `pushToTalkShortcut` like `outputMode` and applies it to the monitor in `start()`.
- Recording: `ShortcutRecorder` (pure state machine, one value per recording). Tracks `heldKeys` live; the chord held just before the first key goes up is the attempt; valid -> commit, invalid -> `isRejected` and keep listening (cleared when another key goes down). Keys already down at start count only once they change.
- `ShortcutMonitoring.beginCapture(onModifiers:)` / `endCapture()`: while capturing, the monitor routes snapshots to the recorder instead of the gesture, so push-to-talk can never press; a held press is released first. Capture is refused unless the tap is running, so `AppComposition.canChangeShortcut == isPushToTalkActive` and Change… is disabled without Input Monitoring (tooltip points at the permission row). Capture ends on commit, Cancel/Esc, `stop()`, permission revoke, or a tap that dies.
- `setShortcut(_:)` re-arms without reinstalling the tap: `PushToTalkGesture.change(to:)` emits the old press's `.released` if held, and the new shortcut presses only on a later snapshot (keys still down never start a session by themselves).
- UI: `PushToTalkShortcutRow` (menu, directly under the status title, replacing the static hint; also in Settings) shows "Push to talk", keycap chips (`.quaternary` rounded rects), Change…; while recording "Hold your new shortcut…" with live chips, Cancel (`.cancelAction`, so Esc), and the inline "Hold at least two keys, or fn alone". "Reset to fn + Shift" link only for a custom shortcut. Copy and rules live in `ShortcutPresentation`. A row that disappears mid-recording cancels only the recording it started.

(The bullets above and the first version of the implementation notes describe the modifier-only design; the sections above them win where they differ. Still current: Change… is disabled without a running tap, capture releases a held press first, `setShortcut` re-arms without reinstalling the tap, a row that disappears cancels only its own recording.)

### Implementation (current)
- Files: `KeyChord.swift` (`KeyCode`, `ModifierKey`, `KeyInput`, `KeyChord`), `KeyNames.swift`, `PushToTalkShortcut.swift`, `PushToTalkGesture.swift`, `KeyConsumption.swift`, `ShortcutRecorder.swift` (+ `CaptureInput`), `KeyTapMapping.swift` (`KeyTapEvent`, `KeyTapMode`, config, flags -> modifiers with side bits, event translation), `KeyEventTapping.swift` (seam), `CoreGraphicsKeyTap.swift` (real), `PushToTalkMonitor.swift`, `ShortcutMonitoring.swift`.
- `KeyEventTapping`: `start(mode:onEvent:)` where `onEvent` returns a `KeyDisposition`, `reenable()`, `currentKeys(among:)`, `stop()`. `CoreGraphicsKeyTap` drops an event (returns nil from the callback) only when the handler says `.consume` and the tap is filtering. The callback reads the event type, `keyboardEventKeycode`, `keyboardEventAutorepeat` and flags; never `keyboardGetUnicodeString`.
- Side detection: `ModifierKey.held(in:)` uses the side-agnostic flag plus the `NX_DEVICE*KEYMASK` side bit; a flag with no side bit (synthetic events) counts as the left key; a stray side bit without its flag is ignored.
- The tap callback runs on the main run loop, as before. A filtering tap delays every keystroke system-wide until the callback returns, so the callback does a few set operations only; AX calls on the main thread already have a short messaging timeout. If the main thread stalls past macOS's limit, the tap is disabled and recovered as above. Moving the tap to its own thread is the next step if typing latency is ever noticeable.
- Privacy: the tap sees every key event (it has to, to find the shortcut's keys), but each is only compared with the configured shortcut: in memory the monitor keeps the keys down right now (forgotten as they go up) and the keys being swallowed. No characters are read; nothing is logged, forwarded or stored except the shortcut itself in preferences. Only the shortcut's own ordinary keys are swallowed, and only while it is held; while recording, every ordinary key pressed is swallowed by design (the user is typing the new shortcut). The previous claim "reads only fn and Shift / only modifier changes" is no longer true.

### Implementation (first version, modifier-only)
- `PushToTalkGesture` (pure): input is `ModifierSnapshot { keys: Set<ModifierKey> }`. Presses once when the held modifiers become exactly the shortcut's keys (any order), so a larger chord (an app's ⌃⌥⌘ shortcut) never fires a ⌃⌥ push-to-talk. Once pressed, extra modifiers are ignored and it releases once when any shortcut key goes up. `reset()` returns a pending `.released`; `change(to:)` as above.
- `ModifierTapMapping` (pure): tap config `eventsOfInterest = 1 << flagsChanged`, `.listenOnly`, `.cgSessionEventTap`, tail-append. `signal(type:flags:)`: `flagsChanged` -> snapshot of the five modifier bits only (`maskSecondaryFn`, `maskControl`, `maskAlternate`, `maskShift`, `maskCommand`; Caps Lock, numeric pad, device bits dropped). All five are forwarded whatever the shortcut, because exact matching and the recorder need them; `tapDisabledByTimeout`/`tapDisabledByUserInput` -> `.disabled`; anything else -> nil.
- `ModifierEventTapping` (seam): `start(onEvent:)`, `reenable() -> Bool`, `currentModifiers()`, `stop()`. Real: `CoreGraphicsModifierTap` (`CGEvent.tapCreate`, run-loop source on the main run loop in common modes, callback hops in with `MainActor.assumeIsolated`, always returns the event unchanged; `stop()` disables, removes the source, invalidates the port; `isolated deinit` stops). `tapCreate` or run-loop-source failure -> `.eventTapUnavailable`. `currentModifiers()` reads `CGEventSource.flagsState(.combinedSessionState)` (modifier flags only).
- `InputMonitoringAuthorizing` (seam). Real: `SystemInputMonitoringAuthorization`: status from `IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)` (granted/denied/unknown -> authorized/denied/notDetermined; `CGPreflightListenEventAccess()` cannot tell "not asked" from "denied"); request via `CGRequestListenEventAccess()`.
- `PushToTalkMonitor: ShortcutMonitoring`: `start` throws `.permissionDenied` without touching the tap unless Input Monitoring is authorized; `requestPermission()` is the only path to the prompt. Ignores callbacks from a replaced/stopped tap (generation), emits the missing `.released` on stop/restart while held. On `.disabled`: re-enable, then resync from `currentModifiers()` (a release missed while disabled is emitted once); if re-enable fails: release if held, stop, report `.eventTapDisabled` via `onFailure`.
- `ShortcutError`: `.permissionDenied`, `.eventTapUnavailable`, `.eventTapDisabled`.
- `ShortcutEventDispatcher` unchanged: serializes events into `DictationCoordinator.handle(_:)`.
- AppShell: `start()` loads prefs, creates the dispatcher, then `refreshStatus()`. `refreshStatus()` reads Input Monitoring status and syncs the tap: installs it only after `start()`, before `stop()`, when authorized and not already running (also retries after a failure); removes it if the permission was revoked. `requestInputMonitoringAccess()` (menu button only) requests, then syncs. Exposes `isPushToTalkActive`, `shortcutError`, `inputMonitoringPermission`.
- Menu: `PushToTalkShortcutRow` under the status title (see above), then the shortcut error if any. Permissions are one collapsible `DisclosureGroup` (see StatusPresentation below).
- Privacy: only `flagsChanged` is subscribed, so key-down/up events, key codes, and text never reach the app; only the five modifier bits are kept; nothing is logged; only the chosen chord is stored; events are never modified or suppressed (listen-only).

### Tests (no real tap, no permission prompt)
- `PushToTalkShortcutTests` (any non-empty combo valid; empty/Esc/Caps Lock/modifier code rejected; names and keycaps for fn + N, ⌃⌥Space, F5, Right Option, A + S, fn ⇧ K, ⌘←; plain-key rule; Codable round trip, legacy array migration, invalid data), `KeyNamesTests` (table names, unknown keys, uniqueness, modifier names/symbols, printable, ordering, recordable), `PushToTalkGestureTests` (the example combos, sides distinct, extra modifier blocks start, extra ordinary key does not, extras while held ignored, reset/change), `KeyConsumptionTests` (pure consume/pass decisions incl. pairing across claim end, A + S rollover, recording, forgetting released keys), `ShortcutRecorderTests` (peak-set commit for each example, build-up, Esc cancel, empty release ignored, pre-held keys), `ShortcutPresentationTests` (copy, instruction, plain-key warning), `KeyTapMappingTests` (side bits, fallback to left, stray bits, event translation, mask, both tap configurations), permission mapping, `PushToTalkMonitorTests` (permission gate, filtering vs listen-only and fallback, fn + N swallow incl. repeats and key-up, other keys pass, single key, modifier-only never swallows, fn released first, change mid-hold keeps N's key-up swallowed, capture swallows and reports Esc, pairing on stop/restart/disable, resync prunes swallowed keys), `UserDefaultsPreferencesStoreTests` (round trip incl. ordinary keys, migration of the stored modifier-only value, fallbacks), 2 `CoreGraphicsKeyTapTests`, `StatusPresentationTests` (listen-only note), and `AppCompositionTests` with the real monitor over `FakeKeyTap`/`FakeInputMonitoringAuthorization` (stored shortcut applied, record/commit/save, recording fn + N then dictating with N swallowed, Esc cancel, no dictation while recording, gating, Accessibility -> filtering, listen-only without it, reinstall on grant/revoke only once, refused filtering not retried, reinstall ends recording, new shortcut while held stays paired, stop).
- Mutation checks: removing the monitor permission guard, the post-re-enable resync, or the composition's started/stopped gate each fail their tests.
- The test host never builds the live composition (`LaunchEnvironment`), so no tap or TCC request happens during `xcodebuild test`.

### Not verified / limitations (manual)
- Not run against the real keyboard by the agent (the user runs the app). Unverified: that the filtering HID tap actually stops fn + N from opening Notification Center (some Globe-key shortcuts may be handled below the HID event tap, which would make them unblockable); whether the Globe-key "pressed alone" action (emoji picker / input source / dictation) fires on fn release after N was swallowed (set "Press 🌐 key to" to "Do Nothing" if so); fn/Globe reporting `maskSecondaryFn` and the side bits on built-in vs external keyboards; that `keyState(.hidSystemState)` reports a swallowed key as down; whether macOS creates the active tap with Accessibility alone or also needs Input Monitoring (Yapper requires both); behaviour under Secure Input.
- F5 and the other top-row keys send media/system events (not `kVK_F5`) unless "Use F1, F2, etc. keys as standard function keys" is on or fn is held; F5 on recent MacBooks is the system Dictation key. So "F5 alone" depends on keyboard settings; system-defined events are not tapped.
- Key names come from a US table, so on AZERTY etc. the chip for the key labelled A may read "Q".
- Without Accessibility the shortcut is not exclusive: macOS and apps still see its keys (fn + N opens Notification Center). Modifier-only shortcuts are never exclusive (modifier changes always pass). Fn + Shift + arrow keys still start dictation while held.
- A single plain key (a letter, Space) dictates every time it is pressed and, with Accessibility, never types; the UI warns but allows it.
- After granting Input Monitoring, macOS may require quitting and reopening Yapper before the tap delivers events or can be created; the menu says so.
- Lost releases (sleep, fast user switching, tap disabled without a recoverable state) are mitigated by resync on re-enable and "Cancel Dictation"; no max recording duration.
- `.tapDisabledByUserInput` is re-enabled like a timeout; whether macOS keeps re-disabling it in some states is unverified (if re-enable fails the menu shows the error and the next menu open retries).

## TextInsertion slice (implemented, test-first)
### Mechanism (decided)
- Set `kAXSelectedTextAttribute` on the target app's focused element via `AXUIElementSetAttributeValue`. AppKit text controls implement it as "replace the selection, or insert at the caret" (`NSAccessibilityProtocol.accessibilitySelectedText` is read-write in the SDK, although the generic AX header comment says "Writable? No"). Per element, `AXUIElementIsAttributeSettable` is the authority: not settable means unsupported.
- Paste fallback (added after AI chat boxes in browsers/Electron did not accept AX insertion): `PasteAPI`, real `SystemPaste`. Used when the focused element has an `AXWebArea` ancestor (always, since web editors may silently ignore the AX set), when it is not settable, or when the AX call fails with `.noValue`/`.attributeUnsupported`/`.notImplemented`. Saves every pasteboard item/type, writes the transcript with nspasteboard.org Transient/Concealed/AutoGenerated markers, posts Cmd-V (`kVK_ANSI_V`, Command only, `.privateState` source, session tap), waits 500 ms, restores only if `changeCount` is unchanged. Refused (`.secureInputActive`) while `IsSecureEventInputEnabled()`. Limitations: non-QWERTY layouts that move V; a not-settable non-text focus (e.g. Finder desktop) gets a harmless Cmd-V and reports "Inserted"; clipboard managers that ignore the markers may record the transcript.
- Rejected: `CGEventKeyboardSetUnicodeString` typing (synthetic key events, layout/IME issues).
- Never read: the element's value, selected text, or any other text. Only `AXFocusedUIElement` (app element), `AXSubrole`, `AXRole`/`AXParent` of ancestors (web-content check), and settability are queried.
- Secure (password) fields (`AXSecureTextField` subrole) are always refused.
- Target = the app that is frontmost when dictation starts (`NSWorkspace.frontmostApplication`, excluding Yapper itself). At insert time the app must still be running and frontmost; the focused element is looked up fresh in that app (so moving focus to another field within the same app inserts there).
- Each AX element gets a 1 s messaging timeout so a hung target fails with `.cannotComplete` -> `.insertionFailed` instead of blocking the main actor for ~6 s.

### Implementation
- Seams: `AccessibilityAPI` (associated `Element`; real `SystemAccessibility` over `AXUIElement`) and `WorkspaceAPI` (real `SystemWorkspace` over `NSWorkspace`/`NSRunningApplication`). `AccessibilityTextInserter<AX>` holds the app-owned logic. Pure `AccessibilityErrorMapping`: `.apiDisabled` -> `.accessibilityPermissionDenied`, `.noValue` -> `.noFocusedElement`, `.attributeUnsupported`/`.notImplemented` -> `.unsupportedFocusedElement`, `.invalidUIElement` -> `.targetNoLongerFocused`, anything else -> `.insertionFailed`.
- New `TextInsertionError` cases: `.noFocusedElement`, `.unsupportedFocusedElement`.
- Permission: `AXIsProcessTrusted()` for status (no prompt); `AXIsProcessTrustedWithOptions(prompt: true)` only from `requestAccessibilityPermission()`, which only a menu button calls. macOS has no "not asked yet" state for Accessibility, so untrusted reports `.denied`.
- Order in `insert`: trust -> target running -> target frontmost -> focused element -> not secure -> settable -> set. Every failure before the set call has no side effect.
- Tests: 15 `AccessibilityTextInserterTests` + 8 mapping cases with `FakeAccessibility`/`FakeWorkspace`; 3 `SystemWorkspaceTests` against this process only. `SystemAccessibility` has no automated test: any real call needs Accessibility trust and another app's UI. Mutation check: removing the secure-field guard fails its test.

### Not verified / limitations (needs manual checks, see Manual verification)
- Never run against a real app. Unknown per app: whether the setter is honoured. Some apps (notably web content and Electron/Chromium, which may expose no AX tree unless `AXManualAccessibility`/`AXEnhancedUserInterface` is set, which Yapper deliberately does not touch) may report no focused element, report not settable, or accept the call and silently ignore it. A silent no-op cannot be detected without reading the field's text, which is out of policy, so it shows as "Inserted".
- Terminal-style views and custom-drawn editors are likely unsupported (typed error, nothing inserted).
- Signing comes from `Config/Signing.xcconfig`: ad-hoc by default, or an Apple Development identity from the gitignored `Config/Signing.local.xcconfig`. A real identity gives the app a stable designated requirement across rebuilds, so privacy grants survive; ad-hoc does not. Confirm with `codesign -dr - <app>`.
- A TCC Accessibility grant made to the old ad-hoc bundle may need one-time removal and re-granting for the signed Debug app. Status refreshes automatically when the menu opens and when the app becomes active.
- Whether `AXIsProcessTrusted()` updates within an already-running process after changing Accessibility permission remains a manual check; quit and reopen the signed app if the status remains denied.
- AX calls are synchronous on the main actor (bounded by the 1 s timeout per call, a few calls per insertion).

## AppShell / StatusUI slice (implemented, test-first)
- `AppComposition` (`@Observable`, `@MainActor`): composition root plus app-level intents. `AppComposition.live()` builds `MicrophoneCapture`, `SpeechAnalyzerTranscriber`, `AccessibilityTextInserter(SystemAccessibility, SystemWorkspace)`, `PushToTalkMonitor(CoreGraphicsKeyTap, SystemInputMonitoringAuthorization)`, `UserDefaultsPreferencesStore`. Construction has no side effects beyond deleting crash-leftover recordings.
- `start()`: loads preferences or `AppPreferences.defaults(locale: .current)`, sets the coordinator locale, creates `ShortcutEventDispatcher { coordinator.handle }` (serialized, each event awaited), then `refreshStatus()`, which installs the push-to-talk tap only if Input Monitoring is granted, filtering only with Accessibility (see Shortcut slice).
- `refreshStatus()`: Input Monitoring status (and tap sync), microphone status, Accessibility status, `transcriber.availability(for: locale)`. Never prompts, never downloads. Runs at start and whenever the menu appears (`.task`) and on `NSApplication.didBecomeActiveNotification`.
- `requestMicrophoneAccess()` / `requestAccessibilityAccess()` / `requestInputMonitoringAccess()`: the only paths to system prompts; called only from menu buttons.
- Model download, two user steps: `requestModelDownload()` (only when readiness is `.modelNotInstalled`) -> menu shows what will happen ("macOS will download this language's speech model from Apple; audio is never uploaded") -> `confirmModelDownload()` calls `prepare(for:)` once; `declineModelDownload()` cancels. States: `ModelInstallState` idle/awaitingConfirmation/installing/failed. Confirm without a pending request, a second confirm while installing, and requests when the model is ready/unsupported/unavailable are ignored.
- `stop()` (menu "Quit"): stops accepting shortcut events, removes the tap, waits for the dispatcher, cancels any active session. A held shortcut is abandoned, so quitting never inserts text.
- `cancelDictation()`: menu button while recording/transcribing; the mitigation for a lost key release.
- `LaunchEnvironment.isHostingTests`: the app binary is the unit-test host; when `XCTestConfigurationFilePath` is set, `AppDelegate` does not build or start the live composition, so `xcodebuild test` never installs the event tap or queries TCC/AX. Verified by a test running in the host process.
- `StatusPresentation` (pure): state titles, the menu-bar icon (`StatusIcon`), actionable failure/shortcut-error/readiness messages, permission titles/prompts, attention count and summary, expansion rules. `MenuBarContentView` (window-style `MenuBarExtra`) renders it and sends intents only. Declutter rule: every string is one short sentence; sections with nothing to say (model ready) render nothing and no divider. Mode/Output pickers have a semibold heading and a `.help` tooltip, no captions, and a divider between them. Shortcut copy lives in `ShortcutPresentation` (Shortcut slice). Permissions: one "Permissions" disclosure row with a summary (green `checkmark.circle` when all allowed, orange triangle + "n need attention" otherwise, silent while checking); children show a status icon and, only when action is needed, one "Allow…" button or one caption (denied: enable in System Settings). Collapsed when all are allowed, expanded when any needs action, re-expanded when the count rises; the user can still toggle it.
- Preferences: `UserDefaultsPreferencesStore` stores JSON under key `preferences` (unreadable data -> nil -> defaults). Saved on every mode, output, or shortcut change. Tests use an in-memory `UserDefaults` subclass (a real suite leaves a plist in `~/Library/Preferences`).
- Push-to-talk gesture: hold the configured chord (default fn (Globe) + Shift), stored in preferences; see Shortcut slice. The earlier default (control-option-command-F19 via Carbon) and its `defaults write` override are gone.
- Settings window: the same `PushToTalkShortcutRow` plus the Output picker.
- Tests: `AppCompositionTests` (real `PushToTalkMonitor` + `FakeKeyTap`/`FakeInputMonitoringAuthorization`, fake capture/transcriber/inserter/preferences), 2 launch-environment, 6 `StatusPresentationTests` (parameterized), 5 preferences, 1 coordinator Accessibility pre-check. Mutation checks: removing the stop gate, or the confirmation guard, fails the corresponding tests.

### Logo and menu-bar icon (decided)
- Brand direction 02 "Wave to cursor": four bars + cursor. Source SVGs and `generate.swift` (CoreGraphics, deterministic) in `Design/Icon/`; PNGs are checked in. App icon "Ink" tile (#0A0A0A, 824 pt on the 1024 grid, radius 23%), white bars, cursor #60A5FA. The 16/32 pt slots (icon_16/32/64.png) use the two-bar mark.
- `StatusPresentation.icon(for:)` returns a pure `StatusIcon` (`.asset(name)` or `.symbol(name)`); `MenuBarIconView` only turns it into an `Image`. idle/completed/cancelled -> `MenuBarIdle`; recording, transcribing, formatting -> `MenuBarListening`; failed -> SF Symbol `exclamationmark.triangle`.
- `MenuBarIdle` is a template image (macOS tints it for light/dark). `MenuBarListening` is non-template so the cursor stays blue; instead of one image it has a light rendering (ink bars, #2563EB) and a dark-appearance rendering (white bars, #60A5FA) in the catalog. A template cannot keep a blue cursor, and a single fixed colour would be illegible on one of the two bars.
- Recording, transcribing and formatting share one icon (the brand kit only defines idle and listening); the menu title still says which.

### Not verified / limitations
- The menu-bar icon has not been seen in a running app: whether the dark-appearance rendering is picked on a dark menu bar (including a light-mode Mac with a dark wallpaper, where the menu bar is dark) is unverified.
- The app has not been launched by automation. Menu rendering, `.task` re-running on each menu open, and whether opening the window-style menu makes Yapper frontmost (which would make the next dictation fail with `.noInsertionTarget` until the user clicks back into the target app) are unverified.
- No maximum recording duration; a lost release is recovered only via "Cancel Dictation".
- After a microphone denial the user must change it in System Settings; the app shows the path but does not open Settings.
- The model download path (`prepare`) has never run (would download from Apple).

## Manual verification (user-driven; not run by the agent)
Build and run the signed Debug app:
```
cd ~/Desktop/Yapper
make run
```
Locale override (optional; quit first, relaunch after):
```
defaults write com.joshhatchard.Yapper preferences -data "$(printf '%s' '{"localeIdentifier":"en_AU"}' | xxd -p | tr -d '\n')"
# undo: defaults delete com.joshhatchard.Yapper preferences
```
Checklist:
0. Input Monitoring: menu shows "Allow Input Monitoring to use push-to-talk." and "Allow Input Monitoring…". Click it: macOS prompt; enable Yapper in System Settings › Privacy & Security › Input Monitoring; reopen the menu (quit and reopen if it still says off). Row turns to "Input Monitoring allowed" and the "Push to talk [fn] [⇧] Change…" row enables (Change… is disabled while Input Monitoring is off). Check typing in other apps is unaffected.
1. Menu-bar Yapper mark (grey bars + cursor) appears, and stays legible on a light and a dark menu bar (try a dark wallpaper); menu shows "Ready", the push-to-talk shortcut row, "Microphone" and "Accessibility" buttons, and "On-device speech model ready (English (Australia))".
2. "Allow Microphone Access…" shows the macOS prompt; allow; row turns to "Microphone allowed".
3. "Allow Accessibility Access…" opens the system permission flow; enable Yapper in System Settings › Privacy & Security › Accessibility; return to Yapper (status refreshes when the app becomes active). If it remains denied, quit and reopen the signed Debug app. If the old ad-hoc entry is stale, remove it and grant access to the signed Debug app at `~/Library/Developer/Xcode/DerivedData/Yapper-scaffold/Build/Products/Debug/Yapper.app`.
4. TextEdit (new document): hold fn + Shift (try both orders), speak, release either key. Icon goes grey mark -> mark with blue cursor (the whole time it records, transcribes and formats) -> grey mark; text appears at the caret; a selection is replaced; clipboard unchanged.
5. Repeat in Notes, Safari (address bar and a web text field), Mail, and one Electron/Chromium app (Slack/VS Code/Chrome). Record which insert, which show "not a text field Yapper can type into", and any that show "Inserted" but insert nothing (silent no-op).
6. Password field (Safari login or System Settings): must refuse, nothing inserted. Note whether fn + Shift fires at all under Secure Input.
7. Hold fn + Shift, Cmd-Tab to another app, release: "You switched apps…", nothing inserted.
8. Click a non-text area (Finder desktop) and dictate: a typed error, nothing inserted.
9. While holding fn + Shift, press/release Command or Option: no second recording starts. Release fn first, then Shift (and vice versa): one stop each. Built-in and external keyboard. Check the Globe-key system action does not interfere. "Cancel Dictation" recovers a stuck recording.
10. Rebuild and relaunch with `make run`: confirm the Apple Development designated requirement remains unchanged across builds. A one-time re-grant may be needed when moving from the previous ad-hoc build.
11. Quit via the menu while holding fn + Shift: nothing inserted.
12. Shortcut (with Accessibility on): click Change…, hold fn, then N: chips show [fn] [N] live, Notification Center does not open; release N: fn + N is saved. Now hold fn + N in TextEdit: dictation starts, no "n" is typed and Notification Center stays closed; release either key: it stops. Note whether the Globe-key action fires on fn release. Type "n" and fn + Shift + N: they type / behave normally. Record and try each: Control + Option + Space, F5 (check the "standard function keys" setting), Right Option (left Option must still type ⌥ characters), A + S, fn + Shift + K. Record N alone: the orange warning shows. Change… then Esc (and Cancel): old shortcut kept, Esc not recorded. Holding the shortcut while recording never dictates. Quit and relaunch: the shortcut persists. Repeat once from the Settings window.
13. Accessibility off (System Settings, or `tccutil reset Accessibility com.joshhatchard.Yapper`), shortcut fn + N: reopen the menu; the Accessibility row says "Without it, your shortcut's keys also reach other apps."; fn + N still dictates but Notification Center also opens. Turn Accessibility back on and reopen the menu: the note goes away and fn + N is swallowed again without relaunching.
14. Upgrade: a build that had a modifier-only shortcut saved (e.g. Control + Option) keeps it after updating (shown as [⌃] [⌥]).
13. Model download (only if you accept a download from Apple): with a supported, not-installed locale set via the `defaults write` above (e.g. `de_DE`), the menu offers "Download Speech Model…", asks for confirmation, and only "Download" starts it.
To re-test prompts: `tccutil reset Accessibility com.joshhatchard.Yapper`, `tccutil reset Microphone com.joshhatchard.Yapper`, `tccutil reset ListenEvent com.joshhatchard.Yapper` (Input Monitoring).
Opt-in hardware test (unchanged): `TEST_RUNNER_YAPPER_MICROPHONE_TESTS=1` before `xcodebuild test ...`. The Carbon shortcut opt-in test was removed with the Carbon path; the event tap has no automated hardware test.

## Decisions still to validate during scaffold/spikes
- Runtime on-device behavior of SpeechAnalyzer: offline operation with networking disabled, permission behaviour in a signed standalone app, model download UX.
- Physical-key behaviour of the shortcut (fn and side-bit reporting per keyboard, Secure Input, Globe-key action, whether the HID tap really blocks fn + N, F-key media mode) and Input Monitoring / Accessibility grant behaviour.
- Insertion mechanism remains the AX selected-text setter; per-app behavior needs the manual checks above. App Sandbox stays off because AX control of other apps is unavailable to sandboxed apps.
- Accessibility now uses a stable Apple Development signing identity across rebuilds. The old ad-hoc grant may need a one-time re-grant; future rebuilds should keep the same designated requirement.

## References
- Apple Speech framework, SFSpeechRecognizer: https://developer.apple.com/documentation/speech/sfspeechrecognizer
- Apple on-device capability: https://developer.apple.com/documentation/speech/sfspeechrecognizer/supportsondevicerecognition
- Apple SpeechAnalyzer: https://developer.apple.com/documentation/speech/speechanalyzer
- Apple AssetInventory: https://developer.apple.com/documentation/speech/assetinventory
- Apple CGEventFlags (`maskSecondaryFn`, `maskShift`): https://developer.apple.com/documentation/coregraphics/cgeventflags
- Apple CGEvent.tapCreate (listen-only and active taps): https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate%28tap%3Aplace%3Aoptions%3Aeventsofinterest%3Acallback%3Auserinfo%3A%29
- Apple CGRequestListenEventAccess: https://developer.apple.com/documentation/coregraphics/cgrequestlisteneventaccess%28%29

## Transcript modes (implemented, test-first)
- `TranscriptMode`: `.standard` (Default, raw transcript), `.ai` (clean prompt for an AI assistant), `.notes` (bullet notes). Picked with a segmented control in the menu; stored in `AppPreferences.transcriptMode` (missing/unknown decodes as `.standard`, locale kept).
- Formatting runs on-device only via Apple Foundation Models (`FoundationModelsFormatter`, `TranscriptFormatting` seam): fresh `LanguageModelSession` per transcript, greedy sampling, per-mode instructions in pure `FormattingInstructions`. The transcript is fenced (`<<<`/`>>>`) and the instructions say it is never addressed to the model, so dictated questions are rewritten, not answered.
- Coordinator: mode captured at `start()`; after a non-empty transcript, non-Default modes enter `.formatting` (active, cancellable). Any `FormattingError` (Apple Intelligence off, too long, guardrail, empty) inserts the raw transcript and ends in `.completedUnformatted(error)`, so nothing said is lost.
- Requires Apple Intelligence enabled (System Settings › Apple Intelligence & Siri); the menu shows why formatting is unavailable. Not verified against the real model: output quality, latency, and how often the model answers instead of rewriting.
- Hang fix (verified against the real model): a dictation the model wanted to answer ("what's the weather like today" in Notes) generated for 40 s+ with no output cap or timeout. Now: 10 s coordinator timeout (`.timedOut`, task cancelled, raw inserted), `maximumResponseTokens` = min(2000, 64 + 3 x words), transcripts under 4 words skip the model.
- Answer guard: few-shot examples, a "Do not reply" line in the prompt itself, and `looksLikeAnAnswer` (output > 2x + 80 chars, or < 75% of output words reused from the dictation) -> `.notARewrite`, raw inserted. Measured: rewrites 0.88-1.00 overlap, answers 0.00-0.67.
- Notes mode writes bullets only; there is no "Action items" section.

## Audio output (implemented, test-first)
- `OutputMode` (Settings › Output): `.text` (default, unchanged behaviour), `.audio`, `.textAndAudio`. Stored in `AppPreferences.outputMode` (missing/unknown decodes as `.text`, locale kept). The picker lives in `SettingsView`; it only calls `AppComposition.selectOutputMode(_:)`, which updates the coordinator (applies from the next session) and saves.
- Mechanism: the recording is exported to an AAC `.m4a`, its file URL is written to the pasteboard as a `public.file-url` item (nspasteboard.org markers as for text), and Cmd-V is sent through the existing paste path. Notion turns this into an audio block (verified manually by Josh); iMessage and Slack accept `.m4a` as well. No AX insertion is attempted for files.
- Seams: `AudioExporting` (real `AACAudioExporter`), `PasteAPI.paste(fileAt:)` (real `SystemPaste`, sharing the save/post/restore logic with text paste), `TextInserting.insert(audioFileAt:into:)` (same target checks as text: trust, running, frontmost, Secure Input refused).
- `AACAudioExporter`: reuses the `RecordingFile` output (PCM CAF) and transcodes it to AAC `.m4a` in chunks off the main actor; a source that is already `.m4a` is copied. Output goes to `$TMPDIR/Yapper-Audio/` as `Yapper dictation YYYY-MM-DD HH-mm-ss.m4a` (counter suffix on a same-second clash). A failed export removes its partial file.
- `OutputDelivery` (Dictation): audio first, then text for `.textAndAudio`. If the export fails it inserts the transcript instead and the session ends in `.completedTextOnly(error)` ("Inserted text only"). A failed audio *paste* (focus lost, Secure Input, keystroke) fails the session like a text failure; there is no silent fallback there, since the target is the problem and text would fail too.
- Formatting: `.audio` sessions skip AI/Notes formatting (the text is only a fallback and formatting can take seconds); `.textAndAudio` formats as usual.
- Retention (a deliberate change to "audio is discarded after every session"): the recording itself is still discarded as before, but the exported `.m4a` must outlive the paste, since the target may read or upload it after Cmd-V. Exports are kept up to 24 h and `AppComposition.start()` deletes older ones on launch (`AACAudioExporter.removeExpiredExports()`, by modification date; only files with the `Yapper dictation ` prefix and `.m4a` extension are touched). Nothing is uploaded by Yapper; the files sit in the per-user temp folder only while Audio output is used.
- Tests: `AACAudioExporterTests` (real AAC encode of a generated recording, naming, collisions, m4a copy, failure cleanup, expiry boundaries, foreign files untouched), `OutputModeCoordinatorTests` (mode selection, audio-then-text order, fallback, paste failure, formatting skip, next-session semantics), `SystemPasteTests` (file URL on a private pasteboard, markers, restore), `AccessibilityTextInserterTests` (file path checks), preferences and composition tests.
- Not verified: pasting into real apps through this code path (Notion was verified by hand with a file-URL item; iMessage, Slack, Mail not tried); target apps that read the pasteboard lazily after the 500 ms restore delay would see the previous clipboard; inputs with more than 2 channels may fail AAC encoding and then fall back to text; `make build` could not be completed in the authoring session (code signing failed, see LOG).

## Test-build bundle identifier
- The app target's `PRODUCT_BUNDLE_IDENTIFIER` is `com.joshhatchard.Yapper$(YAPPER_BUNDLE_ID_SUFFIX)`. `Config/Signing.xcconfig` leaves the suffix empty, so the signed dev build keeps `com.joshhatchard.Yapper`. `make test` passes `YAPPER_BUNDLE_ID_SUFFIX=.tests`, so the unsigned hosted test copy is `com.joshhatchard.Yapper.tests`.
- Why: the unsigned test host used to share a bundle id with the signed dev build. macOS keys TCC grants (Input Monitoring, Microphone, Accessibility) by bundle id plus code requirement, so running tests made the grants flip between the two copies. The Quit & Reopen prompt after granting a permission could also relaunch the wrong copy, by bundle id.
- Consequence: the two builds have separate TCC entries and no longer collide. The `defaults` and `tccutil` commands in Manual verification apply to the signed build (`com.joshhatchard.Yapper`) only.

## Make targets: run, stop, tests
- `make run` builds first, then runs `make stop`, then `open`s the app. A failed build never kills a working copy, and there is no "already running" refusal.
- `make stop` sends SIGCONT (a Ctrl-Z suspended process ignores everything else), asks the app to quit via AppleScript (3 s timeout), then SIGTERM, then SIGKILL. It fails only if a process survives, and exits 0 when nothing runs.
- `make reset-permissions` is for stuck permissions only: `make stop`, then `tccutil reset All com.joshhatchard.Yapper`.
- `make test` kills any process whose path is under the tests DerivedData after xcodebuild finishes, and keeps xcodebuild's exit status. The signed app is never touched.
- `make test` then unregisters the hosted test copy (`lsregister -u`) and deletes the whole tests DerivedData folder, so the unsigned `Yapper.app` never lingers in Spotlight or Launchpad. Cleanup runs pass or fail; the exit status is still xcodebuild's.

## Release build and dmg
- `make dmg` runs `scripts/make-dmg.sh`: Release build into `build/release/DerivedData` (gitignored, `.metadata_never_index`), never the dev DerivedData. The app is built with `CODE_SIGNING_ALLOWED=NO` and then signed by the script with `--options runtime --entitlements Config/Yapper.entitlements`, so a locked keychain cannot hang xcodebuild. Output: `dist/Yapper-<MARKETING_VERSION>.dmg` (gitignored).
- Identity: `SIGN_IDENTITY` if set, else a Developer ID Application identity, else the Apple Development identity the dev build uses (same certificate, so TCC grants persist), else ad-hoc. A 20 s probe-sign detects a locked keychain and stops with a message.
- Packaging: staging folder with Yapper.app, an `Applications` symlink and `.VolumeIcon.icns` (built from the AppIcon PNGs with `iconutil`), then `hdiutil create -format UDZO`. `create-dmg` is used instead when installed (positioned icons; needs a GUI session).
- Notarisation runs only with a Developer ID identity plus a working `notarytool` keychain profile (`yapper-notary`, or `NOTARY_PROFILE`), then staples the dmg. Otherwise it is skipped with a message.
- Not verified: signing with a real identity, Gatekeeper on another Mac, notarisation, the create-dmg layout.
