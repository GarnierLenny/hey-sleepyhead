import StoreKit
import SwiftUI
import os

// The paywall: one subscription covers both people in the pair. Only whoever starts the pair sees it, once, at the
// end of their setup, before the invite; whoever joins with a code never pays. Layout from the design canvas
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
  private let log = Logger(subsystem: "com.heysleepyhead.app", category: "store")
  private var updates: Task<Void, Never>?

  /// `-paywallSample` (debug builds): the simulator has no App Store products, so the layout shows with the US prices.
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
    if products.isEmpty, Self.sampling { return Offer.samples }
    return [monthlyProduct, yearlyProduct].compactMap { $0.map(Offer.init) }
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
  let product: Product?

  init(id: String, name: String, price: String, unit: String, perPerson: String, product: Product? = nil) {
    self.id = id
    self.name = name
    self.price = price
    self.unit = unit
    self.perPerson = perPerson
    self.product = product
  }

  init(_ product: Product) {
    let period = product.subscription?.subscriptionPeriod
    let yearly = period?.unit == .year
    let months = Decimal(yearly ? 12 * (period?.value ?? 1) : (period?.value ?? 1))
    self.init(
      id: product.id, name: yearly ? "Yearly" : "Monthly", price: product.displayPrice, unit: yearly ? "year" : "month",
      perPerson: (product.price / 2 / months).formatted(product.priceFormatStyle), product: product)
  }

  static let samples = [
    Offer(id: Store.monthly, name: "Monthly", price: "$2.99", unit: "month", perPerson: "$1.50"),
    Offer(id: Store.yearly, name: "Yearly", price: "$19.99", unit: "year", perPerson: "$0.83"),
  ]
}

struct PaywallView: View {
  let model: AppModel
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

      CircleIcon(symbol: "chevron.left", label: "Back", fill: .white.opacity(0.92)) { model.advance(to: .alarms) }
        .shadow(color: Palette.ink.opacity(0.14), radius: 8, y: 2)
        .padding(.leading, 16)
        .padding(.top, 4)
    }
    .background(Color.white)
    // A bright picture, and prices to read: the paywall stays light in dark mode.
    .environment(\.colorScheme, .light)
    .sensoryFeedback(.selection, trigger: picked)
    .task {
      await store.load()
      // Already paid on this Apple Account (a reinstall, a new pair): straight on.
      if store.subscribed { model.advance(to: .invite) }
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
        Text("\(offer.price) today, then every \(offer.unit). Cancel anytime.")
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
    guard let product = offer?.product else { return }
    buying = true
    problem = nil
    Task {
      do {
        switch try await store.buy(product) {
        case .bought: model.advance(to: .invite)
        case .pending: problem = "Waiting for approval. You'll get in as soon as it's approved."
        case .cancelled: break
        }
      } catch {
        problem = "The purchase didn't go through. Try again."
      }
      buying = false
    }
  }

  private func restore() {
    restoring = true
    problem = nil
    Task {
      do {
        try await store.restore()
        if store.subscribed { model.advance(to: .invite) } else { problem = "No subscription found on this Apple Account." }
      } catch {
        problem = "Couldn't reach the App Store. Try again."
      }
      restoring = false
    }
  }
}
