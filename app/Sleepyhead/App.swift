import AlarmKit
import SwiftUI
import os

@main
struct SleepyheadApp: App {
  @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

  init() {
    #if DEBUG
      Sentence.check()
      Streak.check()
      Reaction.check()
      DareWeek.check()
      AlarmSound.check()
      Face.check()
      ReactionSticker.check()
      MonthOfMornings.check()
      Scrim.check()
      MoonPhase.check()
      DaySky.check()
      Notices.check()
    #endif
    Store.shared.listen()
    _ = ReplyUploader.shared  // reconnects to a clip still uploading from before
  }

  var body: some Scene {
    WindowGroup { RootView() }
  }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
  private let log = Logger(subsystem: "com.heysleepyhead.app", category: "push")

  func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    Task { await AppModel.shared.savePushToken(deviceToken) }
  }

  func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    log.error("push registration failed: \(error.localizedDescription, privacy: .public)")
  }

  /// iOS woke the app because a clip finished uploading.
  func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void)
  {
    ReplyUploader.shared.finishedEvents = completionHandler
  }

  /// Swiped away from the app switcher while it keeps watch for an alarm (it's running then, so iOS tells it).
  func applicationWillTerminate(_ application: UIApplication) {
    guard NightWatch.shared.watchingTonight else { return }
    Notices.closedWarning(partner: UserDefaults.standard.string(forKey: Keys.partnerName))
  }

  /// A push means a new alarm or a reply: refresh, which sets the alarm before the morning.
  func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async
    -> UIBackgroundFetchResult
  {
    await AppModel.shared.refresh()
    return .newData
  }
}

struct ReplyTarget: Identifiable { let id: String }

/// Picks the screen from where the person is in the journey.
struct RootView: View {
  private let model = AppModel.shared
  @Environment(\.scenePhase) private var scenePhase
  @AppStorage(Appearance.key) private var appearance = Appearance.system.rawValue
  /// The first real screen has shown: from then on, moving between screens animates.
  @State private var settled = false
  /// The loading spinner waits a beat, so a quick launch never flashes it.
  @State private var showSpinner = false

  private enum Route { case onboarding, loading, wakeTime, alarms, invite, face, waiting, home }
  private var route: Route {
    guard model.token != nil else { return .onboarding }
    guard let state = model.state else { return .loading }
    switch model.setup {
    case .wakeTime: return .wakeTime
    case .alarms: return .alarms
    case .invite: return .invite
    case .face: return .face
    case .done: return state.partner == nil ? .waiting : .home
    }
  }

  var body: some View {
    let code = model.state?.code ?? ""
    ZStack {
      switch route {
      case .onboarding: OnboardingView(model: model).transition(.step)
      case .wakeTime: WakeTimeView(model: model).transition(.step)
      case .alarms: AllowAlarmsView(model: model).transition(.step)
      case .invite: InviteView(model: model, code: code).transition(.step)
      case .face:
        // Joined with a code: the face comes right after, then Home.
        FaceStep(name: model.state?.me.name ?? "") { face in
          Task {
            if face != nil { await model.setFace(face) }
            model.advance(to: .done)
          }
        }
        .transition(.step)
      case .waiting: WaitingView(model: model, code: code).transition(.step)
      case .home: MainTabs(model: model).transition(.step)
      case .loading:
        VStack(spacing: 16) {
          ProgressView().opacity(showSpinner ? 1 : 0)
          if let error = model.error {
            Text(error).multilineTextAlignment(.center).foregroundStyle(Palette.secondary)
            Button("Try again") { Task { await model.refresh() } }.buttonStyle(SmallPillStyle())
          }
        }
        .padding(24)
        .transition(.opacity)
        .task {
          try? await Task.sleep(for: .milliseconds(600))
          showSpinner = true
        }
      }
    }
    // On launch the first screen just appears: only Home's sentence moves. A slide here as well, under the
    // sentence's own entrance, read as the whole screen shaking.
    .animation(settled ? .settle : nil, value: route)
    .task(id: route) {
      guard route != .loading, !settled else { return }
      try? await Task.sleep(for: .milliseconds(100))
      settled = true
    }
    // The pair is on: the one moment of setup worth feeling.
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Palette.ground)
    .tint(Palette.violet)
    .fullScreenCover(
      item: Binding(get: { model.replying.map(ReplyTarget.init) }, set: { model.replying = $0?.id })
    ) { _ in
      ReplyView(model: model)
    }
    // An alarm starting or stopping while the app is on screen changes what Home should say.
    .task { for await _ in AlarmManager.shared.alarmUpdates { model.reloadLocal() } }
    .onChange(of: appearance, initial: true) { _, new in Appearance.apply(new) }
    .onChange(of: scenePhase, initial: true) { _, phase in
      if phase == .background { NightWatch.shared.enteredBackground() }
      guard phase == .active else { return }
      // A ring with no mission (the backup tone) stops once you're up and in the app.
      if NightWatch.shared.ringing, Gate.stored?.isLive != true { NightWatch.shared.done() }
      model.openPendingReply()
      Task {
        await model.checkPermissions()
        await model.refresh()
      }
    }
  }
}
