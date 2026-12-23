import AppKit
import SwiftUI
import VortexCore

@testable import VortexShell

/// A panel at the notch as it moves, frame after frame: off the screen, in a time of its own. Its ways are those
/// CardController sends it.
@MainActor
final class CardFilm {
  let model: CardPanelModel
  private let panel: NSHostingView<AnyView>
  private let black: NSHostingView<AnyView>

  init(_ content: CardContent, at place: CardPlace) {
    model = CardPanelModel(content: content, place: place)
    let size = place.frame(for: CGSize(width: place.cardWidth, height: CardMetrics.maxHeight)).size
    (panel, black) = (Self.view(CardPanelView(model: model) { _ in }, size), Self.view(BlackAlone(model: model), size))
  }

  private static func view(_ content: some View, _ size: CGSize) -> NSHostingView<AnyView> {
    let view = NSHostingView(rootView: AnyView(content))
    view.wantsLayer = true
    view.frame.size = size
    view._renderForTest(interval: 0)
    return view
  }

  // MARK: Its ways

  func comeOut() {
    withAnimation(.spring(CardMotion.drop)) { model.comeOut() }
  }

  func show(_ content: CardContent) {
    let size = content.size(at: model.place)
    withAnimation(CardMotion.turn(isLower: size.height < model.stage.size.height, isAnswered: model.isAnswered)) {
      model.show(content, size: size)
    }
  }

  func goBack() {
    withAnimation(CardMotion.back(isAnswered: model.isAnswered)) { model.goBack(earWidth: 0) }
  }

  /// Lets time pass, and looks at every frame.
  func run(_ seconds: Double, look: () -> Void = {}) {
    for _ in 0..<Int((seconds * 60).rounded()) {
      for view in [panel, black] { view._renderForTest(interval: 1.0 / 60) }
      look()
    }
  }

  // MARK: What shows

  /// The lightest point of an area of the content, from 0 to 1.
  func light(in area: CGRect) -> Double {
    let picture = Self.picture(of: panel, .none), width = Int(panel.bounds.width)
    let points = area.offsetBy(dx: VortexMetrics.shoulder, dy: 0)
    let rows = Int(points.minY)..<Int(points.maxY)
    return rows.map { Double(picture[$0 * width + Int(points.minX)..<$0 * width + Int(points.maxX)].max() ?? 0) / 255 }.max() ?? 0
  }

  /// How many points of what it says stand outside its black.
  var pointsOutside: Int {
    zip(Self.picture(of: panel, .alphaOnly), Self.picture(of: black, .alphaOnly)).count { Int($0) - Int($1) > 12 }
  }

  /// What a view draws, a byte for a point from the top left corner: its light, or with `alphaOnly` how much it covers.
  private static func picture(of view: NSView, _ kind: CGImageAlphaInfo) -> [UInt8] {
    let (width, height) = (Int(view.bounds.width), Int(view.bounds.height))
    var bytes = [UInt8](repeating: 0, count: width * height)
    bytes.withUnsafeMutableBytes { bytes in
      let context = CGContext(
        data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: kind.rawValue
      )
      guard let context, let layer = view.layer else { return }
      context.concatenate(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: CGFloat(height)))
      layer.render(in: context)
    }
    return bytes
  }

  /// The panel without what it says.
  private struct BlackAlone: View {
    let model: CardPanelModel

    var body: some View {
      CardBlack(outline: CardOutline(model.stage, hangs: model.place.notch != nil, reduceMotion: false))
    }
  }
}
