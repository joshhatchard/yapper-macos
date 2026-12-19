<p align="center"><img src="Design/Icon/ink-icon.svg" alt="Yapper app icon: four sound bars settling into a blue text cursor" width="128"></p>

# Yapper

Push-to-talk dictation for macOS that runs entirely on your Mac. A native menu bar app, Swift 6, no third-party dependencies, MIT licensed.

Hold **fn (Globe) + Shift** (or any key combination you choose), speak, let go, and your words are typed into whatever text field you're focused on: Notes, Mail, Slack, a browser, or an AI chat box. Speech recognition and formatting both run on-device. Your audio and text are never uploaded.

Yapper needs macOS 26 on Apple silicon. There is no notarised build yet, so for now you build it from source with `make run` (see [Build and run](#build-and-run)).

## Features

- **Push-to-talk anywhere**: hold fn + Shift to record, release to insert. Lives in the menu bar.
- **Your own shortcut**: click **Change…** next to the shortcut in the menu (or Settings), hold any keys (fn + N, Control + Option + Space, F5, Right Option, ...) and let go. Esc cancels. With Accessibility allowed, the shortcut's keys are kept from other apps while you hold it, so fn + N dictates instead of opening Notification Center.
- **On-device speech recognition** with Apple's `SpeechAnalyzer`. After the one-time model download, it works offline.
- **Three transcript modes**, picked from the menu:
  | Mode | What you get |
  |---|---|
  | **Default** | Exactly what you said. |
  | **AI** | A clean prompt for an AI assistant: filler words and false starts removed, grammar fixed, multiple requests turned into a numbered list. It is rewritten, never answered. |
  | **Notes** | Short bullet points that keep every fact, name and number. |
- **Works in web and Electron apps**: native text fields get text inserted directly through the Accessibility API. Browser and Electron editors, such as ChatGPT, Claude and Slack, get a paste instead, and your clipboard is restored afterwards.
- **Private by design**: to find your shortcut, Yapper's keyboard listener sees every key press, but it only compares key codes with the shortcut. It never reads the characters you type, never logs or keeps them, and only holds back the shortcut's own keys. It never reads text from other apps, never types into password fields, and doesn't keep your audio or transcripts.

## Requirements

- macOS 26 or later on Apple silicon
- Xcode 27 or later to build
- For **AI** and **Notes** modes, Apple Intelligence turned on (System Settings › Apple Intelligence & Siri). Siri itself can stay off. Without Apple Intelligence these modes insert the plain transcript.

## Install

You need a `Yapper-<version>.dmg`, either one you built with `make dmg` or one attached to a release if the repo has any.

1. Open the dmg.
2. Drag **Yapper** onto the **Applications** shortcut, then eject the disk image.
3. Open Yapper from Applications. It lives in the menu bar (no Dock icon).
4. Grant the permissions from the menu, one button each: **Microphone**, **Speech Recognition**, **Accessibility** and **Input Monitoring** (see [Permissions](#permissions)). Then download the on-device speech model from the same menu.

A build that isn't notarised (ad-hoc or Apple Development signed) is blocked by Gatekeeper on other Macs: **right-click Yapper > Open** the first time, then confirm. If macOS says the app is damaged, run `xattr -dr com.apple.quarantine /Applications/Yapper.app`.

## Build and run

```sh
git clone https://github.com/joshhatchard/yapper-macos.git
cd yapper-macos
make run
```

Yapper appears as a microphone icon in the menu bar. Open it to grant permissions and download the speech model.

| Command | What it does |
|---|---|
| `make run` | Build (Debug), replace any running Yapper (even a stuck or suspended one), and launch |
| `make stop` | Quit Yapper, killing it if it won't quit. Does nothing if it isn't running |
| `make reset-permissions` | Only for stuck permissions: stop Yapper and reset all its privacy grants, then `make run` and grant again |
| `make build` | Build only |
| `make test` | Run the test suite (leaves no test host or test copy of Yapper.app behind) |
| `make dmg` | Release build and `dist/Yapper-<version>.dmg` (see [Building a release](#building-a-release)) |
| `make lint` | Strict `swift format` lint |
| `make clean` | Remove build products |

### Code signing (keeps permissions across rebuilds)

The project builds ad-hoc signed by default, so it needs no Apple developer account. macOS ties privacy permissions to the app's signature, and an ad-hoc signature changes on every build, so you may need to grant permissions again after rebuilding. To avoid that, sign with your own Apple Development identity (a free Apple account works):

```sh
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig
# then set DEVELOPMENT_TEAM to your team ID
```

`Signing.local.xcconfig` is gitignored.

## Building a release

```sh
make dmg
```

This builds Release into `build/release/` (not the dev DerivedData, so it never duplicates or replaces the dev app), signs it with the hardened runtime and `Config/Yapper.entitlements`, and writes `dist/Yapper-<version>.dmg` (the version is `MARKETING_VERSION` in the project). Both folders are gitignored. The dmg has Yapper, an Applications shortcut and the app icon as volume icon. If [`create-dmg`](https://github.com/create-dmg/create-dmg) is installed (`brew install create-dmg`, optional) the icons are also positioned; it needs a logged-in desktop session.

**Which identity signs it** (override with `SIGN_IDENTITY="<name or hash>"`):

1. A `Developer ID Application` identity in your keychain, if any.
2. Otherwise the Apple Development identity the dev build uses (same certificate, so Accessibility and Input Monitoring grants carry over from `make run`).
3. Otherwise ad-hoc (`SIGN_IDENTITY=-`). The signature changes per build, so permissions must be re-granted after each update, and Gatekeeper blocks it on other Macs until right-click > Open.

If the keychain is locked (typical over SSH), the script says so and stops instead of hanging. Unlock it (`security unlock-keychain ~/Library/Keychains/login.keychain-db`), run `make dmg` from Terminal on the Mac, or pass `SIGN_IDENTITY=-`.

**Notarisation (optional, needed for a download that opens without the right-click step):**

1. Join the Apple Developer Program and create a **Developer ID Application** certificate (Xcode > Settings > Accounts > Manage Certificates).
2. Create an app-specific password at account.apple.com, then store credentials once:
   `xcrun notarytool store-credentials yapper-notary --apple-id <you> --team-id <TEAMID> --password <app-specific-password>`
3. Run `make dmg`. With a Developer ID identity and the `yapper-notary` profile (or `NOTARY_PROFILE=<name>`) it submits the dmg, waits, and runs `xcrun stapler staple` on it. Without either, it prints "Notarisation skipped" and carries on.
4. Check: `spctl -a -t open --context context:primary-signature -v dist/Yapper-<version>.dmg` and `xcrun stapler validate dist/Yapper-<version>.dmg`.

## Permissions

Each permission is requested from a button in the menu. Yapper never prompts on its own.

| Permission | Why |
|---|---|
| **Microphone** | Record while the push-to-talk shortcut is held. |
| **Input Monitoring** | Notice the push-to-talk shortcut, and record a new one. Change… stays disabled without it. The event tap sees key presses but only compares key codes with your shortcut. |
| **Accessibility** | Insert text into the focused field, or send ⌘V for the paste fallback. Also lets the event tap keep the shortcut's keys from other apps; without it the tap only listens. |

If a permission looks granted in System Settings but Yapper still shows it as off, quit and reopen Yapper. If that doesn't fix it, reset the permission and grant it again:

```sh
tccutil reset Accessibility com.joshhatchard.Yapper
tccutil reset ListenEvent com.joshhatchard.Yapper   # Input Monitoring
```

## How it works

```
fn + Shift ─▶ Shortcut ─▶ DictationCoordinator ─▶ AudioCapture ─▶ SpeechTranscription
                                  │                                        │
                                  ▼                                        ▼
                            TextInsertion ◀──────────────────────── Formatting (AI / Notes)
                     (AX insert, or paste fallback)            (on-device Foundation Models)
```

- **Shortcut**: `CGEventTap` on modifier changes and key down/up, turned into a press/release gesture. An active HID-level tap swallows the shortcut's own keys when Accessibility is allowed; otherwise it only listens.
- **AudioCapture**: `AVAudioEngine` records to a temporary file, which is deleted after each dictation.
- **SpeechTranscription**: `SpeechAnalyzer` / `SpeechTranscriber` running on-device.
- **Formatting**: Apple's on-device language model rewrites the transcript, with a 10 s time limit and an output cap. A check that the output reuses your words catches cases where the model answered instead of rewriting. Whenever formatting can't be trusted, the plain transcript is inserted.
- **TextInsertion**: sets `kAXSelectedText` on the focused element. For web and Electron content, or fields that refuse it, Yapper pastes with ⌘V and restores your clipboard. The pasted text is marked transient so clipboard managers skip it.
- **AppShell / StatusUI**: SwiftUI `MenuBarExtra`.

Every platform API sits behind a small protocol, so the coordinator and adapters are unit-tested with fakes and no hardware or permissions are needed. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for design decisions, limitations and the manual test checklist.

## Known limitations

- Left and right modifiers are different keys: the default fn + Shift uses the left Shift.
- Without Accessibility, the shortcut is not exclusive: macOS and apps still see its keys. Modifier keys are never held back.
- A single letter, digit or Space as the shortcut dictates every time you press it instead of typing (the menu warns about this).
- Key names in the menu follow the US layout. Top-row keys such as F5 only work as F-keys if macOS sends them as F-keys (fn held, or "Use F1, F2, etc. keys as standard function keys").
- The paste fallback sends the ⌘V key code for QWERTY. Layouts that move V, such as Dvorak, may not paste.
- AI and Notes output quality depends on Apple's on-device model. Very long dictations exceed its context window and are inserted unformatted.
- If you dictate with nothing editable focused, Yapper may still send ⌘V and report "Inserted".

## Logo and icons

The mark is four sound bars settling into a text cursor. Sources live in `Design/Icon/`: `ink-icon.svg` (app icon), `simplified-icon.svg` (two bars + cursor, used for the 16 and 32 pt slots) and `menubar-*.svg` (menu bar states). The checked-in PNGs in `Yapper/Assets.xcassets` are generated from them. After editing an SVG, regenerate from the repo root:

```sh
swift Design/Icon/generate.swift                    # rewrites AppIcon, MenuBarIdle and MenuBarListening PNGs
swift Design/Icon/generate.swift --preview out.png  # also writes a 1024 / 128 / 32 px preview sheet
```

It needs only the Swift toolchain (CoreGraphics), is deterministic, and understands just the SVG subset those files use (`viewBox`, `g` with `translate`/`scale`, `rect` with `rx`).

## License

[MIT](LICENSE)
