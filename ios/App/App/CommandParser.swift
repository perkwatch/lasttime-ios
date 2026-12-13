import Foundation

/// The commands the voice layer understands. Raw values are the wire
/// values of POST /api/lasttime/voice (see VOICE-ENDPOINT-CONTRACT.md).
enum BabyCommand: String, Sendable {
    case fed
    case diaper
    case napStart = "nap_start"
    case napEnd = "nap_end"
    case fellAsleep = "fell_asleep"
    case wokeUp = "woke_up"
    case awake
    case asleep
    case tummyTime = "tummy_time"
    case fussyStart = "fussy_start"
    case fussyStop = "fussy_stop"
}

struct ParsedCommand: Equatable, Sendable {
    let command: BabyCommand
    let ounces: Double?
}

/// Turns one dictated sentence ("Fed six ounces", "woke up") into a
/// tracker command. Pure and deterministic; the case table in
/// INTENT-DESIGN.md (mirrored 1:1 by tests/parser_mirror_test.py)
/// fully specifies this behavior.
enum CommandParser {

    private static let numberWords: [String: Double] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
        "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11,
        "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15,
        "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19,
        "twenty": 20, "thirty": 30,
    ]

    static func parse(_ raw: String) -> ParsedCommand? {
        // Normalize: lowercase, unify apostrophes, keep letters/digits/'.',
        // collapse whitespace, pad so phrase checks hit word boundaries.
        var text = raw.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        text = text.filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == " " }
        let tokens = text.split(separator: " ").map(String.init)
        guard !tokens.isEmpty else { return nil }
        let padded = " " + tokens.joined(separator: " ") + " "

        let ounces = extractOunces(tokens: tokens, text: padded)

        func has(_ phrase: String) -> Bool { padded.contains(" \(phrase) ") }
        func hasWord(_ word: String) -> Bool { tokens.contains(word) }

        // Order matters: the most specific phrases win first, so
        // "fell asleep" never degrades to "asleep" and "started nap"
        // never degrades to a bare state word.
        let command: BabyCommand
        if has("started nap") || has("nap started") || has("start nap") || has("starting nap") {
            command = .napStart
        } else if has("ended nap") || has("nap ended") || has("end nap") || has("ending nap") {
            command = .napEnd
        } else if has("fussy spell is over") || has("fussy spell over") || has("fussy spell is done") || has("fussy spell done") || has("fussy spell stopped") || has("fussy spell settled") || has("fussy spell ended") || has("stopped fussing") || has("calmed down") || has("settled down") {
            command = .fussyStop
        } else if has("fussy spell started") || has("fussy spell") || has("started fussing") || hasWord("fussing") || hasWord("fussy") {
            command = .fussyStart
        } else if has("tummy time") || hasWord("tummy") {
            command = .tummyTime
        } else if has("fell asleep") || has("fall asleep") || has("falls asleep") || has("falling asleep") {
            command = .fellAsleep
        } else if has("woke up") || has("wake up") || has("wakes up") || has("waking up") || has("woken up") {
            command = .wokeUp
        } else if hasWord("diaper") {
            command = .diaper
        } else if hasWord("fed") || hasWord("feed") || hasWord("feeding") {
            command = .fed
        } else if hasWord("awake") {
            command = .awake
        } else if hasWord("asleep") {
            command = .asleep
        } else {
            return nil
        }

        // An amount only ever rides on a feeding.
        return ParsedCommand(command: command, ounces: command == .fed ? ounces : nil)
    }

    /// Finds "<number> oz|ounce|ounces" with the number as digits
    /// ("6", "6.5") or as a number word ("six"), including the
    /// compounds "<number word> and a half" ("six and a half" = 6.5)
    /// and "<number word> and a quarter" ("six and a quarter" =
    /// 6.25). Returns nil when no amount was spoken.
    private static func extractOunces(tokens: [String], text: String) -> Double? {
        if let regex = try? NSRegularExpression(pattern: #"([0-9]+(?:\.[0-9]+)?)\s*(?:oz|ounces?)\b"#),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let range = Range(match.range(at: 1), in: text),
           let value = Double(text[range]) {
            return value
        }
        for (index, token) in tokens.enumerated() where token == "ounce" || token == "ounces" || token == "oz" {
            if index >= 4, tokens[index - 1] == "half" || tokens[index - 1] == "quarter",
               tokens[index - 2] == "a", tokens[index - 3] == "and",
               let base = numberWords[tokens[index - 4]] {
                return base + (tokens[index - 1] == "half" ? 0.5 : 0.25)
            }
            if index > 0, let value = numberWords[tokens[index - 1]] {
                return value
            }
        }
        return nil
    }
}
