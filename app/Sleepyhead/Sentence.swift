import Foundation

/// The sentence a sleeper types to end the alarm. Letters forgive (capitals, accents, punctuation, spaces); emojis
/// don't: they must be the same ones, in the same order. Hunting for ☀️ on the emoji keyboard is the joke.
nonisolated enum Sentence {
  static let maxLength = 40
  static let maxEmoji = 3

  /// A picture emoji, not a digit, # or © that Unicode also files under emoji.
  static func isEmoji(_ character: Character) -> Bool {
    character.unicodeScalars.contains { (scalar: Unicode.Scalar) in
      scalar.properties.isEmoji && (scalar.properties.isEmojiPresentation || scalar.value > 0x238C)
    }
  }

  static func emojiCount(_ text: String) -> Int { text.filter(isEmoji).count }

  /// Within the limits: 40 characters (an emoji is one), 3 emojis.
  static func clamp(_ text: String) -> String {
    var emoji = 0
    var kept = ""
    for character in text.replacingOccurrences(of: "\n", with: " ") {
      if kept.count >= maxLength { break }
      if isEmoji(character) {
        emoji += 1
        if emoji > maxEmoji { continue }
      }
      kept.append(character)
    }
    return kept
  }

  static func matches(_ typed: String, _ wanted: String) -> Bool {
    let goal = tokens(wanted)
    if goal.isEmpty {  // nothing but punctuation: then it has to be the same thing
      return typed.trimmingCharacters(in: .whitespacesAndNewlines) == wanted.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return tokens(typed) == goal
  }

  /// The letters between emojis, folded, and each emoji as itself (minus the invisible selector some keyboards add).
  static func tokens(_ text: String) -> [String] {
    var out: [String] = []
    var letters = ""
    for character in text {
      if isEmoji(character) {
        if !letters.isEmpty { out.append(letters) }
        letters = ""
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: character.unicodeScalars.filter { (scalar: Unicode.Scalar) in scalar.value != 0xFE0F })
        out.append(String(scalars))
      } else {
        letters += fold(String(character))
      }
    }
    if !letters.isEmpty { out.append(letters) }
    return out
  }

  static func fold(_ text: String) -> String {
    String(
      text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        .filter { $0.isLetter || $0.isNumber })
  }

  /// Ready-made sentences for a night without ideas. `me` is the sender's first name.
  static func ideas(me: String) -> [String] {
    [
      "I'm up, I promise",
      "Good morning sunshine ☀️",
      "I will not snooze 🙅",
      "I love you more than my pillow 🛏️",
      "Coffee first ☕ then I'm yours",
      "\(me) is the best alarm ever ⏰",
      "Up and shining ✨",
      "Today I crush it 💪",
    ].map(clamp)
  }

  /// Ready-made dares: something to do on camera, half asleep, before the alarm stops.
  static let dares = [
    "Do the Egyptian dance 💃",
    "10 squats, right now",
    "Sing me good morning 🎤",
    "Show me your bed hair",
    "Open the curtains and wave ☀️",
    "Your best runway walk",
  ].map(Sentence.clamp)

  #if DEBUG
    /// Run at launch in debug builds.
    static func check() {
      assert(matches("Im up I promise", "I'm up, I promise"))
      assert(matches("  i'm UP, i promise!! ", "I'm up, I promise"))
      assert(matches("deja leve", "Déjà levé"))
      assert(!matches("I'm up, I promis", "I'm up, I promise"))
      assert(!matches("", "I'm up"))
      assert(matches("good morning sunshine ☀️", "Good morning sunshine ☀️"))
      assert(matches("good morning sunshine ☀", "Good morning sunshine ☀️"))  // with or without the selector
      assert(!matches("good morning sunshine 🌞", "Good morning sunshine ☀️"))  // not that sun
      assert(!matches("good morning sunshine", "Good morning sunshine ☀️"))
      assert(!matches("☀️ good morning sunshine", "Good morning sunshine ☀️"))  // order counts
      assert(matches("❤️", " ❤️ "))
      assert(!matches("", "❤️"))
      assert(clamp(String(repeating: "a", count: 50)).count == maxLength)
      assert(emojiCount(clamp("☀️☀️☀️☀️ hi")) == maxEmoji)
      assert(!isEmoji("1") && !isEmoji("#") && isEmoji("☀️") && isEmoji("☕") && isEmoji("👩‍❤️‍👨"))
      assert(ideas(me: "Alex").allSatisfy { $0.count <= maxLength && emojiCount($0) <= maxEmoji })
      assert(dares.allSatisfy { $0.count <= maxLength && emojiCount($0) <= maxEmoji })
    }
  #endif
}
