import SwiftUI

// Reactions: whoever recorded the alarm reacts to the face that answered it, in one tap. 😂 and 🔥 are free; every
// other emoji is Plus. The reaction lands on the clip: on their Home the morning it arrives, and as a badge in Mornings.

enum Reaction {
  static let free: Set<String> = ["😂", "🔥"]
  /// The row under their clip: the two free ones, then the funniest Plus ones.
  static let quick = ["😂", "🔥", "🐸", "🤡", "🦥", "🥱", "🫠"]
  static let sections: [(name: String, emojis: [String])] = [
    ("Funny", "😂 🤣 🤡 🫠 🥴 🤪 😵‍💫 💀 👻 🫨 🤯 🙃 😜 🤭 😆 😅 🙈 🤓 🥸 😬 🫢"),
    ("Animals", "🐸 🦥 🐌 🐢 🦦 🐧 🐓 🦆 🐷 🐒 🦄 🐝 🦖 🐙 🦀 🐻 🐨 🐼 🦩 🐳 🐶 🐱 🦉 🐮 🐔 🦔 🐊 🦭"),
    ("Sleepy", "😴 🥱 🛌 💤 🌚 ☕ ⏰ 🪫 🧟 😪 🫥 🌙"),
    ("Hype", "🔥 💪 🙌 👏 🎉 🏆 ⭐ 🚀 💯 🤩 🥳 👑 ⚡ 🫡 😎 🤘"),
    ("Love", "❤️ 🥰 😍 😘 💕 💖 🫶 🤗 💋 🌹 💌 😻"),
    ("Food", "🍳 🥐 🥞 🧇 🥓 🍩 🍕 🌮 🍌 🥑 🍓 🧃 🍪 🧁"),
  ].map { ($0.0, $0.1.split(separator: " ").map(String.init)) }

  static func locked(_ emoji: String, plus: Bool) -> Bool { !plus && !free.contains(emoji) }

  /// What it is, from its Unicode name: 🐸 "Frog", 🥱 "Yawning", 😂 "Face with tears of joy".
  static func name(_ emoji: String) -> String {
    guard let scalar = emoji.unicodeScalars.first, var name = scalar.properties.name?.lowercased() else { return emoji }
    if name.hasSuffix(" face") { name.removeLast(5) }
    return name.prefix(1).uppercased() + name.dropFirst()
  }

  /// Search by name or by section: "frog", "sleepy", "heart".
  static func matching(_ query: String) -> [String] {
    let q = query.trimmingCharacters(in: .whitespaces).lowercased()
    var seen = Set<String>()
    return sections.flatMap { section in
      section.emojis.filter { section.name.lowercased().hasPrefix(q) || name($0).lowercased().contains(q) }
    }
    .filter { seen.insert($0).inserted }
  }

  static func check() {
    assert(name("🐸") == "Frog")
    assert(name("🔥") == "Fire")
    assert(matching("frog") == ["🐸"])
    assert(matching("sleepy").first == "😴")
    assert(locked("🐸", plus: false) && !locked("🔥", plus: false) && !locked("🐸", plus: true))
  }
}

/// Under their clip: "How did Sam do?", seven emojis and All. Tap the picked one again to take it back.
struct ReactRow: View {
  let model: AppModel
  let reply: ReplyRef
  let name: String
  @State private var all = false
  @State private var locked: PlusAsk?
  /// Each pick of an emoji: it pops back from the press with the one bounce.
  @State private var pops: [String: Int] = [:]

  private var picked: String? { model.replies.first { $0.id == reply.id }?.reaction ?? reply.reaction }

  var body: some View {
    let plus = model.plus
    // A reaction from All takes the last place, so the picked one is always in view.
    let row = picked.map { Reaction.quick.contains($0) ? Reaction.quick : Array(Reaction.quick.dropLast()) + [$0] } ?? Reaction.quick
    VStack(alignment: .leading, spacing: Space.s3) {
      HStack(alignment: .firstTextBaseline) {
        Text("How did \(name) do?").font(.titleText).foregroundStyle(Palette.ink)
        Spacer()
        if !plus { Eyebrow("2 free") }
      }
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s2), count: 4), spacing: Space.s3) {
        ForEach(row, id: \.self) { emoji in
          Button {
            tap(emoji, plus: plus)
          } label: {
            Text(emoji)
              .font(.system(size: 36))
              .keyframeAnimator(initialValue: 1.0, trigger: pops[emoji, default: 0]) { emoji, scale in
                emoji.scaleEffect(scale)
              } keyframes: { _ in
                CubicKeyframe(1.18, duration: 0.08)
                SpringKeyframe(1.0, spring: Spring(duration: 0.5, bounce: 0.45))  // .peak
              }
              .frame(maxWidth: .infinity, minHeight: 68)
          }
          .buttonStyle(LipCardStyle(picked: picked == emoji))
          .overlay(alignment: .topTrailing) {
            if Reaction.locked(emoji, plus: plus) {
              PlusLock(size: 24).overlay(Circle().stroke(Palette.surface, lineWidth: 2)).offset(x: 8, y: -8)
            }
          }
          .accessibilityLabel(Reaction.name(emoji) + (Reaction.locked(emoji, plus: plus) ? ", Plus" : ""))
          .accessibilityAddTraits(picked == emoji ? .isSelected : [])
        }
        Button {
          all = true
        } label: {
          VStack(spacing: 2) {
            Image(systemName: "plus").font(.system(size: 22, weight: .bold))
            Text("All").font(.label)
          }
          .foregroundStyle(Palette.violetText)
          .frame(maxWidth: .infinity, minHeight: 68)
        }
        .buttonStyle(LipCardStyle())
        .accessibilityLabel("All reactions")
      }
    }
    .sensoryFeedback(.tick, trigger: picked)
    .sheet(isPresented: $all) {
      ReactAllSheet(model: model, name: name, picked: picked) { emoji in
        Task { await model.react(reply, emoji) }
      }
    }
    .sheet(item: $locked) { ask in PlusSheet(model: model, emoji: ask.emoji) }
  }

  private func tap(_ emoji: String, plus: Bool) {
    if Reaction.locked(emoji, plus: plus) {
      locked = PlusAsk(emoji: emoji)
    } else {
      if picked != emoji, Motion.moves { pops[emoji, default: 0] += 1 }
      Task { await model.react(reply, picked == emoji ? "" : emoji) }
    }
  }
}

/// Why the Plus sheet is up: an emoji, or nil for Plus itself.
struct PlusAsk: Identifiable {
  var emoji: String?
  var id: String { emoji ?? "plus" }
}

/// Every emoji, by section, with a search. On the free tier a Plus one opens the Plus sheet.
struct ReactAllSheet: View {
  let model: AppModel
  let name: String
  let picked: String?
  let pick: (String) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var query = ""
  @State private var locked: PlusAsk?
  @FocusState private var searching: Bool

  var body: some View {
    let plus = model.plus
    VStack(alignment: .leading, spacing: 0) {
      Text("React to \(name)").font(.titleText).foregroundStyle(Palette.ink).padding(.top, Space.s6)
      HStack(spacing: Space.s2) {
        Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .bold)).foregroundStyle(Palette.inkMuted)
        TextField("Frog, clown, sleepy…", text: $query).focused($searching).autocorrectionDisabled()
      }
      .field(focused: searching)
      .padding(.top, Space.s4)
      ScrollViewReader { scroller in
        if query.isEmpty {
          ScrollView(.horizontal) {
            HStack(spacing: Space.s2) {
              ForEach(Reaction.sections, id: \.name) { section in
                Button(section.name) { withAnimation(.settle) { scroller.scrollTo(section.name, anchor: .top) } }
                  .buttonStyle(PillChipStyle())
              }
            }
            .padding(.horizontal, Space.gutter)
          }
          .scrollIndicators(.hidden)
          .padding(.horizontal, -Space.gutter)
          .padding(.top, Space.s3)
        }
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 0) {
            if query.isEmpty {
              ForEach(Reaction.sections, id: \.name) { section in
                Eyebrow(section.name).padding(.top, Space.s5).id(section.name)
                grid(section.emojis, plus: plus)
              }
            } else {
              let found = Reaction.matching(query)
              if found.isEmpty {
                Text("No emoji called \"\(query)\".").font(.bodyText).foregroundStyle(Palette.inkMuted).padding(.top, Space.s6)
              } else {
                grid(found, plus: plus).padding(.top, Space.s4)
              }
            }
          }
          .padding(.bottom, Space.s6)
        }
        .scrollDismissesKeyboard(.immediately)
      }
      if !plus {
        VStack(spacing: Space.s3) {
          Text("😂 and 🔥 are free. Every other emoji is Plus.").font(.detail).foregroundStyle(Palette.inkMuted)
          Button("Try Plus free") { locked = PlusAsk() }.buttonStyle(LipButtonStyle(kind: .yolk, block: true))
        }
        .padding(.top, Space.s4)
        .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 2).padding(.horizontal, -Space.gutter) }
      }
    }
    .padding(.horizontal, Space.gutter)
    .padding(.bottom, Space.s3)
    .background(Palette.surface)
    .presentationDetents([.large])
    .presentationDragIndicator(.visible)
    .sheet(item: $locked) { ask in PlusSheet(model: model, emoji: ask.emoji) }
  }

  private func grid(_ emojis: [String], plus: Bool) -> some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
      ForEach(emojis, id: \.self) { emoji in
        Button {
          if Reaction.locked(emoji, plus: plus) {
            locked = PlusAsk(emoji: emoji)
          } else {
            pick(emoji)
            dismiss()
          }
        } label: {
          Text(emoji)
            .font(.system(size: 30))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(picked == emoji ? Palette.violetSoft : .clear, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
        }
        .buttonStyle(Pressable())
        .accessibilityLabel(Reaction.name(emoji) + (Reaction.locked(emoji, plus: plus) ? ", Plus" : ""))
      }
    }
    .padding(.top, Space.s2)
  }
}

/// A Plus thing was tapped. For an emoji, first what it is ("The frog is Plus"); then the paywall, in the same sheet.
struct PlusSheet: View {
  let model: AppModel
  var emoji: String?
  @Environment(\.dismiss) private var dismiss
  @State private var paywall = false
  @State private var welcome = false
  @State private var detent: PresentationDetent

  init(model: AppModel, emoji: String? = nil) {
    self.model = model
    self.emoji = emoji
    _detent = State(initialValue: emoji == nil ? .large : .height(400))
  }

  var body: some View {
    Group {
      if let emoji, !paywall {
        VStack(spacing: 0) {
          Text(emoji)
            .font(.system(size: 48))
            .frame(width: 88, height: 88)
            .background(Palette.yolk, in: Circle())
            .padding(.top, Space.s8)
          Text("\(Reaction.name(emoji)) is Plus").font(.titleText).foregroundStyle(Palette.ink).padding(.top, Space.s4)
          Text("Plus has every emoji: frogs, clowns, sloths, the lot. Free for a week.")
            .font(.bodyText)
            .foregroundStyle(Palette.inkMuted)
            .padding(.top, Space.s2)
          Spacer(minLength: Space.s6)
          Button("Try Plus free") {
            withAnimation(.settle) {
              paywall = true
              detent = .large
            }
          }
          .buttonStyle(LipButtonStyle(kind: .yolk, block: true))
          Button("Not now") { dismiss() }.buttonStyle(LipButtonStyle(kind: .ghost, block: true)).padding(.top, Space.s2)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Space.gutter)
        .padding(.bottom, Space.s3)
      } else {
        if welcome {
          PlusWelcome(partner: model.state?.partner?.name ?? "Your person") { dismiss() }
        } else {
          PaywallView(model: model, close: { dismiss() }) {
            await model.plusBought()
            withAnimation(.settle) { welcome = true }
          }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Palette.surface)
    .presentationDetents(emoji == nil ? [.large] : [.height(400), .large], selection: $detent)
    .presentationDragIndicator(.visible)
  }
}

/// Their reaction to your morning, the morning it arrives.
struct ReactionCard: View {
  let emoji: String
  let from: String
  let dare: Bool

  var body: some View {
    HStack(spacing: Space.s4) {
      Text(emoji).font(.system(size: 44)).frame(width: 80, height: 80).background(Palette.yolk, in: Circle()).pop()
      VStack(alignment: .leading, spacing: 2) {
        Text(Reaction.name(emoji)).font(.titleText).foregroundStyle(Palette.ink)
        Text("\(from)'s reaction to your \(dare ? "dare" : "morning")").font(.detail).foregroundStyle(Palette.inkMuted)
      }
      Spacer(minLength: 0)
    }
    .padding(Space.s6)
    .overlay(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).strokeBorder(Palette.line, lineWidth: 2))
    .accessibilityElement(children: .combine)
  }
}

/// A reaction pinned to a morning's corner.
struct ReactionBadge: View {
  let emoji: String
  var body: some View {
    Text(emoji)
      .font(.system(size: 16))
      .frame(width: 30, height: 30)
      .background(Palette.surface, in: Circle())
      .overlay(Circle().strokeBorder(Palette.line, lineWidth: 2))
  }
}

/// Plus is on: the yellow peak, once.
struct PlusWelcome: View {
  let partner: String
  let done: () -> Void
  @State private var shown = false

  var body: some View {
    VStack(spacing: 0) {
      Spacer()
      Text("⭐")
        .font(.system(size: 88))
        .frame(width: 160, height: 160)
        .background(Palette.surface, in: Circle())
        .background(Circle().fill(Palette.yolkLip).offset(y: 6))
        .pop()
      Text("Plus is on, for both of you.").font(.display).padding(.top, Space.s8).accessibilityAddTraits(.isHeader).enter(1)
      Text("\(partner) gets it too. Go pick a frog.").font(.bodyText).padding(.top, Space.s2).enter(2)
      Spacer()
      Button("Let's go", action: done).buttonStyle(LipButtonStyle())
    }
    .multilineTextAlignment(.center)
    .foregroundStyle(Palette.onYolk)
    .padding(.horizontal, Space.gutter)
    .padding(.bottom, Space.s3)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background { ZStack { Palette.yolk; Confetti(colors: [Palette.violet, Palette.blush, Palette.sky, .white]) }.ignoresSafeArea() }
    .onAppear { shown = true }
    .sensoryFeedback(.thump, trigger: shown)
  }
}
