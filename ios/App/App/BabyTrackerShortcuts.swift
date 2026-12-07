import AppIntents

/// Registers the voice phrases with Siri at install — this is the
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
                "Baby's Tracker",
                "\(.applicationName)",
                "Record in \(.applicationName)",
            ],
            shortTitle: "Record Baby Event",
            systemImageName: "mic.fill"
        )
    }

    static var shortcutTileColor: ShortcutTileColor = .orange
}
