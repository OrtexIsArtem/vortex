import SwiftUI
import VortexCore

/// The map: each raion in its alert's colour, grey without one, hatched where an alert covers only part of it or nothing
/// is known. The borders take the colour under the map, so they read as gaps.
struct AlertMapView: View {
  let map: UkraineMap
  let areas: [String: AreaState]
  /// The tab's map has raion borders; a widget's, the oblasts' only.
  var showsRaions = true
  /// The colour under the map.
  var background = VortexColor.windowBackground

  var body: some View {
    Canvas { context, size in
      let fit = Self.fit(map.bounds, in: size)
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
      context.stroke(map.oblastBorders.applying(fit), with: .color(background), lineWidth: showsRaions ? 1.4 : 1)
    }
    .aspectRatio(map.bounds.width / map.bounds.height, contentMode: .fit)
    .accessibilityElement()
    .accessibilityLabel(Text("Map of air alerts in Ukraine", bundle: .module))
  }

  /// Scales the map to fit `size` and centres it.
  private static func fit(_ bounds: CGRect, in size: CGSize) -> CGAffineTransform {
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
