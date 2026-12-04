import AVFoundation
import AlarmKit
import Foundation
import Observation
import UIKit
import UserNotifications
import os

@Observable
final class AppModel {
  static let shared = AppModel()
  private let log = Logger(subsystem: "com.heysleepyhead.app", category: "model")
  private let defaults = UserDefaults.standard

  // ponytail: the token sits in UserDefaults; move it to the Keychain if the app ever holds anything sensitive.
  private(set) var token: String? = UserDefaults.standard.string(forKey: "token")
  var state: PairState?
  var error: String?
  /// Set when the alarm's Reply button (or Home's) opens the reply camera.
  var replying: String?

  // MARK: First run

  /// Steps after pairing. Whoever starts the pair: wake time, alarms, the paywall, invite. Whoever joins: wake time,
  /// then straight to recording; their alarm permission comes after their first recording. They never pay.
  // From 1.0.2 the onboarding asks permissions and the paywall before pairing, and the wake-up time on Home:
  // after pairing, a starter only has the invite left. wakeTime and alarms remain for setups begun on 1.0.
  enum SetupStep: String { case wakeTime, alarms, invite, done }
  // An app set up before these steps existed has no stored step: it is done.
  private(set) var setup = SetupStep(rawValue: UserDefaults.standard.string(forKey: "setupStep") ?? "") ?? .done
  private(set) var startedThePair = UserDefaults.standard.object(forKey: "startedThePair") as? Bool ?? true
  private(set) var hasSentOnce = UserDefaults.standard.bool(forKey: "hasSentOnce")

  func advance(to step: SetupStep) {
    setup = step
    defaults.set(step.rawValue, forKey: "setupStep")
  }

  func finishWakeTime() {
    // A joiner goes straight to recording, unless an alarm is already waiting for them (the DEMO42 pair).
    advance(to: startedThePair || state?.incoming != nil ? .alarms : .done)
  }

  func finishAlarms() {
    advance(to: startedThePair && state?.partner == nil ? .invite : .done)
  }

  // MARK: Permissions, re-read whenever the app comes forward

  private(set) var alarms = AlarmManager.shared.authorizationState
  private(set) var camera = AVCaptureDevice.authorizationStatus(for: .video)
  private(set) var notifications = UNAuthorizationStatus.notDetermined

  func checkPermissions() async {
    alarms = AlarmManager.shared.authorizationState
    camera = AVCaptureDevice.authorizationStatus(for: .video)
    notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    if notifications == .authorized { UIApplication.shared.registerForRemoteNotifications() }
  }

  func askAlarms() async {
    let allowed = await Scheduler.authorize()
    await checkPermissions()
    // The demo pair: Sam's alarm starts its 2 minutes now, so a reviewer who took their time still hears it.
    if allowed, state?.demo == true, let token { _ = try? await Api.request("POST", "demo", token: token) }
    await refresh()  // schedules the alarm now that it's allowed
  }

  /// Camera and microphone, asked the evening before the first reply so 6 a.m. has no pop-up.
  func askCamera() async {
    if await AVCaptureDevice.requestAccess(for: .video) { _ = await AVAudioApplication.requestRecordPermission() }
    await checkPermissions()
  }

  func askNotifications() async {
    _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    await checkPermissions()
  }

  static func openSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
  }

  // MARK: What this phone remembers

  /// The voice that rang this morning, kept so Home can replay it and offer the reply after a Stop.
  struct Morning: Equatable {
    var alarmID: String
    var rangAt: Date
    var voice: URL
  }
  private(set) var morning: Morning?
  /// The sentence still to type, while this morning's alarm keeps coming back.
  private(set) var gate: Gate?
  private(set) var hasReplied = false
  private(set) var hasLastVoice = false
  private(set) var replyThumbnail: UIImage?
  private var thumbnailFor: String?
  /// Every reply sent to me, newest first: the wall of mornings.
  private(set) var replies: [ReplyRef] = []
  /// First frames of replies, by reply id.
  private(set) var thumbnails: [String: UIImage] = [:]

  /// The alarm's second button asked for the reply or typing screen. Safe to call from both sides of the race:
  /// the button's own code, and the app coming forward.
  func openPendingReply() {
    reloadLocal()  // the screen needs to know whether a sentence is waiting
    guard let pending = defaults.string(forKey: Keys.pendingReply) else { return }
    defaults.removeObject(forKey: Keys.pendingReply)
    replying = pending
  }

  func reloadLocal() {
    gate = Gate.stored.flatMap { $0.isLive ? $0 : nil }
    let id = defaults.string(forKey: Keys.lastVoiceAlarm)
    let name = defaults.string(forKey: Keys.lastVoice)
    hasLastVoice = name != nil
    hasReplied = id != nil && defaults.string(forKey: Keys.repliedAlarm) == id
    let rangAt = Date(timeIntervalSince1970: defaults.double(forKey: Keys.lastVoiceAt))
    if let id, let name, rangAt < .now, Date.now.timeIntervalSince(rangAt) < 12 * 3600 {
      morning = Morning(alarmID: id, rangAt: rangAt, voice: Scheduler.sounds.appending(path: name))
    } else {
      morning = nil
    }
  }

  // MARK: The pair

  func pair(name: String, code: String?) async {
    // No wake-up time yet: it's picked on Home, and nothing can be set for this phone until it is.
    var body: [String: Any] = ["name": name, "tz": TimeZone.current.identifier, "windowSet": false]
    if let code, !code.isEmpty { body["code"] = code }
    do {
      let joined: Joined = try Api.decode(try await Api.request("POST", "pair", token: nil, json: body))
      token = joined.token
      defaults.set(joined.token, forKey: "token")
      startedThePair = code == nil
      defaults.set(startedThePair, forKey: "startedThePair")
      error = nil
      advance(to: startedThePair ? .invite : .done)
      await refresh()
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
      // Playing the other side of a test pair: this phone's alarms are yours, so they're left alone.
      if state.partner != nil, !playingThem { await Scheduler.sync(state: state, token: token) }
      await loadReplies(token: token, latest: state.reply)
    } catch let e as ApiError where e.code == "unauthorized" {
      forget()  // the pair was deleted from the other phone
    } catch {
      log.error("refresh failed: \(error.localizedDescription, privacy: .public)")
      self.error = error.localizedDescription
    }
    reloadLocal()
  }

  /// The same window on every day (the first-run step).
  func setWindow(_ window: Window) async { await setSchedule(Array(repeating: window, count: 7)) }

  /// Monday to Sunday: a window, or nil for a day off.
  func setSchedule(_ days: [Window?]) async {
    guard let token else { return }
    state?.me.schedule = days
    let json: [Any] = days.map { $0.map { ["start": $0.start, "end": $0.end] as Any } ?? NSNull() }
    do {
      _ = try await Api.request("PUT", "me", token: token, json: ["schedule": json, "tz": TimeZone.current.identifier])
      await refresh()
    } catch {
      self.error = error.localizedDescription
    }
  }

  /// The sentence was typed: the alarm stops coming back, and whoever set it is told.
  func gateTyped() async {
    guard let gate else { return }
    self.gate = nil
    await Scheduler.gateDone()
    if let token {
      var req = URLRequest(url: Api.base.appending(path: "done").query(["alarmId": gate.alarmID]))
      req.httpMethod = "POST"
      req.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
      try? await upload(req)  // best effort: the alarm is already over on this phone
    }
    reloadLocal()
  }

  /// Sends the recorded voice as the partner's next alarm, with the sentence they'll have to type, if any.
  /// The voice of the alarm you sent last, kept on this phone: Home plays it from the sentence.
  private(set) var sentVoiceID = UserDefaults.standard.string(forKey: "sentVoice")
  var sentVoice: SavedAlarm? { SavedAlarms.shared.all.first { $0.id.uuidString == sentVoiceID } }
  /// The sound under (or instead of) that voice.
  private(set) var sentSound = UserDefaults.standard.string(forKey: "sentSound").flatMap(AlarmSound.init(rawValue:))

  /// `audio` is what rings (the voice, the sound, or one over the other); only `voice` is kept, to send again.
  /// With `dare`, `say` is something to do on camera rather than a sentence to type.
  func send(
    audio: URL, voice: URL?, sound: AlarmSound?, at fireAt: Date, say: String = "", dare: Bool = false,
    saveAs duration: TimeInterval? = nil, reusing: SavedAlarm? = nil
  ) async throws {
    guard let token else { return }
    var query = ["fireAt": fireAt.formatted(.iso8601)]
    if !say.isEmpty { query["say"] = say }
    if dare, !say.isEmpty { query["dare"] = "1" }
    var req = URLRequest(url: Api.base.appending(path: "alarm").query(query))
    req.httpMethod = "POST"
    req.httpBody = try Data(contentsOf: audio)
    req.setValue("audio/x-caf", forHTTPHeaderField: "content-type")
    req.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
    try await upload(req)
    // Every new recording is kept on this phone, to send again another night.
    let saved = voice.flatMap { voice in
      duration.flatMap { SavedAlarms.shared.add(voice: voice, duration: $0, say: say, dare: dare) }
    }
    let used = voice == nil ? nil : saved ?? reusing
    sentVoiceID = used?.id.uuidString
    defaults.set(sentVoiceID, forKey: "sentVoice")
    sentSound = sound
    defaults.set(sound?.rawValue, forKey: "sentSound")
    hasSentOnce = true
    defaults.set(true, forKey: "hasSentOnce")
    await refresh()
  }

  /// Sends the reply clip to whoever recorded the voice that last rang here.
  func sendReply(clip: URL) async throws {
    guard let token, let alarmID = defaults.string(forKey: Keys.lastVoiceAlarm) else { throw ApiError(code: "not_found") }
    var req = URLRequest(url: Api.base.appending(path: "reply").query(["alarmId": alarmID]))
    req.httpMethod = "POST"
    req.httpBody = try Data(contentsOf: clip)
    req.setValue("video/mp4", forHTTPHeaderField: "content-type")
    req.setValue("Bearer \(token)", forHTTPHeaderField: "authorization")
    try await upload(req)
    defaults.set(alarmID, forKey: Keys.repliedAlarm)
    reloadLocal()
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

  /// Their face for Home: the first frame of their latest reply.
  func loadReplyThumbnail() async {
    guard let reply = state?.reply else {
      replyThumbnail = nil
      thumbnailFor = nil
      return
    }
    guard thumbnailFor != reply.id else { return }
    thumbnailFor = reply.id
    replyThumbnail = await thumbnail(for: reply)
  }

  /// Plus on this phone, or anyone in the pair has it.
  var plus: Bool { Store.shared.subscribed || state?.plus == true }

  /// Bought or restored here: the pair gets Plus, so the other phone has it too.
  func plusBought() async {
    guard let token else { return }
    _ = try? await Api.request("PUT", "me", token: token, json: ["plus": true])
    await refresh()
  }

  /// My reaction to their morning, or "" to take it back. Shown at once; put back if it didn't send.
  func react(_ reply: ReplyRef, _ emoji: String) async {
    guard let token, let i = replies.firstIndex(where: { $0.id == reply.id }) else { return }
    let before = replies[i].reaction
    replies[i].reaction = emoji.isEmpty ? nil : emoji
    do {
      _ = try await Api.request("POST", "reaction", token: token, query: ["replyId": reply.id, "emoji": emoji])
    } catch {
      if let j = replies.firstIndex(where: { $0.id == reply.id }) { replies[j].reaction = before }
      self.error = error.localizedDescription
    }
  }

  /// The wall of mornings. An older server has no list: then it's just the latest reply.
  private func loadReplies(token: String, latest: ReplyRef?) async {
    if let data = try? await Api.request("GET", "replies", token: token), let list: ReplyList = try? Api.decode(data) {
      replies = list.replies
    } else {
      replies = latest.map { [$0] } ?? []
    }
  }

  /// A reply's first frame, kept in memory and in Caches so a clip is downloaded once.
  // ponytail: each frame costs one clip download; serve small thumbnails from the server if the wall gets long.
  func thumbnail(for reply: ReplyRef) async -> UIImage? {
    if let image = thumbnails[reply.id] { return image }
    let file = URL.cachesDirectory.appending(path: "thumb-\(reply.id.prefix(8)).jpg")
    if let image = UIImage(contentsOfFile: file.path) {
      thumbnails[reply.id] = image
      return image
    }
    guard let clip = try? await downloadReply(reply) else { return nil }
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: clip))
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: 480, height: 480)
    guard let frame = try? await generator.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)).image else { return nil }
    let image = UIImage(cgImage: frame)
    try? image.jpegData(compressionQuality: 0.8)?.write(to: file)
    thumbnails[reply.id] = image
    return image
  }

  /// Their newest reply, once, if it arrived in the last 12 hours and hasn't been shown: it opens full screen.
  func takeNewReply() -> ReplyRef? {
    guard let reply = state?.reply, defaults.string(forKey: "seenReply") != reply.id else { return nil }
    defaults.set(reply.id, forKey: "seenReply")
    return Date.now.timeIntervalSince(reply.created) < 12 * 3600 ? reply : nil
  }

  // MARK: Both sides (debug builds only)

  /// Debug builds: a test pair on this one phone, you and a partner you switch to, to set your own alarm. Your real
  /// pair's token waits aside until "Back to my real pair". Release builds: always false.
  var testPair: Bool {
    #if DEBUG
      defaults.string(forKey: Side.me) != nil
    #else
      false
    #endif
  }

  /// Signed in as the test partner, not as you.
  var playingThem: Bool {
    #if DEBUG
      token != nil && token == defaults.string(forKey: Side.them)
    #else
      false
    #endif
  }

  #if DEBUG
    private enum Side {
      static let real = "debugRealToken", me = "debugMe", them = "debugThem"
    }

    /// Your real pair (if this phone has one) waits aside; "End" brings it back.
    var realPairAside: Bool { defaults.string(forKey: Side.real) != nil }

    /// From Settings (you're paired) or from the first-run choice (`me` is the name just typed).
    func startTestPair(me name: String? = nil, partner: String) async {
      let tz = TimeZone.current.identifier
      do {
        // You start it with no wake-up time, like a new user: Home asks for one first.
        let me: Joined = try Api.decode(
          try await Api.request("POST", "pair", token: nil, json: ["name": name ?? state?.me.name ?? "Me", "tz": tz, "windowSet": false]))
        let them: Joined = try Api.decode(
          try await Api.request("POST", "pair", token: nil, json: ["name": partner, "tz": tz, "code": me.code]))
        if let token { defaults.set(token, forKey: Side.real) }
        defaults.set(me.token, forKey: Side.me)
        defaults.set(them.token, forKey: Side.them)
        use(me.token)
        await refresh()
      } catch {
        self.error = error.localizedDescription
      }
    }

    func switchSide() async {
      guard let me = defaults.string(forKey: Side.me), let them = defaults.string(forKey: Side.them) else { return }
      use(playingThem ? me : them)
      await refresh()
    }

    /// Deletes the test pair and signs your real pair back in; its alarm is set again on the refresh.
    func endTestPair() async {
      if let me = defaults.string(forKey: Side.me) { _ = try? await Api.request("DELETE", "me", token: me) }
      let real = defaults.string(forKey: Side.real)
      for key in [Side.real, Side.me, Side.them, Keys.gate, Keys.scheduledKey] { defaults.removeObject(forKey: key) }
      guard let real else { return forget() }
      use(real)
      await refresh()
    }

    private func use(_ new: String) {
      token = new
      defaults.set(new, forKey: "token")
      replies = []
      thumbnails = [:]
      replyThumbnail = nil
      thumbnailFor = nil
    }
  #endif

  func unpair() async {
    if let token { _ = try? await Api.request("DELETE", "me", token: token) }
    forget()
  }

  private func forget() {
    for alarm in (try? AlarmManager.shared.alarms) ?? [] { try? AlarmManager.shared.cancel(id: alarm.id) }
    for key in [
      "token", "setupStep", "startedThePair", "hasSentOnce", Keys.window, Keys.timeZone, Keys.lastVoice, Keys.lastVoiceAlarm,
      Keys.lastVoiceAt, Keys.partnerName, Keys.repliedAlarm, Keys.scheduledKey, Keys.gate, Keys.schedule,
    ] {
      defaults.removeObject(forKey: key)
    }
    try? FileManager.default.removeItem(at: Scheduler.sounds)
    SavedAlarms.shared.deleteAll()  // "delete everything" means these too
    sentVoiceID = nil
    defaults.removeObject(forKey: "sentVoice")
    sentSound = nil
    defaults.removeObject(forKey: "sentSound")
    token = nil
    state = nil
    hasSentOnce = false
    startedThePair = true
    setup = .done
    replyThumbnail = nil
    thumbnailFor = nil
    replies = []
    thumbnails = [:]
    defaults.removeObject(forKey: "seenReply")
    reloadLocal()
  }

  private func upload(_ req: URLRequest) async throws {
    let data: Data, response: URLResponse
    do { (data, response) = try await URLSession.shared.data(for: req) } catch { throw ApiError(code: "offline") }
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200..<300).contains(status) else {
      let code = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["code"] as? String
      throw ApiError(code: code ?? "http_\(status)")
    }
  }

  // MARK: Push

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
