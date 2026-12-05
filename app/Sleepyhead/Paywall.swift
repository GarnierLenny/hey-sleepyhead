import StoreKit
import SwiftUI
import os

// Plus: one subscription covers both people in the pair (the server keeps a Plus flag on the pair). The app is free;
// the paywall opens from a yellow lock, never in first run. The first week is free (an introductory offer set in App
// Store Connect), said only when this Apple Account can still get it. Layout: the design canvas's Couple Joy board.

/// The two plans, and whether this Apple Account already has one.
@Observable
final class Store {
  static let shared = Store()
  static let monthly = "com.heysleepyhead.app.monthly"
  static let yearly = "com.heysleepyhead.app.yearly"

  private(set) var products: [Product] = []
  private(set) var loading = false
  private(set) var loadFailed = false
  private(set) var subscribed = false
  /// Both plans share one group, so one free trial per Apple Account, whichever plan.
  private(set) var trialEligible = false
  private let log = Logger(subsystem: "com.heysleepyhead.app", category: "store")
  private var updates: Task<Void, Never>?

  /// `-paywallSample` (debug builds): the paywall shows the US sample prices, with the free week, whatever the App Store says.
  static var sampling: Bool {
    #if DEBUG
      ProcessInfo.processInfo.arguments.contains("-paywallSample")
    #else
      false
    #endif
  }

  private var monthlyProduct: Product? { products.first { $0.id == Self.monthly } }
  private var yearlyProduct: Product? { products.first { $0.id == Self.yearly } }

  /// Started at launch: finishes purchases that complete outside the paywall (Ask to Buy, renewals, another phone).
  func listen() {
    guard updates == nil else { return }
    updates = Task {
      for await result in Transaction.updates {
        if case .verified(let transaction) = result { await transaction.finish() }
        await refreshEntitlement()
      }
    }
  }

  func load() async {
    loading = true
    loadFailed = false
    do {
      products = try await Product.products(for: [Self.monthly, Self.yearly])
    } catch {
      log.error("products failed: \(error.localizedDescription, privacy: .public)")
    }
    trialEligible = await monthlyProduct?.subscription?.isEligibleForIntroOffer ?? false
    loadFailed = offers.count < 2
    loading = false
    await refreshEntitlement()
  }

  func refreshEntitlement() async {
    var active = false
    var trialEnds: Date?
    for await result in Transaction.currentEntitlements {
      if case .verified(let transaction) = result, [Self.monthly, Self.yearly].contains(transaction.productID),
        transaction.revocationDate == nil
      {
        active = true
        // In the free week and set to renew: a reminder the day before it turns paid.
        if transaction.offer?.paymentMode == .freeTrial, let end = transaction.expirationDate,
          case .verified(let renewal)? = await transaction.subscriptionStatus?.renewalInfo, renewal.willAutoRenew
        {
          trialEnds = end
        }
      }
    }
    subscribed = active
    Notices.trialReminder(ends: trialEnds)
  }

  enum Outcome { case bought, cancelled, pending }

  func buy(_ product: Product) async throws -> Outcome {
    switch try await product.purchase() {
    case .success(let result):
      guard case .verified(let transaction) = result else { throw ApiError(code: "purchase_unverified") }
      await transaction.finish()
      subscribed = true
      return .bought
    case .pending: return .pending
    case .userCancelled: return .cancelled
    @unknown default: return .cancelled
    }
  }

  func restore() async throws {
    try await AppStore.sync()
    await refreshEntitlement()
  }

  /// Monthly first. Prices come from the App Store, in the buyer's currency.
  var offers: [Offer] {
    if Self.sampling { return Offer.samples }
    return [monthlyProduct, yearlyProduct].compactMap { $0.map { Offer($0, eligible: trialEligible) } }
  }

  /// What the yearly plan saves against twelve months, in whole percent; nil when it's not worth saying.
  var saving: Int? {
    if products.isEmpty, Self.sampling { return 44 }
    guard let month = monthlyProduct?.price, let year = yearlyProduct?.price, month > 0 else { return nil }
    // Through Double: NSDecimalNumber.intValue returns garbage for a long repeating decimal like 19.99 / 35.88.
    let percent = Int(NSDecimalNumber(decimal: (1 - year / (month * 12)) * 100).doubleValue.rounded(.down))
    return percent >= 10 ? percent : nil
  }
}

/// One plan as the paywall shows it.
struct Offer: Identifiable {
  let id: String
  let name: String
  /// What's billed, e.g. "$2.99".
  let price: String
  /// "month" or "year".
  let unit: String
  /// What it comes to for each of the two people, per month, e.g. "$1.50".
  let perPerson: String
  /// How long it's free first, e.g. "7 days"; nil when there's no trial for this account.
  let trial: String?
  let product: Product?

  init(id: String, name: String, price: String, unit: String, perPerson: String, trial: String?, product: Product? = nil) {
    self.id = id
    self.name = name
    self.price = price
    self.unit = unit
    self.perPerson = perPerson
    self.trial = trial
    self.product = product
  }

  init(_ product: Product, eligible: Bool) {
    let period = product.subscription?.subscriptionPeriod
    let yearly = period?.unit == .year
    let months = Decimal(yearly ? 12 * (period?.value ?? 1) : (period?.value ?? 1))
    self.init(
      id: product.id, name: yearly ? "Yearly" : "Monthly", price: product.displayPrice, unit: yearly ? "year" : "month",
      perPerson: (product.price / 2 / months).formatted(product.priceFormatStyle),
      trial: eligible ? product.subscription?.introductoryOffer.flatMap(Self.freeSpan) : nil, product: product)
  }

  /// "7 days" for a free trial of one week; nil for any offer that isn't free.
  private static func freeSpan(_ offer: Product.SubscriptionOffer) -> String? {
    guard offer.paymentMode == .freeTrial else { return nil }
    let n = offer.period.value * offer.periodCount
    switch offer.period.unit {
    case .day: return n == 1 ? "1 day" : "\(n) days"
    case .week: return "\(n * 7) days"
    case .month: return n == 1 ? "1 month" : "\(n) months"
    case .year: return n == 1 ? "1 year" : "\(n) years"
    @unknown default: return nil
    }
  }

  static let samples = [
    Offer(id: Store.monthly, name: "Monthly", price: "$2.99", unit: "month", perPerson: "$1.50", trial: "7 days"),
    Offer(id: Store.yearly, name: "Yearly", price: "$19.99", unit: "year", perPerson: "$0.83", trial: "7 days"),
  ]
}

struct PaywallView: View {
  let model: AppModel
  let close: () -> Void
  /// Bought, restored or already subscribed.
  let paid: () async -> Void
  private let store = Store.shared
  @State private var picked = Store.yearly
  @State private var buying = false
  @State private var restoring = false
  @State private var problem: String?

  /// What Plus adds, one short line each, each with its own icon and colour so the list scans.
  private static let perks: [(symbol: String, tint: Color, text: String)] = [
    ("face.smiling.inverse", Palette.blush, "Every emoji to react with"),
    ("speaker.wave.3.fill", Palette.violet, "All \(AlarmSound.allCases.count) alarm sounds"),
    ("figure.dance", Palette.sunrise, "A dare every night"),
    ("arrow.counterclockwise", Palette.sky, "Resend any alarm you've made"),
    ("video.fill", Palette.mint, "Every morning video, saved"),
  ]
  private var offer: Offer? { store.offers.first { $0.id == picked } }
  private var partner: String { model.state?.partner?.name ?? "Your person" }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        banner
        Text("Plus, for both of you")
          .font(.display)
          .foregroundStyle(Palette.ink)
          .padding(.top, Space.s6)
          .accessibilityAddTraits(.isHeader)
        Text("One subscription covers \(partner) too.").font(.bodyText).foregroundStyle(Palette.inkMuted).padding(.top, Space.s2)
        perks.padding(.top, Space.s6)
      }
      .padding(.horizontal, Space.gutter)
      .padding(.top, Space.s2)
      .padding(.bottom, Space.s4)
    }
    .scrollBounceBehavior(.basedOnSize)
    .safeAreaInset(edge: .bottom, spacing: 0) { checkout }
    .background(Palette.surface)
    .sensoryFeedback(.tick, trigger: picked)
    .task {
      await store.load()
      // Already paid on this Apple Account (a reinstall, the other phone): straight on.
      if store.subscribed { await finish() }
    }
  }

  /// The dare, half asleep, with her laughing on her phone. Close sits on the picture.
  private var banner: some View {
    // The picture fills a fixed frame: its own width never widens the page.
    Color.clear
      .frame(maxWidth: .infinity)
      .frame(height: 128)
      .background(alignment: .top) { Image("PaywallBanner").resizable().scaledToFill() }  // crop the floor, keep the faces
      .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
      .accessibilityElement()
      .accessibilityLabel("Half asleep, he does the dance she dared him to. She laughs, watching from her phone.")
      .overlay(alignment: .topLeading) {
        Button(action: close) {
          Image(systemName: "xmark")
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(Palette.inkMuted)
            .frame(width: 44, height: 44)
            .background(Palette.surface, in: Circle())
        }
        .buttonStyle(Pressable())
        .padding(Space.s3)
        .accessibilityLabel("Close")
      }
  }

  private var perks: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(Self.perks, id: \.text) { perk in
        HStack(spacing: Space.s3) {
          Image(systemName: perk.symbol)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(perk.tint)
            .frame(width: 32, height: 32)
            .background(perk.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
          Text(perk.text).font(.bodyText).foregroundStyle(Palette.ink)
        }
      }
    }
  }

  // MARK: The part that stays put: the plans, the button, the price, the links. Always in reach, never cut off.

  private var checkout: some View {
    VStack(spacing: Space.s2) {
      plans.padding(.bottom, Space.s3)
      if let problem {
        Text(problem).font(.detail).foregroundStyle(Palette.alarmText).multilineTextAlignment(.center).transition(.step)
      }
      Button(action: buy) {
        ZStack {
          Text(offer?.trial == nil ? "Continue" : "Try it free").opacity(buying ? 0 : 1)
          if buying { ProgressView().tint(Palette.onYolk) }
        }
      }
      .buttonStyle(LipButtonStyle(kind: .yolk))
      .disabled((offer?.product == nil && !Store.sampling) || buying || restoring)
      if let offer {
        Text(
          offer.trial.map { "\($0) free, then \(offer.price)/\(offer.unit). Cancel anytime." }
            ?? "\(offer.price) today, then every \(offer.unit). Cancel anytime.")
          .font(.detail)
          .foregroundStyle(Palette.inkMuted)
          .multilineTextAlignment(.center)
          .contentTransition(.opacity)
      }
      links
    }
    .padding(.horizontal, Space.gutter)
    .padding(.top, Space.s6)  // room for the "Save" tag above the plans
    .background(Palette.surface)
    .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 2) }
    .animation(.settle, value: problem)
    .animation(.quick, value: picked)
    .sensoryFeedback(.buzz, trigger: problem) { _, new in new != nil }
  }

  @ViewBuilder private var plans: some View {
    // Yearly first: it's the one picked.
    let offers = store.offers.sorted { a, _ in a.unit == "year" }
    if offers.isEmpty {
      VStack(spacing: Space.s3) {
        if store.loadFailed {
          Text("Can't reach the App Store right now.").font(.bodyStrong).foregroundStyle(Palette.ink)
          Button("Try again") { Task { await store.load() } }.buttonStyle(LipButtonStyle(kind: .secondary, small: true, block: false))
        } else {
          ProgressView()
        }
      }
      .frame(maxWidth: .infinity, minHeight: 112)
    } else {
      HStack(spacing: Space.s3) {
        ForEach(offers) { card($0) }
      }
    }
  }

  private func card(_ offer: Offer) -> some View {
    let on = offer.id == picked
    return Button {
      picked = offer.id
      problem = nil
    } label: {
      VStack(alignment: .leading, spacing: 2) {
        Text(offer.name).font(.bodyStrong).fontWeight(.heavy)
        Text("\(Text(offer.price).font(.titleText).monospacedDigit())\(Text(" / \(offer.unit)").font(.detail).foregroundStyle(Palette.inkMuted))")
      }
      .padding(.horizontal, Space.s4)
      .padding(.top, Space.s5)
      .padding(.bottom, Space.s4)
    }
    .buttonStyle(LipCardStyle(picked: on))
    .overlay(alignment: .topLeading) {
      if offer.unit == "year", let saving = store.saving {
        Text("Save \(saving)%")
          .font(.label)
          .textCase(.uppercase)
          .foregroundStyle(Palette.onYolk)
          .padding(.horizontal, Space.s2)
          .frame(height: 28)
          .background(Palette.yolk, in: Capsule())
          .offset(x: Space.s4, y: -14)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(on ? .isSelected : [])
  }

  private var links: some View {
    HStack(spacing: Space.s2) {
      Button(restoring ? "Restoring…" : "Restore", action: restore).disabled(buying || restoring)
      Text("·")
      Link("Privacy", destination: Api.base.appending(path: "privacy"))
      Text("·")
      Link("Terms", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
    }
    .font(.system(size: 15, weight: .heavy, design: .rounded))
    .foregroundStyle(Palette.inkMuted)
    .frame(minHeight: 44)
  }

  // MARK: Actions

  private func buy() {
    // Already paid, only the pair failed (offline): try the pair again, never a second purchase.
    if store.subscribed {
      Task { await finish() }
      return
    }
    guard let product = offer?.product else { return }
    buying = true
    problem = nil
    Task {
      do {
        switch try await store.buy(product) {
        case .bought: await finish()
        case .pending: problem = "Waiting for approval. You'll get in as soon as it's approved."
        case .cancelled: break
        }
      } catch {
        problem = "The purchase didn't go through. Try again."
      }
      buying = false
    }
  }

  /// Paid: the pair is made now. If that fails (offline), the purchase stands and Continue tries again.
  private func finish() async {
    buying = true
    await paid()
    buying = false
    if let error = model.error { problem = error }
  }

  private func restore() {
    restoring = true
    problem = nil
    Task {
      do {
        try await store.restore()
        if store.subscribed { await finish() } else { problem = "No subscription found on this Apple Account." }
      } catch {
        problem = "Couldn't reach the App Store. Try again."
      }
      restoring = false
    }
  }
}
