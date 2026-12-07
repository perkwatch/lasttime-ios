import AppIntents

/// Registers the voice phrases with Siri at install — this is the
/// NOTE (build run, 2026-12-07): every phrase must contain the
/// applicationName token — appintentsmetadataprocessor rejects any
/// utterance without it ("Every App Shortcut utterance should
/// contain '${applicationName}'"), so a bare "Baby's Tracker" phrase
/// cannot be registered; Siri invocation uses the app name itself,
/// "Baby's First Tracker".
///
/// piece that makes voice "just do it": no one creates a shortcut,
/// adds anything, or sets anything up. Installing the app is the
/// whole setup; signing in to the app (which the family already
/// does) is what provisions the voice token.
@available(iOS 16.0, *)
struct BabyTrackerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RecordBabyEventIntent(),
            phrases: [
                "\(.applicationName)",
                "Record in \(.applicationName)",
                "Log in \(.applicationName)",
            ],
            shortTitle: "Record Baby Event",
            systemImageName: "mic.fill"
        )
    }

    static var shortcutTileColor: ShortcutTileColor = .orange
}
