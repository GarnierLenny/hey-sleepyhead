import AVFoundation
import CoreImage
import SwiftUI
import UniformTypeIdentifiers

// A morning over its clip (the viewer, Home's clip) and as it leaves the app (Save, Share): the words typing
// themselves the way they were typed, the reaction, and on a shared copy a quiet signature, like a postmark.

/// One morning as it shows over its clip.
nonisolated struct MorningCard: Sendable {
  var id: String
  var say: String?
  var dare: Bool
  /// How it was typed ([] for a dare). Nil: an older clip, its words already drawn into the picture.
  var strokes: [Captions.Stroke]?
  var reaction: String?
  /// "6:34" and "Thu 3 Dec", in the clock of whoever woke.
  var time: String
  var day: String

  /// The words to lay over the clip: only a newer clip has none in its picture.
  var words: String? { strokes == nil ? nil : say.flatMap { $0.isEmpty ? nil : $0 } }
}

extension MorningCard {
  init(id: String, say: String?, dare: Bool, strokes: [Captions.Stroke]?, reaction: String?, date: Date, zone: TimeZone) {
    var style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
    style.timeZone = zone
    self.init(
      id: id, say: say, dare: dare, strokes: strokes, reaction: reaction, time: Clock.time(date, in: zone), day: date.formatted(style))
  }
}

extension ReplyRef {
  /// `zone`: the clock of whoever woke. `reaction`: the latest one, when it changed since this was loaded.
  func card(zone: TimeZone, reaction: String? = nil) -> MorningCard {
    MorningCard(id: id, say: say, dare: dare == true, strokes: strokes, reaction: reaction ?? self.reaction, date: created, zone: zone)
  }
}

// MARK: What shows over the clip

/// What they did to stop it: the sentence in its bubble, or the dare. The bubble is sized by the finished sentence
/// and `typed` (what the field showed at that moment of the clip) fills it, so the bubble and the sticker on its
/// corner hold still while it types. `at`: when it rang, on a shared copy.
struct MorningWords: View {
  let say: String
  let dare: Bool
  var typed: String? = nil
  var final: String? = nil
  var at: String? = nil

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s2) {
      if dare {
        Text(at.map { "💃 Dare · \($0)" } ?? "💃 Dare")
          .font(.system(size: 13, weight: .heavy, design: .rounded))
          .textCase(.uppercase)
          .tracking(0.6)
          .foregroundStyle(Palette.onSunrise)
          .padding(.horizontal, Space.s3)
          .frame(height: 28)
          .background(Palette.sunrise, in: Capsule())
        Text(say)
          .font(.system(size: 28, weight: .heavy, design: .rounded))
          .foregroundStyle(.white)
          .shadow(color: .black.opacity(0.45), radius: 12, y: 2)
      } else {
        Text(at.map { "Typed it · \($0)" } ?? "Typed it")
          .font(.label).textCase(.uppercase).tracking(0.6).foregroundStyle(.white.opacity(0.85))
        ZStack(alignment: .topLeading) {
          line(final ?? say).hidden()
          line(typed ?? final ?? say, marked: true)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        // Its edge holds on a white duvet.
        .shadow(color: Color(hex: 0x140A32).opacity(0.18), radius: 8, y: 4)
      }
    }
    .frame(maxWidth: 300, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(dare ? "Dare: \(say)" : "Typed: \(final ?? say)")
  }

  /// `marked`: each letter green when it's the sentence's, red on a pink patch when it isn't (a space or a comma
  /// typed wrong still shows), as it was at that moment. Fixed colours: the bubble is white in both themes, and
  /// both keep 4.5:1 on it.
  private func line(_ text: String, marked: Bool = false) -> some View {
    var letters = AttributedString()
    for (character, mark) in zip(text, marked ? Sentence.marks(text, say) : Array(repeating: .ignored, count: text.count)) {
      var piece = AttributedString(String(character))
      switch mark {
      case .right: piece.foregroundColor = Color(hex: 0x0E7A43)
      case .wrong:
        piece.foregroundColor = Color(hex: 0xC4271D)
        piece.backgroundColor = Color(hex: 0xFDE2E0)
      case .ignored: break
      }
      letters += piece
    }
    return (Text(letters) + Text(" ▏").foregroundStyle(Palette.violet))
      .font(.system(size: 22, weight: .heavy, design: .rounded))
      .foregroundStyle(Color(hex: 0x17132A))
  }
}

extension MorningCard {
  /// What the bubble shows `time` seconds into the clip; nil: the finished sentence.
  func typed(at time: TimeInterval?) -> String? {
    guard let strokes, !strokes.isEmpty, let time else { return nil }
    return Captions.text(strokes, at: time)
  }
}

/// The quiet mark on a shared morning: the wordmark and the day, under the words.
struct MorningSignature: View {
  let day: String

  var body: some View {
    HStack(spacing: Space.s2) {
      Image("HeyWordmarkWhite").resizable().scaledToFit().frame(width: 88)
      Text("· \(day)").font(.system(size: 13, weight: .semibold, design: .rounded))
    }
    .foregroundStyle(.white)
    .opacity(0.8)
    .compositingGroup()
    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("hey sleepyhead, \(day)")
  }
}

// MARK: The shared copy

/// A morning as it leaves the app. Share hands this to the share sheet, which exports it when a place is picked.
nonisolated struct SignedMorning: Transferable {
  let clip: URL
  let card: MorningCard

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(exportedContentType: .mpeg4Movie) { SentTransferredFile(try await $0.export()) }
  }

  /// The clip with the words, the reaction and the signature drawn in. Once per morning and reaction.
  func export() async throws -> URL {
    let reaction = card.reaction.map { $0.unicodeScalars.map { String($0.value, radix: 16) }.joined() } ?? "none"
    let out = URL.cachesDirectory.appending(path: "signed-\(card.id.prefix(8))-\(reaction)/Morning, \(card.day).mp4")
    if FileManager.default.fileExists(atPath: out.path) { return out }

    let asset = AVURLAsset(url: clip)
    guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw CocoaError(.fileReadUnknown) }
    let (natural, transform) = try await track.load(.naturalSize, .preferredTransform)
    let upright = natural.applying(transform)
    let size = CGSize(width: abs(upright.width), height: abs(upright.height))
    let strength = await Scrim.measure(asset)
    let pictures = await SignedPictures(card, size: size, strength: strength)

    // Each picture was drawn once; per frame it's only laying them over the clip.
    let composition = try await AVVideoComposition.videoComposition(with: asset) { request in
      let extent = request.sourceImage.extent
      var frame = pictures.backdrop.transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))
        .composited(over: request.sourceImage)
      if let block = pictures.block(at: request.compositionTime.seconds) {
        frame = block.transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY + pictures.blockBottom))
          .composited(over: frame)
      }
      request.finish(with: frame.cropped(to: extent), context: nil)
    }
    try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
      throw CocoaError(.fileWriteUnknown)
    }
    session.videoComposition = composition
    try await session.export(to: out, as: .mp4)
    return out
  }
}

extension SignedMorning {
  /// Saves the signed copy to Photos (with no card, the clip as is). False when it couldn't be made.
  @MainActor static func save(_ clip: URL, card: MorningCard?) async -> Bool {
    let file = if let card { try? await SignedMorning(clip: clip, card: card).export() } else { clip }
    guard let file else { return false }
    UISaveVideoAtPathToSavedPhotosAlbum(file.path, nil, nil, nil)
    return true
  }
}

/// The overlay of a shared morning, drawn once: what never changes (the gradient and the signature) at the clip's
/// size, and the words with the reaction, once per state of the typing.
nonisolated struct SignedPictures: Sendable {
  /// The signature sits this far up the frame, clear of the buttons Instagram, TikTok and Reels draw at the bottom.
  static let bottom: CGFloat = 0.19
  static let blockHeight: CGFloat = 200

  let backdrop: CIImage
  let blocks: [String: CIImage]
  let strokes: [Captions.Stroke]
  let still: CIImage?
  /// Pixels from the bottom of the frame to the bottom of the words.
  let blockBottom: CGFloat

  func block(at time: TimeInterval) -> CIImage? { strokes.isEmpty ? still : blocks[Captions.text(strokes, at: time)] }

  @MainActor init(_ card: MorningCard, size: CGSize, strength: Double) {
    // Laid out on the 390-wide phone frame, drawn at the clip's own pixels.
    let scale = size.width / 390, height = 390 * size.height / size.width
    backdrop = Self.picture(Backdrop(strength: strength, day: card.day, height: height), scale: scale) ?? CIImage.empty()
    let typing = !card.dare && card.words != nil ? card.strokes ?? [] : []
    strokes = typing
    var blocks: [String: CIImage] = [:]
    for text in Set(typing.map(\.text) + [""]) where !typing.isEmpty {
      blocks[text] = Self.picture(Block(card: card, typed: text), scale: scale)
    }
    self.blocks = blocks
    still = typing.isEmpty ? Self.picture(Block(card: card, typed: nil), scale: scale) : nil
    blockBottom = (height * Self.bottom + 18 + 16) * scale
  }

  @MainActor private static func picture(_ view: some View, scale: CGFloat) -> CIImage? {
    let renderer = ImageRenderer(content: view.environment(\.colorScheme, .light))
    renderer.scale = scale
    return renderer.cgImage.map { CIImage(cgImage: $0) }
  }

  /// The gradient, clear over the face, then as dark as this clip needs from just above the words; the signature.
  private struct Backdrop: View {
    let strength: Double
    let day: String
    let height: CGFloat

    var body: some View {
      ZStack(alignment: .bottomLeading) {
        VStack(spacing: 0) {
          Color.clear.frame(height: height * 0.476)
          LinearGradient(colors: [.black.opacity(0), .black.opacity(strength)], startPoint: .top, endPoint: .bottom)
            .frame(height: 80)
          LinearGradient(colors: [.black.opacity(strength), .black.opacity(min(strength + 0.1, 0.85))], startPoint: .top, endPoint: .bottom)
        }
        MorningSignature(day: day)
          .padding(.leading, 20)
          .padding(.bottom, height * SignedPictures.bottom)
      }
      .frame(width: 390, height: height)
    }
  }

  /// The words and the reaction on their corner, bottom-aligned in a fixed box.
  private struct Block: View {
    let card: MorningCard
    let typed: String?

    var body: some View {
      Group {
        if let words = card.words {
          MorningWords(say: words, dare: card.dare, typed: typed, final: card.strokes?.last?.text, at: card.time)
            .frame(width: 290, alignment: .leading)
            .overlay(alignment: .topTrailing) { sticker.offset(x: 6, y: -30) }
        } else {
          HStack { Spacer(); sticker }.frame(width: 290)
        }
      }
      .padding(.leading, 20)
      .frame(width: 390, height: SignedPictures.blockHeight, alignment: .bottomLeading)
    }

    @ViewBuilder private var sticker: some View {
      if let reaction = card.reaction {
        ReactionSticker(emoji: reaction, size: 56, angle: ReactionSticker.tilt(card.id, flip: false))
      }
    }
  }
}

/// The gradient over a morning on screen: dark at the top for the bar, clear over the face, then as dark under the
/// words as this clip needs (`strength`, from `Scrim.measure`).
struct MorningScrim: View {
  var strength = Scrim.lightest

  var body: some View {
    LinearGradient(
      stops: [
        .init(color: .black.opacity(0.5), location: 0), .init(color: .clear, location: 0.2), .init(color: .clear, location: 0.5),
        .init(color: .black.opacity(strength), location: 0.66), .init(color: .black.opacity(max(0.72, strength + 0.1)), location: 1),
      ],
      startPoint: .top, endPoint: .bottom
    )
    .allowsHitTesting(false)
  }
}

/// How dark the gradient under a shared morning's words must be. Measured on the clip, so white text keeps 4.5:1
/// (WCAG) on a white duvet, and stays at the light gradient on a dark bedroom.
nonisolated enum Scrim {
  static let lightest = 0.35, darkest = 0.8

  /// For a background whose bright part is `gray` (sRGB, 0 to 1): the black laid over it so the faintest text
  /// (the signature, white at 80%) reads at 4.5:1.
  static func strength(over gray: Double) -> Double {
    var black = 0.0
    while black < darkest {
      let under = gray * (1 - black), text = 0.8 + 0.2 * under
      if (luminance(text) + 0.05) / (luminance(under) + 0.05) >= 4.5 { break }
      black += 0.01
    }
    return min(max(black, lightest), darkest)
  }

  static func luminance(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }

  static func measure(_ clip: URL) async -> Double { await measure(AVURLAsset(url: clip)) }

  /// Ten frames, the part behind the words: the level 90% of its pixels stay under (a few blown-out ones don't
  /// count). One strength for the whole clip, so it never flickers.
  static func measure(_ asset: AVAsset) async -> Double {
    guard let duration = try? await asset.load(.duration).seconds, duration > 0 else { return lightest }
    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: 180, height: 320)
    let times = (0..<10).map { CMTime(seconds: duration * (Double($0) + 0.5) / 10, preferredTimescale: 600) }
    var levels: [Double] = []
    for await result in generator.images(for: times) {
      if let image = try? result.image { levels += behindTheWords(image) }
    }
    guard !levels.isEmpty else { return lightest }
    levels.sort()
    let bright = levels[min(levels.count - 1, Int(Double(levels.count) * 0.9))]
    // Back from light to the sRGB level the strength works in.
    let gray = bright <= 0.0031308 ? bright * 12.92 : 1.055 * pow(bright, 1 / 2.4) - 0.055
    return strength(over: gray)
  }

  /// The luminance of each pixel where the words and the signature sit.
  private static func behindTheWords(_ image: CGImage) -> [Double] {
    let w = Double(image.width), h = Double(image.height)
    guard let part = image.cropping(to: CGRect(x: w * 0.05, y: h * 0.59, width: w * 0.75, height: h * 0.23).integral),
      let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { return [] }
    context.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
    guard let data = context.data else { return [] }
    let bytes = data.bindMemory(to: UInt8.self, capacity: context.bytesPerRow * part.height)
    var out: [Double] = []
    out.reserveCapacity(part.width * part.height)
    for y in 0..<part.height {
      for x in 0..<part.width {
        let i = y * context.bytesPerRow + x * 4
        out.append(
          0.2126 * luminance(Double(bytes[i]) / 255) + 0.7152 * luminance(Double(bytes[i + 1]) / 255)
            + 0.0722 * luminance(Double(bytes[i + 2]) / 255))
      }
    }
    return out
  }

  static func check() {
    let white = strength(over: 1), black = strength(over: 0), mid = strength(over: 0.6)
    assert(white > 0.55 && white < 0.66, "a white duvet needs about 60% (\(white))")
    assert(black == lightest, "a dark bedroom keeps the light gradient")
    assert(mid >= black && mid <= white)
    let typing = [Captions.Stroke(at: 1, text: "G"), Captions.Stroke(at: 2, text: "Go")]
    assert(Captions.text(typing, at: 0.5) == "" && Captions.text(typing, at: 1.5) == "G" && Captions.text(typing, at: 9) == "Go")
  }
}
