import Foundation

/// What a spoken phrase does on the Mac: type text, or press a key ("new line", "delete that").
public enum VoiceAction: Equatable {
    case type(String)
    case newLine
    case deleteLast
}

/// Turns recognised phrases into text typed on the Mac, so phrases spoken with pauses read as one sentence.
public enum VoiceText {
    /// Spoken commands, matched against the whole phrase (case and trailing punctuation ignored).
    static let commands: [String: VoiceAction] = [
        "new line": .newLine, "newline": .newLine, "new paragraph": .newLine,
        "press return": .newLine, "press enter": .newLine,
        "delete that": .deleteLast, "scratch that": .deleteLast, "undo that": .deleteLast,
    ]

    public static func action(for phrase: String) -> VoiceAction? {
        let trimmed = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let key = trimmed.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".!?,;: "))
        if let command = commands[key] { return command }
        return .type(trimmed)
    }

    /// The exact text to type for `next`, given what was typed just before it (nil at the start or after a new line).
    /// Adds the joining space, and starts mid-sentence phrases in lower case.
    public static func join(previous: String?, next: String) -> String {
        let next = next.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let previous, !previous.isEmpty, let first = next.first else { return next }
        let noSpaceBefore: Set<Character> = [".", ",", "!", "?", ";", ":", ")", "'", "’"]
        if noSpaceBefore.contains(first) { return next }
        var text = next
        let endsSentence = previous.last.map { ".!?".contains($0) } ?? true
        if !endsSentence && first.isUppercase && !keepsCapital(firstWord(of: next)) {
            text = first.lowercased() + next.dropFirst()
        }
        if previous.last?.isWhitespace == true { return text }
        return " " + text
    }

    static func firstWord(of s: String) -> String {
        String(s.prefix { !$0.isWhitespace && !",.!?;:".contains($0) })
    }

    /// "I", "I'm", acronyms ("USB") and words with inner capitals ("iPhone", "McDonald") keep their case.
    static func keepsCapital(_ word: String) -> Bool {
        if word == "I" || word.hasPrefix("I'") || word.hasPrefix("I’") { return true }
        let letters = word.filter(\.isLetter)
        if letters.count > 1 && letters.allSatisfy(\.isUppercase) { return true }
        return letters.dropFirst().contains(where: \.isUppercase)
    }
}

/// A spoken answer to "Can I run this?": true for yes, false for no, nil when it's something else to pass on.
public enum VoiceReply {
    static let yes = ["yes", "yeah", "yep", "yup", "sure", "ok", "okay", "go ahead", "do it", "allow", "allow it",
                      "sounds good", "please do", "go for it", "run it", "yes please", "of course", "absolutely"]
    static let no = ["no", "nope", "nah", "not now", "don't", "do not", "skip", "skip it", "stop", "cancel",
                     "no thanks", "no thank you", "don't do that", "leave it", "not yet"]

    public static func parse(_ phrase: String) -> Bool? {
        let words = phrase.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: CharacterSet.letters.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }
        guard !words.isEmpty, words.count <= 6 else { return nil }
        let text = words.joined(separator: " ")
        func starts(_ list: [String]) -> Bool { list.contains { text == $0 || text.hasPrefix($0 + " ") } }
        if starts(no) { return false }
        if starts(yes) { return true }
        return nil
    }
}
