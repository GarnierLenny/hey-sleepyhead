import SwiftUI

// The app's two places: Home (tonight, this morning) and Mornings (every face you've sent each other). iOS's own tab
// bar; Mornings shows how many of their faces landed since you last looked.

struct MainTabs: View {
  let model: AppModel
  @State private var page = Page.home
  /// When Mornings was last opened: newer faces of theirs count on its badge.
  @AppStorage("morningsSeen") private var seen = Date.now.timeIntervalSince1970

  enum Page: Hashable { case home, mornings }

  var body: some View {
    let unseen = model.replies.filter { !$0.mine && $0.created.timeIntervalSince1970 > seen }.count
    TabView(selection: $page) {
      Tab("Home", systemImage: "house.fill", value: Page.home) { HomeView(model: model) }
      Tab("Mornings", systemImage: "sun.horizon.fill", value: Page.mornings) {
        NavigationStack {
          if let partner = model.state?.partner { MorningsView(model: model, partner: partner) }
        }
      }
      .badge(page == .mornings ? 0 : unseen)
    }
    .tint(Palette.violet)
    .onChange(of: page) { _, now in if now == .mornings { seen = Date.now.timeIntervalSince1970 } }
  }
}

// MARK: Reactions, as stickers

/// A reaction as a sticker your person slapped on: the emoji, a die-cut white edge, a soft shadow, its own tilt.
struct ReactionSticker: View {
  let emoji: String
  var size: CGFloat = 30
  var angle: Double = 0

  var body: some View {
    let edge = max(1.5, size / 12)
    Text(emoji)
      .font(.system(size: size))
      .shadow(color: .white, radius: 0, x: edge, y: 0)
      .shadow(color: .white, radius: 0, x: -edge, y: 0)
      .shadow(color: .white, radius: 0, x: 0, y: edge)
      .shadow(color: .white, radius: 0, x: 0, y: -edge)
      .shadow(color: Color(hex: 0x140A32).opacity(0.35), radius: size / 8, y: size / 10)
      .rotationEffect(.degrees(angle))
      .accessibilityLabel("Reacted \(Reaction.name(emoji))")
  }

  /// Neighbours lean opposite ways (flip); how far, 5° to 12°, comes from the morning, so it never changes.
  static func tilt(_ id: String, flip: Bool) -> Double {
    let lean = 5 + Int(id.unicodeScalars.reduce(UInt32(0)) { $0 &* 31 &+ $1.value } % 8)
    return Double(flip ? -lean : lean)
  }

  static func check() {
    let a = tilt("abc", flip: false)
    assert((5...12).contains(a) && tilt("abc", flip: true) == -a && tilt("abc", flip: false) == a)
  }
}

// MARK: One morning, full screen

/// Which morning the viewer opens on.
struct Viewing: Identifiable {
  let id: String
}

/// Every morning in the wall's order, full screen, one swipe apart: the clip, what they typed or dared, the reaction.
struct MorningViewer: View {
  let model: AppModel
  let partner: Person
  let mornings: [ReplyRef]
  @State var current: String
  @State private var muted = false
  @AppStorage("swipeHintSeen") private var hintSeen = false
  @State private var hint = false
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    TabView(selection: $current) {
      ForEach(mornings) { reply in
        MorningPage(model: model, partner: partner, reply: reply, active: reply.id == current, muted: muted)
          .tag(reply.id)
      }
    }
    .tabViewStyle(.page(indexDisplayMode: .never))
    .background(Color.black)
    .ignoresSafeArea()
    .overlay(alignment: .top) { topBar }
    .overlay {
      if hint {
        Label("Swipe for more mornings", systemImage: "hand.draw")
          .font(.bodyStrong)
          .foregroundStyle(.white)
          .padding(.horizontal, Space.s4)
          .frame(height: 44)
          .glassEffect(.regular, in: Capsule())
          .transition(.opacity)
      }
    }
    .task {
      guard !hintSeen, mornings.count > 1 else { return }
      hintSeen = true
      withAnimation(.settle) { hint = true }
      try? await Task.sleep(for: .seconds(2.5))
      withAnimation(.settle) { hint = false }
    }
    .preferredColorScheme(.dark)
  }

  private var topBar: some View {
    let reply = mornings.first { $0.id == current }
    let mine = reply?.mine == true
    return HStack {
      Button { dismiss() } label: {
        Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).frame(width: 44, height: 44)
      }
      .glassEffect(.regular.interactive(), in: Circle())
      .accessibilityLabel("Close")
      Spacer()
      if let reply {
        HStack(spacing: Space.s2) {
          Avatar(name: mine ? (model.state?.me.name ?? "You") : partner.name, face: mine ? model.myFace : model.partnerFace, size: 28)
          VStack(alignment: .leading, spacing: 0) {
            Text(mine ? "You" : partner.name).font(.system(size: 15, weight: .heavy, design: .rounded))
            Text(when(reply)).font(.system(size: 12, weight: .semibold, design: .rounded)).opacity(0.85)
          }
        }
        .padding(.leading, 6)
        .padding(.trailing, 14)
        .frame(height: 40)
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .combine)
      }
      Spacer()
      Button { muted.toggle() } label: {
        Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
          .font(.system(size: 17, weight: .bold))
          .contentTransition(.symbolEffect(.replace))
          .frame(width: 44, height: 44)
      }
      .glassEffect(.regular.interactive(), in: Circle())
      .accessibilityLabel(muted ? "Sound off" : "Sound on")
    }
    .foregroundStyle(.white)
    .padding(.horizontal, Space.gutter)
    .padding(.top, Space.s2)
  }

  /// "Thu 3 Dec", in the clock of whoever woke (the time is signed under the words).
  private func when(_ reply: ReplyRef) -> String {
    var day = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
    day.timeZone = reply.mine ? TimeZone.current : partner.timeZone
    return reply.created.formatted(day)
  }
}

/// One page of the viewer: its clip once downloaded, then the words and the reaction over it.
private struct MorningPage: View {
  let model: AppModel
  let partner: Person
  let reply: ReplyRef
  let active: Bool
  let muted: Bool
  @State private var url: URL?
  @State private var reacting = false
  @State private var saved = false
  @State private var saving = false
  /// Seconds into the clip: the bubble types along.
  @State private var time: TimeInterval?
  /// How dark under the words, measured on the clip.
  @State private var strength = Scrim.lightest

  /// The reaction as it is now: changing it here updates the wall.
  private var reaction: String? { model.replies.first { $0.id == reply.id }?.reaction ?? reply.reaction }
  private var card: MorningCard { reply.card(zone: reply.mine ? .current : partner.timeZone, reaction: reaction) }

  var body: some View {
    // The clip fills the screen at the screen's size (a frame wider than it would widen the whole page); the words
    // and buttons stay inside the safe area.
    Color.black
      .overlay {
        ZStack {
          if let image = model.thumbnails[reply.id] { Image(uiImage: image).resizable().scaledToFill() }
          if let url { LoopingClip(url: url, muted: muted || !active, playing: active) { time = $0 } }
        }
      }
      .clipped()
      .overlay {
        MorningScrim(strength: strength)
      }
      .ignoresSafeArea()
      .overlay(alignment: .bottomLeading) {
        VStack(alignment: .leading, spacing: 0) {
          MorningReactWords(model: model, reply: reply, name: partner.name, card: card, time: time, reacting: $reacting)
          actions.padding(.top, Space.s6)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.bottom, Space.s4)
      }
    .task(id: reply.id) {
      _ = await model.thumbnail(for: reply)
      url = try? await model.downloadReply(reply)
      if let url { strength = await Scrim.measure(url) }
    }
    .sensoryFeedback(.tick, trigger: reaction)
  }

  private var preview: Image { model.thumbnails[reply.id].map { Image(uiImage: $0) } ?? Image("HeyIcon") }

  private var actions: some View {
    HStack(spacing: Space.s3) {
      // Both send the signed copy: the words, the reaction and a small signature drawn into the clip.
      Button {
        guard let url, !saving else { return }
        saving = true
        Task {
          if let file = try? await SignedMorning(clip: url, card: card).export() {
            UISaveVideoAtPathToSavedPhotosAlbum(file.path, nil, nil, nil)
            withAnimation(.settle) { saved = true }
          }
          saving = false
        }
      } label: {
        Label(saved ? "Saved" : saving ? "Saving…" : "Save", systemImage: saved ? "checkmark" : "arrow.down.to.line")
          .contentTransition(.symbolEffect(.replace))
          .frame(maxWidth: .infinity, minHeight: 48)
      }
      .glassEffect(.regular.interactive(), in: Capsule())
      .sensoryFeedback(.tick, trigger: saved)
      if let url {
        ShareLink(item: SignedMorning(clip: url, card: card), preview: SharePreview("A morning", image: preview)) {
          Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 48)
        }
        .glassEffect(.regular.interactive(), in: Capsule())
      }
    }
    .font(.system(size: 17, weight: .heavy, design: .rounded))
    .foregroundStyle(.white)
  }
}

// MARK: Reacting over a clip

/// The words over a morning's clip, signed with the wordmark and the time, with the reaction on their corner: its sticker, or on their morning a slot that
/// opens the quick row above the words. The Mornings viewer and the clip that opens from Home.
struct MorningReactWords: View {
  let model: AppModel
  let reply: ReplyRef
  let name: String
  let card: MorningCard
  let time: TimeInterval?
  @Binding var reacting: Bool
  @State private var all = false
  @State private var locked: PlusAsk?

  /// The reaction as it is now: changing it here updates the wall.
  private var reaction: String? { model.replies.first { $0.id == reply.id }?.reaction ?? reply.reaction }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if reacting { quickRow.padding(.bottom, Space.s8).transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottomTrailing))) }
      // Every morning the same way: what they typed or dared, then the wordmark and the time. An older clip has its
      // words in the picture already: then only the wordmark, the time and the reaction.
      if let words = card.words {
        MorningWords(say: words, dare: card.dare, typed: card.typed(at: time), final: card.strokes?.last?.text)
          .overlay(alignment: .topTrailing) { corner.offset(x: 6, y: -30) }
        MorningSignature(day: card.time).padding(.top, Space.s2)
      } else {
        HStack(alignment: .bottom) {
          MorningSignature(day: card.time)
          Spacer()
          corner
        }
      }
    }
    .sheet(isPresented: $all) {
      ReactAllSheet(model: model, name: name, picked: reaction) { emoji in Task { await model.react(reply, emoji) } }
    }
    .sheet(item: $locked) { ask in PlusSheet(model: model, emoji: ask.emoji) }
  }

  /// The reaction's place: its sticker, or, on their morning, a slot to react.
  @ViewBuilder private var corner: some View {
    if let reaction {
      Button { if !reply.mine { withAnimation(.quick) { reacting.toggle() } } } label: {
        ReactionSticker(emoji: reaction, size: 56, angle: ReactionSticker.tilt(reply.id, flip: false))
      }
      .buttonStyle(Pressable())
      .disabled(reply.mine)
    } else if !reply.mine {
      Button { withAnimation(.quick) { reacting.toggle() } } label: {
        Text("🙂")
          .font(.system(size: 22))
          .frame(width: 52, height: 52)
          .glassEffect(.regular.interactive(), in: Circle())
          .overlay(Circle().strokeBorder(.white.opacity(0.85), style: StrokeStyle(lineWidth: 2, dash: [4, 3])))
          .overlay(alignment: .bottomTrailing) {
            Image(systemName: "plus")
              .font(.system(size: 11, weight: .black))
              .foregroundStyle(.white)
              .frame(width: 20, height: 20)
              .background(Palette.violet, in: Circle())
              .offset(x: 2, y: 2)
          }
      }
      .buttonStyle(Pressable())
      .accessibilityLabel("React")
    }
  }

  /// The same emojis as Home's row, in one glass line above the words.
  private var quickRow: some View {
    let plus = model.plus
    return HStack(spacing: 0) {
      ForEach(Reaction.quick, id: \.self) { emoji in
        Button {
          if Reaction.locked(emoji, plus: plus) {
            locked = PlusAsk(emoji: emoji)
          } else {
            withAnimation(.quick) { reacting = false }
            Task { await model.react(reply, reaction == emoji ? "" : emoji) }
          }
        } label: {
          Text(emoji)
            .font(.system(size: 28))
            .frame(maxWidth: .infinity, minHeight: 44)
            .overlay(alignment: .bottomTrailing) {
              if Reaction.locked(emoji, plus: plus) { PlusLock(size: 16).offset(x: -2, y: -4) }
            }
        }
        .buttonStyle(Pressable())
        .accessibilityLabel(Reaction.name(emoji) + (Reaction.locked(emoji, plus: plus) ? ", Plus" : ""))
      }
      Button("All") { all = true }
        .font(.system(size: 13, weight: .heavy, design: .rounded))
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(.white.opacity(0.25), in: Capsule())
    }
    .padding(.horizontal, Space.s2)
    .frame(height: 60)
    .glassEffect(.regular, in: Capsule())
  }
}
