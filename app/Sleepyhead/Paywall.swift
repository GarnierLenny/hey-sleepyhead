import StoreKit
import SwiftUI
import os

// The paywall: one subscription covers both people in the pair. Only whoever starts the pair sees it, once, right
// after "Start a pair"; whoever joins with a code never pays. The first week is free (an introductory offer set in
// App Store Connect), said only when this Apple Account can still get it. Layout from the design canvas
// (Paywall page, "C · Couple Joy's layout, after the critique").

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
    for await result in Transaction.currentEntitlements {
      if case .verified(let transaction) = result, [Self.monthly, Self.yearly].contains(transaction.productID),
        transaction.revocationDate == nil
      {
        active = true
      }
    }
    subscribed = active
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
  /// Back to "start or join".
  var back: (() -> Void)? = nil
  /// Bought, restored or already subscribed: make the pair and go on to the invite.
  let paid: () async -> Void
  private let store = Store.shared
  @State private var picked = Store.monthly
  @State private var buying = false
  @State private var restoring = false
  @State private var problem: String?

  private static let perks = [
    "Their voice wakes you, at a secret minute",
    "Dares: they pick what you do on camera",
    "No snooze: type their sentence to stop it",
    "All your mornings, saved",
  ]
  private var offer: Offer? { store.offers.first { $0.id == picked } }

  var body: some View {
    ZStack(alignment: .topLeading) {
      ScrollView {
        VStack(spacing: 0) {
          banner
          Text("Wake each other up")
            .font(.system(.title, design: .rounded, weight: .semibold))
            .foregroundStyle(Palette.ink)
            .multilineTextAlignment(.center)
            .padding(.top, 16)
            .accessibilityAddTraits(.isHeader)
          Text("Your partner doesn't pay anything")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.violetText)
            .multilineTextAlignment(.center)
            .padding(.top, 4)
          perks.padding(.top, 20)
        }
        .padding(.bottom, 24)
      }
      .scrollBounceBehavior(.basedOnSize)
      .ignoresSafeArea(edges: .top)
      .safeAreaInset(edge: .bottom, spacing: 0) { checkout }

      if let back {
        CircleIcon(symbol: "chevron.left", label: "Back", fill: .white.opacity(0.92), action: back)
          .shadow(color: Palette.ink.opacity(0.14), radius: 8, y: 2)
          .padding(.leading, 16)
          .padding(.top, 4)
      }
    }
    .background(Color.white)
    // A bright picture, and prices to read: the paywall stays light in dark mode.
    .environment(\.colorScheme, .light)
    .sensoryFeedback(.selection, trigger: picked)
    .toolbar(.hidden, for: .navigationBar)
    .task {
      await store.load()
      // Already paid on this Apple Account (a reinstall, a new pair): straight on.
      if store.subscribed { await finish() }
    }
  }

  /// The dare, half asleep, with her laughing in the corner. The wall goes on up behind the status bar.
  private var banner: some View {
    VStack(spacing: 0) {
      Color(hex: 0xB8BAE7).frame(height: 56)
      Image("PaywallBanner")
        .resizable()
        .scaledToFill()
        .frame(height: 204)
        .frame(maxWidth: .infinity)
        .clipped()
        .overlay(alignment: .bottom) {
          LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom).frame(height: 32)
        }
        .accessibilityLabel(
          "Half asleep, he does the Egyptian dance his girlfriend dared him to, filmed by his phone. She laughs, watching from hers.")
    }
  }

  private var perks: some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(Self.perks, id: \.self) { perk in
        HStack(spacing: 12) {
          Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .heavy))
            .foregroundStyle(Palette.violet)
            .frame(width: 20, height: 20)
            .background(Color(hex: 0xEEE7FD), in: Circle())
            .accessibilityHidden(true)
          Text(perk).font(.subheadline).foregroundStyle(Palette.ink)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 24)
  }

  // MARK: The part that stays put: plans, price, button, links

  private var checkout: some View {
    VStack(spacing: 0) {
      plans
      if let problem {
        Text(problem)
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Palette.liveText)
          .multilineTextAlignment(.center)
          .padding(.top, 12)
          .transition(.opacity)
      }
      if let offer {
        Text(
          offer.trial.map { "Free for \($0), then \(offer.price) a \(offer.unit). Cancel anytime." }
            ?? "\(offer.price) today, then every \(offer.unit). Cancel anytime.")
          .font(.footnote)
          .foregroundStyle(Palette.secondary)
          .multilineTextAlignment(.center)
          .contentTransition(.opacity)
          .padding(.top, 16)
      }
      Button(action: buy) {
        ZStack {
          Text("Continue").font(.title3.weight(.semibold)).opacity(buying ? 0 : 1)
          if buying { ProgressView().tint(Palette.onViolet) }
        }
      }
      .buttonStyle(PillStyle())
      .disabled((offer?.product == nil && !Store.sampling) || buying || restoring)
      .padding(.top, 8)
      links.padding(.top, 4)
    }
    .padding(.horizontal, 20)
    .padding(.top, 12)
    .background(Color.white)
    .animation(.settle, value: problem)
    .animation(.settle, value: picked)
  }

  @ViewBuilder private var plans: some View {
    let offers = store.offers
    if offers.isEmpty {
      VStack(spacing: 10) {
        if store.loadFailed {
          Text("Can't reach the App Store right now.").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
          Button("Try again") { Task { await store.load() } }.buttonStyle(SmallPillStyle(prominent: false))
        } else {
          ProgressView()
        }
      }
      .frame(maxWidth: .infinity, minHeight: 172)
    } else {
      VStack(spacing: 12) {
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
      HStack(spacing: 12) {
        Image(systemName: on ? "checkmark.circle.fill" : "circle")
          .font(.system(size: 24))
          .foregroundStyle(on ? Palette.violet : Palette.secondary.opacity(0.75))
          .contentTransition(.symbolEffect(.replace))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: 8) {
            Text(offer.name).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
            if offer.unit == "year", let saving = store.saving {
              Text("Save \(saving)%")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.peachInk)
                .padding(.horizontal, 8)
                .frame(minHeight: 20)
                .background(Palette.peach, in: Capsule())
            }
          }
          Text("\(offer.perPerson) each a month").font(.footnote).foregroundStyle(Palette.secondary)
        }
        Spacer(minLength: 8)
        VStack(alignment: .trailing, spacing: 0) {
          Text(offer.price).font(.title3.weight(.semibold)).foregroundStyle(Palette.ink)
          Text("/ \(offer.unit)").font(.footnote).foregroundStyle(Palette.secondary)
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .frame(minHeight: 80)
      .background(on ? Palette.lavender : Color.white, in: RoundedRectangle(cornerRadius: 20))
      .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(on ? Palette.violet : Palette.border, lineWidth: on ? 2 : 1.5))
      .contentShape(RoundedRectangle(cornerRadius: 20))
    }
    .buttonStyle(Pressable(scale: 0.98))
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(on ? .isSelected : [])
  }

  private var links: some View {
    HStack(spacing: 24) {
      Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
      Link("Privacy Policy", destination: Api.base.appending(path: "privacy"))
      Button(restoring ? "Restoring…" : "Restore", action: restore).disabled(buying || restoring)
    }
    .font(.footnote)
    .foregroundStyle(Palette.secondary)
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
