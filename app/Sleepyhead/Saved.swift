import Foundation
import Observation

/// A voice you sent once, kept on this phone to send again on a night you don't have time to record.
struct SavedAlarm: Codable, Identifiable, Equatable {
  var id: UUID
  var file: String
  var created: Date
  var duration: TimeInterval
  var say: String
  /// `say` is a dare. Optional: alarms saved by 1.0 have no such key.
  var dare: Bool?
}

/// Every recording you send, newest first, kept in Application Support. Only on this phone: deleting the app or
/// unpairing deletes them.
// ponytail: on this phone only, by his call (29 Nov). Move to the server if people want them on a new phone.
@Observable
final class SavedAlarms {
  static let shared = SavedAlarms()
  private(set) var all: [SavedAlarm] = []
  private let folder = URL.applicationSupportDirectory.appending(path: "Saved")
  private var index: URL { folder.appending(path: "index.json") }

  init() {
    all = (try? JSONDecoder().decode([SavedAlarm].self, from: Data(contentsOf: index))) ?? []
  }

  func url(of alarm: SavedAlarm) -> URL { folder.appending(path: alarm.file) }

  @discardableResult
  func add(voice: URL, duration: TimeInterval, say: String, dare: Bool = false) -> SavedAlarm? {
    let id = UUID()
    let file = "\(id.uuidString.prefix(8)).caf"
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try FileManager.default.copyItem(at: voice, to: folder.appending(path: file))
    } catch {
      return nil  // keeping a copy is a nicety: the alarm itself was already sent
    }
    let alarm = SavedAlarm(id: id, file: file, created: .now, duration: duration, say: say, dare: dare)
    all.insert(alarm, at: 0)
    save()
    return alarm
  }

  func delete(_ alarm: SavedAlarm) {
    try? FileManager.default.removeItem(at: url(of: alarm))
    all.removeAll { $0.id == alarm.id }
    save()
  }

  func deleteAll() {
    try? FileManager.default.removeItem(at: folder)
    all = []
  }

  private func save() {
    try? JSONEncoder().encode(all).write(to: index)
  }
}
