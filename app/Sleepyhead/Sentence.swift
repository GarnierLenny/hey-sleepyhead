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

  /// How each typed character reads against the sentence, by the same rules as `matches`: letters and emojis are
  /// checked against the sentence's at the same place (a typo is one wrong letter); spaces and punctuation never count.
  enum Mark: Equatable { case right, wrong, ignored }

  static func marks(_ typed: String, _ wanted: String) -> [Mark] {
    let goal = wanted.compactMap(unit)
    var next = 0
    return typed.map { character in
      guard let unit = unit(character) else { return .ignored }
      defer { next += 1 }
      return next < goal.count && goal[next] == unit ? .right : .wrong
    }
  }

  /// The sentence as it's being typed, one mark per character of it: right or wrong where something was typed at
  /// that place, nil where nothing was yet. A space or punctuation counts as reached once the letter before it is.
  static func progress(_ typed: String, _ wanted: String) -> [Mark?] {
    let got = typed.compactMap(unit)
    var next = 0
    return wanted.map { character in
      guard let unit = unit(character) else { return next > 0 && next <= got.count ? .ignored : nil }
      defer { next += 1 }
      guard next < got.count else { return nil }
      return got[next] == unit ? .right : .wrong
    }
  }

  /// One character as matching sees it: a folded letter, an emoji minus its selector, or nil when it doesn't count.
  private static func unit(_ character: Character) -> String? {
    if isEmoji(character) {
      var scalars = String.UnicodeScalarView()
      scalars.append(contentsOf: character.unicodeScalars.filter { (scalar: Unicode.Scalar) in scalar.value != 0xFE0F })
      return String(scalars)
    }
    let folded = fold(String(character))
    return folded.isEmpty ? nil : folded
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

  /// Ready-made dares, by family like the alarm sounds: something to do on camera, half asleep, in 8 seconds.
  static let dareFamilies: [(name: String, line: String, dares: [String])] = [
    (
      "Dance", "Shake it awake",
      ["Do the Egyptian dance 💃", "Your best runway walk", "Moonwalk to the door 🌙", "Dance like nobody's watching 🕺",
       "Do the robot 🤖", "Your best disco pose 🪩"]
    ),
    (
      "Workout", "Get the blood going",
      ["5 squats, right now", "3 push-ups 💪", "5 jumping jacks ⭐", "Touch your toes, slowly", "Plank for 8 seconds",
       "Shadowbox the morning 🥊"]
    ),
    (
      "Animals", "Wild ones",
      ["Stretch like a cat 🐈", "Be a chicken 🐔", "Walk like a dinosaur 🦖", "Hop like a bunny 🐰", "Howl like a wolf 🐺",
       "Waddle like a penguin 🐧"]
    ),
    (
      "Silly", "Made for the clip",
      ["Air guitar solo 🎸", "Wake up in slow motion 🐌", "The floor is lava! 🌋", "Be a statue 🗿",
       "Pretend you just won an Oscar 🏆", "Sword fight an invisible ninja 🥷"]
    ),
    (
      "Voice", "Sing it, say it",
      ["Sing me good morning 🎤", "Opera voice: I'm awake! 🎭", "Rap what you'll do today", "Your best news anchor voice 📺",
       "Good morning in 3 languages", "Whisper me a secret 🤫"]
    ),
    (
      "Faces", "Close-ups",
      ["Show me your bed hair", "Your most dramatic yawn 🥱", "Your angriest morning face 😠", "Your supermodel pose 📸",
       "Three slow winks 😉", "Smile like it's picture day"]
    ),
    (
      "Out of bed", "Proof they're up",
      ["Open the curtains and wave ☀️", "Show me the sky outside", "Drink a glass of water 💧", "Make your bed, fast 🛏️",
       "Splash your face with water 💦", "Show me your breakfast 🥐"]
    ),
    (
      "Love", "Just for you",
      ["Blow me a kiss 💋", "One thing you love about me ❤️", "Make a heart with your hands 🫶", "Say my name like a movie star",
       "Hug your pillow like it's me 🤗", "Your best I-miss-you face 🥺"]
    ),
  ]
  static let dares = dareFamilies.flatMap(\.dares)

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
      assert(marks("goid", "Good morning") == [.right, .right, .wrong, .right])  // a typo is one letter
      assert(marks("Im, up", "I'm up") == [.right, .right, .ignored, .ignored, .right, .right])
      assert(marks("up!!x", "up") == [.right, .right, .ignored, .ignored, .wrong])  // past the end is wrong
      assert(marks("hi ☀", "Hi ☀️") == [.right, .right, .ignored, .right])  // with or without the selector
      assert(marks("hi 🌞", "Hi ☀️").last == .wrong)
      assert(marks("déjà", "Deja").allSatisfy { $0 == .right })
      assert(progress("gx", "Good") == [.right, .wrong, nil, nil])
      assert(progress("gxod", "Good") == [.right, .wrong, .right, .right])  // letters after a typo still light up
      assert(progress("i", "I'm up") == [.right, .ignored, nil, nil, nil, nil])
      assert(progress("", "Hi") == [nil, nil])
      assert(!matches("", "❤️"))
      assert(clamp(String(repeating: "a", count: 50)).count == maxLength)
      assert(emojiCount(clamp("☀️☀️☀️☀️ hi")) == maxEmoji)
      assert(!isEmoji("1") && !isEmoji("#") && isEmoji("☀️") && isEmoji("☕") && isEmoji("👩‍❤️‍👨"))
      assert(ideas(me: "Alex").allSatisfy { $0.count <= maxLength && emojiCount($0) <= maxEmoji })
      assert(dares.allSatisfy { clamp($0) == $0 })  // each within the limits as written
      assert(Set(dares).count == dares.count)  // a dare in one family only: rows are found by their words
    }
  #endif
}
