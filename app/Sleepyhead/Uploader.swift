import Foundation
import os

/// Sends a morning's clip through iOS's background upload: it keeps going with the phone locked or the app in the
/// background, and iOS wakes the app to say how it went. (Swiping the app away in the app switcher cancels it: iOS's rule.)
/// State is only touched on the session's own serial delegate queue, hence `@unchecked Sendable`.
nonisolated final class ReplyUploader: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  static let shared = ReplyUploader()
  private static let identifier = "com.heysleepyhead.app.reply-upload"

  /// iOS's "done" for a launch it made only for these uploads.
  @MainActor var finishedEvents: (() -> Void)?
  private var session: URLSession!
  /// The server's answer per task, for its error code.
  private var bodies: [Int: Data] = [:]
  private let log = Logger(subsystem: "com.heysleepyhead.app", category: "upload")

  override private init() {
    super.init()
    let config = URLSessionConfiguration.background(withIdentifier: Self.identifier)
    config.sessionSendsLaunchEvents = true
    config.isDiscretionary = false
    session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
  }

  /// `file` must stay where it is until the upload ends.
  func send(_ request: URLRequest, file: URL, alarmID: String) {
    let task = session.uploadTask(with: request, fromFile: file)
    task.taskDescription = alarmID
    task.resume()
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    bodies[dataTask.taskIdentifier, default: Data()].append(data)
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
    let body = bodies.removeValue(forKey: task.taskIdentifier) ?? Data()
    var problem: String?
    if error != nil {
      problem = "offline"
    } else if !(200..<300).contains(status) {
      problem = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["code"] as? String ?? "http_\(status)"
    }
    log.info("upload done: \(problem ?? "sent", privacy: .public)")
    let alarmID = task.taskDescription ?? ""
    Task { @MainActor in AppModel.shared.uploadFinished(alarmID: alarmID, problem: problem) }
  }

  func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
    Task { @MainActor in
      self.finishedEvents?()
      self.finishedEvents = nil
    }
  }
}
