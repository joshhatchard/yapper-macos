import Foundation
import Testing

@testable import Yapper

@MainActor
@Suite("UserDefaultsPreferencesStore")
struct UserDefaultsPreferencesStoreTests {
    let defaults = InMemoryDefaults()

    @Test("nothing saved loads nil")
    func emptyLoadsNil() {
        #expect(UserDefaultsPreferencesStore(defaults: defaults).load() == nil)
    }

    @Test("saved preferences load back")
    func roundTrip() {
        let preferences = AppPreferences(localeIdentifier: "en_AU")

        UserDefaultsPreferencesStore(defaults: defaults).save(preferences)

        #expect(UserDefaultsPreferencesStore(defaults: defaults).load() == preferences)
    }

    @Test("the transcript mode is saved and loads back")
    func modeRoundTrip() {
        let preferences = AppPreferences(localeIdentifier: "en_AU", transcriptMode: .notes)

        UserDefaultsPreferencesStore(defaults: defaults).save(preferences)

        #expect(UserDefaultsPreferencesStore(defaults: defaults).load()?.transcriptMode == .notes)
    }

    @Test("the output mode is saved and loads back", arguments: OutputMode.allCases)
    func outputModeRoundTrip(mode: OutputMode) {
        let preferences = AppPreferences(localeIdentifier: "en_AU", outputMode: mode)

        UserDefaultsPreferencesStore(defaults: defaults).save(preferences)

        #expect(UserDefaultsPreferencesStore(defaults: defaults).load()?.outputMode == mode)
    }

    @Test(
        "the push-to-talk shortcut is saved and loads back",
        arguments: [
            PushToTalkShortcut.default, PushToTalkShortcut(modifiers: [.rightOption])!,
            PushToTalkShortcut(modifiers: [.function], keys: [.n])!, PushToTalkShortcut(keys: [.f5])!,
            PushToTalkShortcut(modifiers: [.control, .option], keys: [.space])!,
            PushToTalkShortcut(modifiers: Set(ModifierKey.allCases), keys: [.a, .s])!,
        ])
    func shortcutRoundTrip(shortcut: PushToTalkShortcut) {
        let preferences = AppPreferences(localeIdentifier: "en_AU", outputMode: .audio, pushToTalkShortcut: shortcut)

        UserDefaultsPreferencesStore(defaults: defaults).save(preferences)

        #expect(UserDefaultsPreferencesStore(defaults: defaults).load() == preferences)
    }

    @Test("a shortcut saved by the modifier-only build migrates transparently and saves in the new form")
    func migratesModifierOnlyShortcut() throws {
        let json = #"{"localeIdentifier":"en_GB","outputMode":"audio","pushToTalkShortcut":["control","option"]}"#
        defaults.set(Data(json.utf8), forKey: UserDefaultsPreferencesStore.key)
        let store = UserDefaultsPreferencesStore(defaults: defaults)

        let loaded = try #require(store.load())
        store.save(loaded)

        let expected = PushToTalkShortcut(modifiers: [.control, .option])!
        #expect(loaded == AppPreferences(localeIdentifier: "en_GB", outputMode: .audio, pushToTalkShortcut: expected))
        let saved = try #require(defaults.data(forKey: UserDefaultsPreferencesStore.key))
        #expect(String(decoding: saved, as: UTF8.self).contains(#""modifiers":["control","option"]"#))
        #expect(store.load() == loaded)
    }

    @Test("a missing, invalid, or unreadable stored shortcut loads as fn + Shift without losing other settings")
    func missingOrInvalidShortcutIsDefault() {
        for json in [
            #"{"localeIdentifier":"en_GB","outputMode":"audio"}"#,
            #"{"localeIdentifier":"en_GB","outputMode":"audio","pushToTalkShortcut":[]}"#,
            #"{"localeIdentifier":"en_GB","outputMode":"audio","pushToTalkShortcut":{"modifiers":[],"keys":[]}}"#,
            #"{"localeIdentifier":"en_GB","outputMode":"audio","pushToTalkShortcut":["fn","hyper"]}"#,
            #"{"localeIdentifier":"en_GB","outputMode":"audio","pushToTalkShortcut":"fn"}"#,
        ] {
            defaults.set(Data(json.utf8), forKey: UserDefaultsPreferencesStore.key)

            #expect(
                UserDefaultsPreferencesStore(defaults: defaults).load()
                    == AppPreferences(localeIdentifier: "en_GB", outputMode: .audio, pushToTalkShortcut: .default))
        }
    }

    @Test("preferences saved before output modes existed, or with an unknown one, load as Text")
    func missingOrUnknownOutputModeIsText() {
        for json in [
            #"{"localeIdentifier":"en_GB","transcriptMode":"notes"}"#,
            #"{"localeIdentifier":"en_GB","outputMode":"video"}"#,
        ] {
            defaults.set(Data(json.utf8), forKey: UserDefaultsPreferencesStore.key)

            #expect(UserDefaultsPreferencesStore(defaults: defaults).load()?.outputMode == .text)
        }
    }

    @Test("preferences saved before modes existed load in Default mode")
    func missingModeIsDefault() {
        defaults.set(Data(#"{"localeIdentifier":"en_GB"}"#.utf8), forKey: UserDefaultsPreferencesStore.key)

        #expect(UserDefaultsPreferencesStore(defaults: defaults).load()?.transcriptMode == .standard)
    }

    @Test("an unknown stored mode falls back to Default instead of losing the locale")
    func unknownModeIsDefault() {
        defaults.set(
            Data(#"{"localeIdentifier":"en_GB","transcriptMode":"poetry"}"#.utf8),
            forKey: UserDefaultsPreferencesStore.key)

        #expect(
            UserDefaultsPreferencesStore(defaults: defaults).load()
                == AppPreferences(localeIdentifier: "en_GB", transcriptMode: .standard))
    }

    @Test("unreadable stored data loads nil instead of crashing")
    func corruptDataLoadsNil() {
        defaults.set(Data("not json".utf8), forKey: UserDefaultsPreferencesStore.key)

        #expect(UserDefaultsPreferencesStore(defaults: defaults).load() == nil)
    }
}

extension UserDefaultsPreferencesStoreTests {
    /// PLAN.md documents this JSON for overriding the locale with `defaults write` (no settings UI yet).
    @Test("loads the JSON format documented for manual overrides")
    func loadsDocumentedOverrideFormat() {
        defaults.set(Data(#"{"localeIdentifier":"en_GB"}"#.utf8), forKey: UserDefaultsPreferencesStore.key)

        #expect(UserDefaultsPreferencesStore(defaults: defaults).load() == AppPreferences(localeIdentifier: "en_GB"))
    }

    @Test("preferences saved with the old Carbon shortcut still load their locale, with fn + Shift")
    func loadsLegacyShortcutPreferences() {
        let json = #"{"shortcut":{"keyCode":49,"modifiers":6},"localeIdentifier":"en_AU"}"#
        defaults.set(Data(json.utf8), forKey: UserDefaultsPreferencesStore.key)

        #expect(UserDefaultsPreferencesStore(defaults: defaults).load() == AppPreferences(localeIdentifier: "en_AU"))
    }
}

@Suite("AppPreferences")
struct AppPreferencesTests {
    @Test("defaults dictate in the given locale")
    func defaultsUseLocale() {
        #expect(
            AppPreferences.defaults(locale: Locale(identifier: "en_AU")) == AppPreferences(localeIdentifier: "en_AU"))
    }
}

/// `UserDefaults` that never reaches cfprefsd or disk (a real suite leaves a plist in ~/Library/Preferences).
final class InMemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: nil)!
    }

    override func object(forKey defaultName: String) -> Any? { values[defaultName] }
    override func data(forKey defaultName: String) -> Data? { values[defaultName] as? Data }
    override func set(_ value: Any?, forKey defaultName: String) { values[defaultName] = value }
    override func removeObject(forKey defaultName: String) { values[defaultName] = nil }
}
