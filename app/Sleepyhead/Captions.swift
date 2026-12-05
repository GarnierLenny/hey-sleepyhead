import Foundation

/// What was typed while filming: every state of the text field and when, typos included. It goes to the server with
/// the clip, and the app replays it in the bubble over the clip (Signed.swift). Since 1.1 nothing is drawn into the
/// video itself; older clips carry their words in the picture and come with no keystrokes.
nonisolated enum Captions {
  struct Stroke: Codable, Sendable, Equatable {
    /// Seconds since filming started.
    var at: TimeInterval
    var text: String
  }

  /// What the field showed `time` seconds into the clip.
  static func text(_ strokes: [Stroke], at time: TimeInterval) -> String { strokes.last { $0.at <= time }?.text ?? "" }

  /// The keystrokes as the x-strokes header: base64 JSON, thinned (the last one always kept) until it fits the
  /// server's 14,000 characters.
  static func header(_ strokes: [Stroke]) -> String? {
    var kept = strokes
    while true {
      guard let data = try? JSONEncoder().encode(kept) else { return nil }
      let header = data.base64EncodedString()
      if header.count <= 14_000 || kept.count <= 1 { return header }
      kept = kept.enumerated().filter { $0.offset % 2 == 1 || $0.offset == kept.count - 1 }.map(\.element)
    }
  }
}
