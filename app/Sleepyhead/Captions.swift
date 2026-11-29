import AVFoundation
import CoreImage
import CoreText

#if canImport(UIKit)
  import UIKit
#endif

/// What was typed and when, drawn into the clip: their sentence on top, your typing below, appearing letter by
/// letter with the typos, so it survives Save and Post. Nothing here touches the main actor: AVFoundation composes
/// the video on its own queue.
nonisolated struct Captions: Sendable {
  struct Stroke: Sendable, Equatable {
    /// Seconds since filming started.
    var at: TimeInterval
    var text: String
  }

  /// The small line at the top, e.g. `Sam: type “I'm up, I promise”`.
  var header: String
  /// Every state of the text field, oldest first.
  var strokes: [Stroke]

  /// What the field showed `time` seconds into the clip.
  func text(at time: TimeInterval) -> String { strokes.last { $0.at <= time }?.text ?? "" }

  /// A video composition that lays the captions over every frame of `asset`.
  func composition(for asset: AVAsset) async throws -> AVVideoComposition {
    guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw CocoaError(.fileReadUnknown) }
    let (natural, transform) = try await track.load(.naturalSize, .preferredTransform)
    let upright = natural.applying(transform)
    let width = abs(upright.width), height = abs(upright.height)
    let margin = width * 0.05

    // Every picture is drawn once, here, so the per-frame work is only laying one image over another.
    let top = Self.image(header, fontSize: width * 0.05, width: width - 2 * margin)
    var lines: [String: CIImage] = [:]
    for stroke in strokes where !stroke.text.isEmpty && lines[stroke.text] == nil {
      lines[stroke.text] = Self.image(stroke.text, fontSize: width * 0.095, width: width - 2 * margin)
    }
    let typed = lines

    return try await AVVideoComposition.videoComposition(with: asset) { request in
      var frame = request.sourceImage
      let extent = frame.extent
      if let top {
        let place = CGAffineTransform(translationX: extent.minX + margin, y: extent.maxY - top.extent.height - height * 0.05)
        frame = top.transformed(by: place).composited(over: frame)
      }
      if let line = typed[text(at: request.compositionTime.seconds)] {
        // Anchored by its bottom edge, so a longer sentence grows upwards over the face.
        let place = CGAffineTransform(translationX: extent.minX + margin, y: extent.minY + height * 0.11)
        frame = line.transformed(by: place).composited(over: frame)
      }
      request.finish(with: frame.cropped(to: extent), context: nil)
    }
  }

  /// White wrapped text with a dark edge, as a picture `width` wide and as tall as the text needs.
  static func image(_ string: String, fontSize: CGFloat, width: CGFloat) -> CIImage? {
    let text = NSAttributedString(
      string: string,
      attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font(fontSize),
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1),
      ])
    let setter = CTFramesetterCreateWithAttributedString(text)
    let pad = fontSize * 0.4  // room for the shadow
    let fit = CTFramesetterSuggestFrameSizeWithConstraints(
      setter, CFRange(), nil, CGSize(width: width - 2 * pad, height: .greatestFiniteMagnitude), nil)
    let pixelsWide = Int(width.rounded(.up)), pixelsHigh = Int((fit.height + 2 * pad).rounded(.up))
    guard pixelsWide > 0, pixelsHigh > 0,
      let context = CGContext(
        data: nil, width: pixelsWide, height: pixelsHigh, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.setShadow(
      offset: CGSize(width: 0, height: -fontSize * 0.04), blur: fontSize * 0.16, color: CGColor(gray: 0, alpha: 0.9))
    let box = CGRect(x: pad, y: pad, width: CGFloat(pixelsWide) - 2 * pad, height: fit.height.rounded(.up))
    let frame = CTFramesetterCreateFrame(setter, CFRange(), CGPath(rect: box, transform: nil), nil)
    // Twice: the second pass thickens the dark edge so white letters hold on a bright wall.
    CTFrameDraw(frame, context)
    CTFrameDraw(frame, context)
    return context.makeImage().map { CIImage(cgImage: $0) }
  }

  /// The app's rounded semibold, the same letters as the live captions on screen.
  static func font(_ size: CGFloat) -> CTFont {
    #if canImport(UIKit)
      let base = UIFont.systemFont(ofSize: size, weight: .semibold)
      return (base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base) as CTFont
    #else
      return CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil) ?? CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
    #endif
  }
}
