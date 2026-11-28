import AlarmKit
import Foundation
import Observation
import UIKit
import UserNotifications
import os

@Observable
final class AppModel {
  static let shared = AppModel()
  private let log = Logger(subsystem: "com.lennygarnier.sleepy", category: "model")

  // ponytail: the token sits in UserDefaults; move it to the Keychain if the app ever holds anything sensitive.
  private(set) var token: String? = UserDefaults.standard.string(forKey: "token")
  var state: PairState?
  var error: String?
  /// The alarm to answer, set when the alarm's Reply button opens the app.
  var replying: String?

  var isPaired: Bool { state?.partner != nil }

  func pair(name: String, code: String?) async {
    var body: [String: Any] = ["name": name, "tz": TimeZone.current.identifier]
    if let code, !code.isEmpty { body["code"] = code }
    do {
      let joined: Joined = try Api.decode(try await Api.request("POST", "pair", token: nil, json: body))
      token = joined.token
      UserDefaults.standard.set(joined.token, forKey: "token")
      error = nil
      await refresh()
      await askForNotifications()
    } catch {
      self.error = error.localizedDescription
    }
  }

  func refresh() async {
    guard let token else { return }
    do {
      let state: PairState = try Api.decode(try await Api.request("GET", "me", token: token))
      self.state = state
      error = nil
      if state.partner != nil { await Scheduler.sync(state: state, token: token) }
    } catch let e as ApiError where e.code == "unauthorized" {
      forget()  // the pair was deleted from the other phone
    } catch {
      log.error("refresh failed: \(error.localizedDescription, privacy: .public)")
      self.error = error.localizedDescription
    }
  }

  func setWindow(_ window: Window) async {
    guard let token else { return }
    state?.me.window = window
    do {
      _ = try await Api.request(
        "PUT", "me", token: token, json: ["winStart": window.start, "winEnd": window.end, "tz": TimeZone.current.identifier])
      await refresh()
    } catch {
      self.error = error.localizedDescription
    }
  }

  /// Sends the recorded voice as the partner's next alarm.
  func send(voice: URL, at fireAt: Date) async throws {
    guard let token else { return }
    let audio = try Data(contentsOf: voice)
    var req = URLRequest(url: Api.base.appending(path: "alarm").query(["fireAt": fireAt.formatted(.iso8601)]))
    req.httpMethod = "POST"
    req.httpBody = audio
    req.setValue("audio/x-caf", forHTTPHeaderField: "content-type")
    req.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
    try await upload(req)
    await refresh()
  }

  func sendReply(clip: URL, to alarmID: String) async throws {
    guard let token else { return }
    var req = URLRequest(url: Api.base.appending(path: "reply").query(["alarmId": alarmID]))
    req.httpMethod = "POST"
    req.httpBody = try Data(contentsOf: clip)
    req.setValue("video/mp4", forHTTPHeaderField: "content-type")
    req.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
    try await upload(req)
  }

  func downloadReply(_ reply: ReplyRef) async throws -> URL {
    let file = URL.cachesDirectory.appending(path: "reply-\(reply.id.prefix(8)).mp4")
    if FileManager.default.fileExists(atPath: file.path) { return file }
    var req = URLRequest(url: Api.base.appending(path: "reply").query(["id": reply.id]))
    req.setValue("Bearer \(token ?? "")", forHTTPHeaderField: "authorization")
    let (data, response) = try await URLSession.shared.data(for: req)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ApiError(code: "no_clip") }
    try data.write(to: file)
    return file
  }

  func unpair() async {
    if let token { _ = try? await Api.request("DELETE", "me", token: token) }
    forget()
  }

  private func forget() {
    for alarm in (try? AlarmManager.shared.alarms) ?? [] { try? AlarmManager.shared.cancel(id: alarm.id) }
    let defaults = UserDefaults.standard
    for key in ["token", Keys.window, Keys.timeZone, Keys.lastVoice, Keys.lastVoiceAlarm, Keys.scheduledKey] {
      defaults.removeObject(forKey: key)
    }
    try? FileManager.default.removeItem(at: Scheduler.sounds)
    token = nil
    state = nil
  }

  private func upload(_ req: URLRequest) async throws {
    let (data, response) = try await URLSession.shared.data(for: req)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200..<300).contains(status) else {
      let code = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["code"] as? String
      throw ApiError(code: code ?? "http_\(status)")
    }
  }

  // MARK: Push

  func askForNotifications() async {
    let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    if granted { UIApplication.shared.registerForRemoteNotifications() }
  }

  func savePushToken(_ data: Data) async {
    guard let token else { return }
    let hex = data.map { String(format: "%02x", $0) }.joined()
    #if DEBUG
      let env = "sandbox"
    #else
      let env = "production"
    #endif
    _ = try? await Api.request("PUT", "me", token: token, json: ["pushToken": hex, "pushEnv": env])
  }
}
