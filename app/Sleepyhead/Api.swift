import Foundation

/// Minutes after midnight, in that person's own time zone. Never wraps midnight.
struct Window: Codable, Equatable {
  var start: Int
  var end: Int
}

struct Person: Codable {
  var name: String
  var tz: String
  var window: Window
  /// Monday to Sunday: that day's window, or nil for a day off. Older servers send none.
  var schedule: [Window?]?
  /// They picked a wake-up time. False only after joining from 1.0.2 on, until they do; older servers send none.
  var windowSet: Bool?
  /// Their face: an emoji, "photo:<version>" (GET /face), or nil for their initial. Older servers send none.
  var face: String?
  var timeZone: TimeZone { TimeZone(identifier: tz) ?? .current }
  /// Every day's window, Monday first.
  var days: [Window?] { schedule?.count == 7 ? schedule! : Array(repeating: window, count: 7) }
  /// Their next morning that hasn't ended yet, in their time zone.
  var nextMorning: Clock.Morning? { Clock.nextMorning(days, in: timeZone) }
}

struct AlarmRef: Codable, Equatable {
  var id: String
  var fireAt: Date
  /// The sentence to type before the alarm stops coming back, when whoever set it wrote one.
  var say: String?
  /// `say` is a dare instead: something to do on camera, filmed, before the alarm stops coming back.
  var dare: Bool?
  /// When that sentence was typed.
  var doneAt: Date?
}

struct ReplyRef: Codable, Equatable, Identifiable {
  var id: String
  var alarmId: String
  var created: Date
  /// When the alarm it answers rang (GET /replies only).
  var fireAt: Date?
  /// My own reply, my face (GET /replies only). Otherwise theirs.
  var fromMe: Bool?
  /// The emoji whoever recorded the alarm reacted with (GET /replies only).
  var reaction: String?
  /// It answered a dare, not a sentence (GET /replies only).
  var dare: Bool?
  /// The sentence typed, or the dare done (GET /replies only; older servers send none).
  var say: String?
  /// How it was typed, to replay over the clip ([] for a dare). Nil: an older clip, its words drawn into the picture.
  var strokes: [Captions.Stroke]?
  var mine: Bool { fromMe == true }
}

/// GET /replies
struct ReplyList: Codable {
  var replies: [ReplyRef]
}

/// GET /me
struct PairState: Codable {
  var me: Person
  var partner: Person?
  var code: String?
  /// The built-in demo pair (DEMO42) with Sam, for App Review.
  var demo: Bool?
  var incoming: AlarmRef?
  var sent: AlarmRef?
  var reply: ReplyRef?
  /// Someone in the pair has Plus: one subscription covers both.
  var plus: Bool?
}

struct Joined: Codable {
  var memberId: String
  var token: String
  var code: String
}

struct ApiError: LocalizedError {
  var code: String
  var errorDescription: String? {
    switch code {
    case "no_such_code": "No one has that code. Check it against their message, then try again."
    case "no_microphone": "The microphone is off for Hey Sleepyhead. Turn it on in Settings to record."
    case "empty_recording": "That recording came out empty. Try again."
    case "recording_failed": "The recording didn't start. Try again."
    case "no_sound": "That sound didn't load. Pick another one."
    case "clip_too_big": "That clip is too long to send. Try a shorter one."
    case "not_found": "That alarm is gone, so there's nothing to answer."
    case "pair_full": "That code already has two people."
    case "outside_window": "That minute is outside their wake window."
    case "day_off": "That's a day off for them now. Pick their next morning again."
    case "bad_window": "A range lasts 15 minutes to 3 hours, on the same day."
    case "bad_time": "Pick a time at least a minute from now."
    case "no_partner": "Your person hasn't joined yet."
    case "no_window": "They haven't picked a wake-up time yet."
    case "offline": "No connection. Try again."
    default: "Something went wrong (\(code)). Try again."
    }
  }
}

enum Api {
  /// Simulator: the local server (~/Self/sleepyhead/server on 8787). Device: Railway. A device can be pointed elsewhere with the launch argument `-apiBase <url>`.
  static var base: URL {
    if let custom = UserDefaults.standard.string(forKey: "apiBase"), let url = URL(string: custom) { return url }
    #if targetEnvironment(simulator)
      return URL(string: "http://localhost:8787")!
    #else
      return URL(string: "https://api-production-f42bd717.up.railway.app")!
    #endif
  }

  static let decoder: JSONDecoder = {
    let d = JSONDecoder()
    d.dateDecodingStrategy = .custom { decoder in
      let s = try decoder.singleValueContainer().decode(String.self)
      if let date = try? Date(s, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true)) { return date }
      return try Date(s, strategy: .iso8601)
    }
    return d
  }()

  static func request(
    _ method: String, _ path: String, token: String?, query: [String: String]? = nil, json: [String: Any]? = nil,
    body: Data? = nil, contentType: String? = nil
  ) async throws -> Data {
    let url = base.appending(path: path)
    var req = URLRequest(url: query.map { url.query($0) } ?? url)
    req.httpMethod = method
    if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "authorization") }
    if let json {
      req.httpBody = try JSONSerialization.data(withJSONObject: json)
      req.setValue("application/json", forHTTPHeaderField: "content-type")
    } else if let body {
      req.httpBody = body
      req.setValue(contentType, forHTTPHeaderField: "content-type")
    }
    let data: Data, response: URLResponse
    do { (data, response) = try await URLSession.shared.data(for: req) } catch { throw ApiError(code: "offline") }
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200..<300).contains(status) else {
      let code = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["code"] as? String
      throw ApiError(code: code ?? "http_\(status)")
    }
    return data
  }

  static func decode<T: Decodable>(_ data: Data) throws -> T { try decoder.decode(T.self, from: data) }
}

extension URL {
  /// Adds query items to a path built with `appending(path:)`.
  func query(_ items: [String: String]) -> URL {
    appending(queryItems: items.map { URLQueryItem(name: $0.key, value: $0.value) })
  }
}
