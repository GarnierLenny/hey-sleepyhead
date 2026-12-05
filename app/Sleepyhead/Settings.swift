import SwiftUI

// Settings: Plus first (it's what most people come for), then your pair, the look, what the app may do.

struct SettingsSheet: View {
  let model: AppModel
  @State private var confirmUnpair = false
  @State private var plusSheet = false
  @State private var faceSheet = false
  @AppStorage(Appearance.key) private var appearance = Appearance.system.rawValue
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Button {
          dismiss()
        } label: {
          Image(systemName: "xmark").font(.system(size: 20, weight: .bold)).foregroundStyle(Palette.inkMuted).frame(width: 44, height: 44)
        }
        .buttonStyle(Pressable())
        .padding(.leading, -Space.s3)
        .accessibilityLabel("Close")
        Text("Settings").font(.display).foregroundStyle(Palette.ink).padding(.top, Space.s4).accessibilityAddTraits(.isHeader)

        plus.padding(.top, Space.s6)

        if let partner = model.state?.partner, let me = model.state?.me {
          section("Your pair")
          group {
            Button { faceSheet = true } label: {
              row {
                Avatar(name: me.name, face: model.myFace, size: 32)
                value(me.name, nil)
              }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Your face")
            row {
              Avatar(name: partner.name, face: model.partnerFace, size: 32)
              value(partner.name, "Paired")
            }
            if let code = model.state?.code { row { value("Pair code", code) } }
          }
        }

        section("Look")
        HStack(spacing: 4) {
          ForEach(Appearance.allCases) { look in
            Button(look.label) { appearance = look.rawValue }
              .buttonStyle(SegmentStyle(picked: appearance == look.rawValue))
          }
        }
        .padding(4)
        .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        .padding(.top, Space.s2)

        section("What the app can do")
        group {
          permission("Alarms", on: model.alarms == .authorized, ask: model.alarms == .notDetermined) { await model.askAlarms() }
          permission("Notifications", on: model.notifications == .authorized, ask: model.notifications == .notDetermined) {
            await model.askNotifications()
          }
          permission("Camera", on: model.camera == .authorized, ask: model.camera == .notDetermined) { await model.askCamera() }
        }

        section("More")
        group {
          Link(destination: Api.base.appending(path: "privacy")) { row { value("Privacy", nil) } }
          Link(destination: Api.base.appending(path: "support")) { row { value("Help", nil) } }
        }

        #if DEBUG
          BothSidesSection(model: model)
        #endif

        if !model.testPair {
          Button {
            confirmUnpair = true
          } label: {
            Text("Unpair and delete everything").foregroundStyle(Palette.alarmText)  // inside the label: the style's violet can't win
          }
          .buttonStyle(LipButtonStyle(kind: .ghost))
            .padding(.top, Space.s6)
          Text("Deletes both of you, every voice and every reply.")
            .font(.detail)
            .foregroundStyle(Palette.inkMuted)
            .frame(maxWidth: .infinity)
        }
      }
      .padding(.horizontal, Space.gutter)
      .padding(.top, Space.s2)
      .padding(.bottom, Space.s8)
    }
    .background(Palette.surface)
    .sheet(isPresented: $plusSheet) { PlusSheet(model: model) }
    .sheet(isPresented: $faceSheet) {
      FaceStep(name: model.state?.me.name ?? "", editing: true, current: model.myFace) { face in
        faceSheet = false
        Task { await model.setFace(face) }
      }
    }
    .confirmationDialog("Unpair from \(model.state?.partner?.name ?? "them")?", isPresented: $confirmUnpair, titleVisibility: .visible) {
      Button("Unpair and delete", role: .destructive) {
        Task {
          await model.unpair()
          dismiss()
        }
      }
    } message: {
      Text("This can't be undone.")
    }
  }

  @ViewBuilder private var plus: some View {
    if model.plus {
      HStack(spacing: Space.s4) {
        Text("⭐").font(.system(size: 34))
        VStack(alignment: .leading, spacing: 2) {
          Text("Plus is on").font(.titleText)
          Text("For both of you. Every emoji, every saved alarm.").font(.detail)
        }
        Spacer(minLength: 0)
      }
      .foregroundStyle(Palette.ink)
      .padding(Space.s5)
      .overlay(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).strokeBorder(Palette.yolk, lineWidth: 2))
    } else {
      Button {
        plusSheet = true
      } label: {
        HStack(spacing: Space.s4) {
          Text("⭐").font(.system(size: 34))
          VStack(alignment: .leading, spacing: 2) {
            Text("Try Plus free").font(.titleText)
            Text("Every emoji, every saved alarm. Free for a week.").font(.detail).multilineTextAlignment(.leading)
          }
          Spacer(minLength: 0)
          Image(systemName: "chevron.right").font(.system(size: 18, weight: .heavy))
        }
        .foregroundStyle(Palette.onYolk)
        .padding(Space.s5)
        .lipped(RoundedRectangle(cornerRadius: Radius.md, style: .continuous), fill: Palette.yolk, lip: Palette.yolkLip)
      }
      .buttonStyle(.plain)
    }
  }

  private func section(_ title: String) -> some View {
    Eyebrow(title).padding(.top, Space.s8)
  }

  /// Rows in one outlined card, a line between each.
  private func group<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
    VStack(spacing: 0) {
      Group(subviews: rows()) { subviews in
        ForEach(Array(subviews.enumerated()), id: \.element.id) { index, subview in
          if index > 0 { Rectangle().fill(Palette.line).frame(height: 2) }
          subview
        }
      }
    }
    .overlay(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).strokeBorder(Palette.line, lineWidth: 2))
    .padding(.top, Space.s2)
  }

  private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    HStack(spacing: Space.s3) { content() }
      .padding(.horizontal, Space.s4)
      .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
      .contentShape(Rectangle())
  }

  /// A name, then its value (or a chevron when it opens something).
  private func value(_ name: String, _ value: String?) -> some View {
    HStack {
      Text(name).font(.bodyStrong).foregroundStyle(Palette.ink)
      Spacer()
      if let value {
        Text(value).font(.bodyText).foregroundStyle(Palette.inkMuted)
      } else {
        Image(systemName: "chevron.right").font(.system(size: 16, weight: .heavy)).foregroundStyle(Palette.inkMuted)
      }
    }
  }

  /// On, or a way to turn it on: ask the first time, iOS Settings after a no.
  private func permission(_ name: String, on: Bool, ask: Bool, _ asking: @escaping () async -> Void) -> some View {
    row {
      if on {
        value(name, "On")
      } else {
        Text(name).font(.bodyStrong).foregroundStyle(Palette.ink)
        Spacer()
        Button("Turn on") {
          if ask { Task { await asking() } } else { AppModel.openSettings() }
        }
        .buttonStyle(LipButtonStyle(kind: .secondary, small: true, block: false))
      }
    }
  }
}

/// One option of a segmented choice: white and violet-edged when picked.
private struct SegmentStyle: ButtonStyle {
  var picked: Bool
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.bodyStrong)
      .fontWeight(.heavy)
      .foregroundStyle(picked ? Palette.violetText : Palette.inkMuted)
      .frame(maxWidth: .infinity, minHeight: 40)
      .background(picked ? Palette.surface : .clear, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).strokeBorder(picked ? Palette.violet : .clear, lineWidth: 2))
      .contentShape(Rectangle())
      .animation(.press) { $0.scaleEffect(configuration.isPressed ? Motion.shrink : 1) }
      .sensoryFeedback(.tick, trigger: picked)
  }
}

#if DEBUG
  /// Debug builds only: play both sides of a test pair on this phone, to set your own alarm.
  private struct BothSidesSection: View {
    let model: AppModel
    @State private var partner = "Sam"
    @State private var busy = false
    @AppStorage("lastRing") private var lastRing: String?

    var body: some View {
      VStack(alignment: .leading, spacing: Space.s2) {
        Eyebrow("Test the morning · debug build").padding(.top, Space.s8)
        Button("Ring my alarm in 10 seconds") { run { await model.ringSoon() } }
          .buttonStyle(LipButtonStyle(kind: .secondary))
        Text(
          model.state?.incoming == nil
            ? "Nothing is recorded for you: it rings with the last voice and a sample sentence, and the reply won't send."
            : "\(model.state?.partner.map { "\($0.name)'s" } ?? "Their") voice and \(model.state?.incoming?.dare == true ? "dare" : "sentence"), as if it were the morning. Lock the phone to see it ring. Your real alarm is set again afterwards."
        )
        .font(.detail)
        .foregroundStyle(Palette.inkMuted)
        if let lastRing { Text("Last ring · \(lastRing)").font(.detail).foregroundStyle(Palette.ink) }
        Eyebrow("Both sides · debug build").padding(.top, Space.s8)
        if model.testPair {
          Text("You're playing \(model.state?.me.name ?? "…")").font(.bodyStrong).foregroundStyle(Palette.ink)
          Button("Switch to \(model.state?.partner?.name ?? "the other side")") { run { await model.switchSide() } }
            .buttonStyle(LipButtonStyle(kind: .secondary))
          Button(model.realPairAside ? "Back to my real pair" : "End the test pair") { run { await model.endTestPair() } }
            .buttonStyle(LipButtonStyle(kind: .ghost))
          Text("Only your side sets alarms on this phone. Record their alarm for you, then switch back to yourself before you sleep.")
            .font(.detail)
            .foregroundStyle(Palette.inkMuted)
        } else {
          TextField("Their name", text: $partner).field()
          Button("Start a test pair") { run { await model.startTestPair(partner: partner) } }
            .buttonStyle(LipButtonStyle(kind: .secondary))
            .disabled(partner.trimmingCharacters(in: .whitespaces).isEmpty)
          Text("A second pair on this phone: you, and a test partner you can switch to. Your real pair waits aside.")
            .font(.detail)
            .foregroundStyle(Palette.inkMuted)
        }
      }
      .disabled(busy)
    }

    private func run(_ work: @escaping () async -> Void) {
      busy = true
      Task {
        await work()
        busy = false
      }
    }
  }
#endif
