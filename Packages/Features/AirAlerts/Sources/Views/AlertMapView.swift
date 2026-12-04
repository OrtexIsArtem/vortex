import SwiftUI
import VortexCore

/// The map: each raion in its alert's colour, grey without one, hatched where an alert covers only part of it or nothing
/// is known. Raion borders take the colour under the map, so they read as gaps; a thin faint grey line outlines each
/// oblast, the coast and the country's border, and a white one the person's oblast. Over every line, on the tab's map and
/// the Full widget's while their setting is on, the capitals' small grey dots and names: Kyiv, the other oblast centres,
/// Simferopol and Sevastopol, each name on the side the map gives it, so none meet. Zoomed, only the shapes grow: every
/// line, dot and name is drawn on screen at its own size.
struct AlertMapView: View, Animatable {
  let map: UkraineMap
  let areas: [String: AreaState]
  /// The shapes of the person's oblast, outlined in white; none before an area is chosen.
  var ownOblast: Set<String> = []
  /// The tab's map and the Full widget's, both large, have raion borders; the smaller widgets' only the oblasts', in a
  /// little thinner lines.
  var showsRaions = true
  /// The capitals' dots and names: the tab's map and the Full widget's, while the settings have them.
  var showsCityNames = false
  /// The tab's zoom; the widgets' maps are never zoomed.
  var zoom = MapZoom()
  /// The colour under the map.
  var background = VortexColor.windowBackground

  // The zoom, so a reset glides back to the whole map. SwiftUI interpolates it off the main actor's view updates; plain
  // numbers are safe to hand over.
  nonisolated var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
    get { AnimatablePair(zoom.scale, AnimatablePair(zoom.offset.width, zoom.offset.height)) }
    set { zoom = MapZoom(scale: newValue.first, offset: CGSize(width: newValue.second.first, height: newValue.second.second)) }
  }

  var body: some View {
    Canvas { context, size in
      let fit = Self.fit(map.bounds, in: size).concatenating(zoom.transform)
      // One path for each state, filled once: neighbours of one colour show no seam.
      var groups: [AreaState: Path] = [:]
      for shape in map.shapes {
        groups[areas[shape.id] ?? .unknown, default: Path()].addPath(shape.path, transform: fit)
      }
      let hatch = Self.hatch(size)
      for (state, path) in groups {
        switch state {
        case let .alert(level):
          context.fill(path, with: .color(level.color))
        case .calm:
          context.fill(path, with: .color(VortexColor.track))
        case let .partial(level):
          context.fill(path, with: .color(VortexColor.track))
          context.drawLayer { layer in
            layer.clip(to: path)
            layer.stroke(hatch, with: .color(level.color), lineWidth: 1.5)
          }
        case .unknown:
          context.fill(path, with: .color(VortexColor.track))
          context.drawLayer { layer in
            layer.clip(to: path)
            layer.stroke(hatch, with: .color(VortexColor.tertiaryText.opacity(0.6)), lineWidth: 0.75)
          }
        }
      }
      if showsRaions {
        context.stroke(map.raionBorders.applying(fit), with: .color(background), lineWidth: 0.6)
      }
      // Each set of lines stroked as one path: where its stretches meet, nothing is drawn twice. The oblasts' stay faint,
      // so the fills and the white outline lead.
      var oblasts = map.oblastBorders
      oblasts.addPath(map.outline)
      context.stroke(
        oblasts.applying(fit),
        with: .color(VortexColor.secondaryText.opacity(0.55)),
        style: Self.line(showsRaions ? 0.5 : 0.4)
      )
      if !ownOblast.isEmpty {
        var own = Path()
        for border in map.borders(around: ownOblast) { own.addPath(border.line) }
        context.stroke(own.applying(fit), with: .color(VortexColor.primaryText), style: Self.line(showsRaions ? 1.6 : 1.2))
      }
      if showsCityNames {
        drawNames(in: context, fit: fit, size: size)
      }
    }
    .aspectRatio(map.bounds.width / map.bounds.height, contentMode: .fit)
    .accessibilityElement()
    .accessibilityLabel(Text("Map of air alerts in Ukraine", bundle: .module))
  }

  /// Each capital's dot, 2 pt, and its name on the side the map gives it, 8.5 pt regular, both quiet in grey and ringed
  /// in the colour under the map so they read over any fill. Zoomed, those too far out of the frame to show are skipped.
  private func drawNames(in context: GraphicsContext, fit: CGAffineTransform, size: CGSize) {
    // The longest name, «Івано-Франківськ», is about 76 pt wide, 3 pt from its dot.
    let reach = CGRect(origin: .zero, size: size).insetBy(dx: -84, dy: -16)
    for capital in map.capitals {
      let point = capital.point.applying(fit)
      guard reach.contains(point) else { continue }
      let dot = Path(ellipseIn: CGRect(x: point.x - 1, y: point.y - 1, width: 2, height: 2))
      context.stroke(dot, with: .color(background), lineWidth: 1)
      context.fill(dot, with: .color(VortexColor.secondaryText))

      var name = context.resolve(Text(verbatim: capital.shownName).font(.system(size: 8.5, weight: .regular)))
      let anchor = capital.side.anchor
      // 3 pt from the dot's centre, straight out or along the diagonal.
      let away = CGVector(dx: 0.5 - anchor.x, dy: 0.5 - anchor.y)
      let length = hypot(away.dx, away.dy)
      let at = CGPoint(x: point.x + away.dx / length * 3, y: point.y + away.dy / length * 3)
      name.shading = .color(background)
      for offset in Self.halo {
        context.draw(name, at: CGPoint(x: at.x + offset.dx, y: at.y + offset.dy), anchor: anchor)
      }
      name.shading = .color(VortexColor.secondaryText)
      context.draw(name, at: at, anchor: anchor)
    }
  }

  /// An outline's stroke: rounded, so its stretches join without a notch.
  private static func line(_ width: CGFloat) -> StrokeStyle {
    StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
  }

  /// A name's halo: the name drawn first three quarters of a point out in eight directions.
  private static let halo = (0..<8).map { step in
    CGVector(dx: 0.75 * cos(Double(step) * .pi / 4), dy: 0.75 * sin(Double(step) * .pi / 4))
  }

  /// Scales the map to fit `size` and centres it.
  static func fit(_ bounds: CGRect, in size: CGSize) -> CGAffineTransform {
    let scale = min(size.width / bounds.width, size.height / bounds.height)
    return CGAffineTransform(
      a: scale, b: 0, c: 0, d: scale,
      tx: (size.width - bounds.width * scale) / 2 - bounds.minX * scale,
      ty: (size.height - bounds.height * scale) / 2 - bounds.minY * scale
    )
  }

  /// Diagonal lines 4 pt apart across the whole canvas.
  private static func hatch(_ size: CGSize) -> Path {
    var path = Path()
    var x = -size.height
    while x < size.width {
      path.move(to: CGPoint(x: x, y: size.height))
      path.addLine(to: CGPoint(x: x + size.height, y: 0))
      x += 4
    }
    return path
  }
}

extension UkraineMap.Capital.Side {
  /// The point of the name that sits by the dot: its leading edge's middle for a name on the right.
  var anchor: UnitPoint {
    switch self {
    case .right: .leading
    case .aboveRight: .bottomLeading
    case .above: .bottom
    case .aboveLeft: .bottomTrailing
    case .left: .trailing
    case .belowLeft: .topTrailing
    case .below: .top
    case .belowRight: .topLeading
    }
  }
}
