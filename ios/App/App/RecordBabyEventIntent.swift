import AppIntents
import Foundation

/// The voice entry point. Invoked by the App Shortcut phrases
/// ("Baby's Tracker" / "Baby's First Tracker"), Siri asks
/// "What happened?" and dictates the answer into `commandText`;
/// the intent parses it, records it through the voice endpoint,
/// and speaks the endpoint's confirmation back. It never opens
/// the app (openAppWhenRun = false), so it works from the lock
/// screen, over another app, and with the screen off via Hey Siri.
@available(iOS 16.0, *)
struct RecordBabyEventIntent: AppIntent {
    static var title: LocalizedStringResource = "Record Baby Event"
    static var description = IntentDescription(
        "Records a feed, diaper change, nap, or sleep event in Baby's First Tracker — the same entry a tap makes, in the same Today's history."
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "What happened?", requestValueDialog: "What happened?")
    var commandText: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let parsed = CommandParser.parse(commandText) else {
            return .result(dialog: IntentDialog(
                "I didn't catch a tracker command. Say fed, fed with ounces, diaper, started nap, ended nap, fell asleep, or woke up."
            ))
        }
        let outcome = await VoiceAPIClient.shared.record(command: parsed.command, ounces: parsed.ounces)
        switch outcome {
        case .recorded(let confirmation):
            // The endpoint's own sentence, e.g. "Recorded: Fed, 6 ounces".
            return .result(dialog: IntentDialog("\(confirmation)"))
        case .rejected(let message):
            // The tracker's own guard text, identical to what a tap shows
            // (e.g. "The log already shows the baby asleep — log a wake-up first.").
            return .result(dialog: IntentDialog("\(message)"))
        case .needsSignIn:
            return .result(dialog: IntentDialog(
                "Open Baby's First Tracker and sign in once, then try again."
            ))
        case .unreachable:
            return .result(dialog: IntentDialog(
                "I couldn't reach Baby's First Tracker just now, so nothing was recorded. Try again in a moment."
            ))
        }
    }
}
