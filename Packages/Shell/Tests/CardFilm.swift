import AppKit
import SwiftUI
import VortexCore

@testable import VortexShell

/// A panel at the notch as it moves, frame after frame, off the screen. SwiftUI's time goes on by hand, so nothing waits
/// and a busy machine changes nothing. Its ways are those CardController sends it.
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
    let view = NSHostingView(rootView: AnyView(content.environment(\.isReduceMotionForced, false)))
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

  func answer(_ button: String) {
    if case let .card(page) = model.content { model.take(button, of: page.id) }
  }

  func goBack() {
    withAnimation(CardMotion.back(isAnswered: model.isAnswered)) { model.goBack(earWidth: 0) }
  }

  /// Lets time pass, frame after frame.
  func run(_ seconds: Double, look: () -> Void = {}) {
    for _ in 0..<Int((seconds * 60).rounded()) {
      for view in [panel, black] { view._renderForTest(interval: 1.0 / 60) }
      look()
    }
  }

  /// The same, with an eye on its edge.
  func watch(_ seconds: Double) {
    run(seconds) { mostOutside = max(mostOutside, pointsOutside) }
  }

  // MARK: What shows

  /// The lightest point of an area of the content, from 0 to 1.
  func light(in area: CGRect) -> Double { lights(in: area).max() ?? 0 }

  /// Of each of its rows, from the top.
  func lights(in area: CGRect) -> [Double] {
    let picture = Self.picture(of: panel, .none), width = Int(panel.bounds.width)
    let points = area.offsetBy(dx: VortexMetrics.shoulder, dy: 0)
    let columns = Int(points.minX)..<Int(points.maxX)
    return (Int(points.minY)..<Int(points.maxY)).map { row in Double(columns.map { picture[row * width + $0] }.max() ?? 0) / 255 }
  }

  /// How many points of what it says stood outside its black at the worst moment.
  private(set) var mostOutside = 0

  private var pointsOutside: Int {
    let (all, black) = (Self.picture(of: panel, .alphaOnly), Self.picture(of: black, .alphaOnly))
    guard all != black else { return 0 }
    // But for the paws of the one who closes it: they hang below the edge, and go a little to the side as the card goes.
    let width = Int(panel.bounds.width), grip = Int(model.stage.grip) + (width - Int(model.stage.size.width)) / 2
    let reach = model.stage.closing == nil ? 0 : model.stage.closing == .folds ? 24 : 12, paws = grip - reach..<grip + reach
    // By hand: a closure for each of 200,000 points takes a debug build 20 ms a frame.
    return all.withUnsafeBufferPointer { all in
      black.withUnsafeBufferPointer { black in
        var (count, index) = (0, 0)
        while index < all.count {
          if all[index] > 12, Int(all[index]) - Int(black[index]) > 12, !paws.contains(index % width) { count += 1 }
          index += 1
        }
        return count
      }
    }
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
        .frame(width: model.stage.size.width, height: model.stage.size.height)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .pulled(model.stage.closing)
    }
  }
}
