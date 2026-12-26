import AppKit
import SwiftUI
import VortexCore

/// Drawing a frame on a frozen screen (`ScreenOverlay`): the screen dims except inside the frame, the pointer is a
/// crosshair, and a hint above the Dock says what to do and that Esc leaves. The words are the feature's own.
public struct ScreenFraming: View {
  private let screenshot: Screenshot
  private let frame: CGRect?
  private let showsSize: Bool
  private let hint: Text
  private let escape: Text
  private let onChange: (CGRect) -> Void
  private let onEnd: (CGRect) -> Void
  @State private var start: CGPoint?

  /// `frame`, as every frame here, is in points from the screen's top left corner: the one drawn so far, whichever way it
  /// went, nil before the drag. `onChange` gives it at each move, `onEnd` as the mouse is let go.
  public init(
    _ screenshot: Screenshot,
    frame: CGRect?,
    showsSize: Bool = false,
    hint: Text,
    escape: Text,
    onChange: @escaping (CGRect) -> Void,
    onEnd: @escaping (CGRect) -> Void
  ) {
    self.screenshot = screenshot
    self.frame = frame?.standardized
    self.showsSize = showsSize
    self.hint = hint
    self.escape = escape
    self.onChange = onChange
    self.onEnd = onEnd
  }

  public var body: some View {
    let size = screenshot.image.size
    ZStack(alignment: .topLeading) {
      Path { path in
        path.addRect(CGRect(origin: .zero, size: size))
        if let frame { path.addRect(frame) }
      }
      .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))

      if let frame {
        FrameOutline(frame, showsSize: showsSize)
      }

      HStack(spacing: 14) {
        hint
          .foregroundStyle(Color.white)
        escape
          .foregroundStyle(Color.white.opacity(0.55))
      }
      .font(.system(size: 12.5, weight: .medium))
      .padding(.horizontal, 16)
      .frame(height: 34)
      .background(Capsule().fill(Color.black.opacity(0.75)))
      .overlay(Capsule().strokeBorder(Color.white.opacity(0.1)))
      // Above the Dock, which shows on the frozen screen too.
      .frame(width: size.width, height: size.height - screenshot.bottomInset - 28, alignment: .bottom)
      .allowsHitTesting(false)
    }
    .frame(width: size.width, height: size.height, alignment: .topLeading)
    .contentShape(Rectangle())
    .modifier(Crosshair())
    .gesture(
      DragGesture(minimumDistance: 0, coordinateSpace: .local)
        .onChanged { value in
          let start = start ?? value.startLocation
          self.start = start
          onChange(Self.frame(from: start, to: value.location))
        }
        .onEnded { value in
          let start = start ?? value.startLocation
          self.start = nil
          onEnd(Self.frame(from: start, to: value.location))
        }
    )
  }

  /// The rectangle between where the drag began and where the pointer is, whichever way it went.
  private static func frame(from start: CGPoint, to end: CGPoint) -> CGRect {
    CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
  }
}

/// The crosshair pointer: the system's pointer for selecting an area on macOS 15 and later, the crosshair cursor before,
/// which stays until something sets another, so the arrow comes back as the drawing ends.
private struct Crosshair: ViewModifier {
  func body(content: Content) -> some View {
    if #available(macOS 15, *) {
      content.pointerStyle(.rectSelection)
    } else {
      content
        .onContinuousHover { phase in
          if case .active = phase { NSCursor.crosshair.set() }
        }
        .onDisappear { NSCursor.arrow.set() }
    }
  }
}

/// A thin line around the frame, marks at its corners and, where asked for, its size under it.
public struct FrameOutline: View {
  private let frame: CGRect
  private let showsSize: Bool

  public init(_ frame: CGRect, showsSize: Bool = false) {
    self.frame = frame
    self.showsSize = showsSize
  }

  public var body: some View {
    ZStack(alignment: .topLeading) {
      Rectangle()
        .strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
        .frame(width: frame.width, height: frame.height)
        .offset(x: frame.minX, y: frame.minY)
      CornerMarks()
        .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .square))
        .frame(width: frame.width, height: frame.height)
        .offset(x: frame.minX, y: frame.minY)
      if showsSize {
        Text(verbatim: "\(Int(frame.width.rounded())) × \(Int(frame.height.rounded()))")
          .font(.system(size: 11, weight: .medium).monospacedDigit())
          .foregroundStyle(Color.white)
          .padding(.horizontal, 6)
          .padding(.vertical, 3)
          .background(Capsule().fill(Color.black.opacity(0.7)))
          .fixedSize()
          .offset(x: frame.minX, y: frame.maxY + 6)
      }
    }
    .allowsHitTesting(false)
  }
}

/// Short strokes along each corner.
private struct CornerMarks: Shape {
  func path(in rect: CGRect) -> Path {
    let length = min(12, rect.width / 3, rect.height / 3)
    var path = Path()
    for (corner, dx, dy) in [
      (CGPoint(x: rect.minX, y: rect.minY), 1.0, 1.0),
      (CGPoint(x: rect.maxX, y: rect.minY), -1.0, 1.0),
      (CGPoint(x: rect.minX, y: rect.maxY), 1.0, -1.0),
      (CGPoint(x: rect.maxX, y: rect.maxY), -1.0, -1.0),
    ] {
      path.move(to: CGPoint(x: corner.x + dx * length, y: corner.y))
      path.addLine(to: corner)
      path.addLine(to: CGPoint(x: corner.x, y: corner.y + dy * length))
    }
    return path
  }
}

/// The notch over a frozen screen, or a task's whole one, grown a little to the sides like its ears: what is going on, and
/// that Esc leaves.
public struct NotchPill: View {
  private let notch: CGRect?
  private let screenWidth: CGFloat
  private let label: Text

  /// `notch` is nil on a screen without one: the pill stands in the middle of its top all the same.
  public init(notch: CGRect?, screenWidth: CGFloat, label: Text) {
    self.notch = notch
    self.screenWidth = screenWidth
    self.label = label
  }

  public var body: some View {
    let ear: CGFloat = 112
    let notch = notch ?? CGRect(x: (screenWidth - 180) / 2, y: 0, width: 180, height: 30)
    let width = notch.width + (ear + 14) * 2
    HStack(spacing: 0) {
      HStack(spacing: 7) {
        Circle()
          .fill(VortexColor.notchText)
          .frame(width: 6, height: 6)
        label
          .lineLimit(1)
      }
      .frame(width: ear, alignment: .leading)
      .padding(.leading, 14)
      Spacer(minLength: notch.width)
      Text(verbatim: "Esc")
        .foregroundStyle(VortexColor.notchText.opacity(0.55))
        .frame(width: ear, alignment: .trailing)
        .padding(.trailing, 14)
    }
    .font(.system(size: 11.5, weight: .medium))
    .foregroundStyle(VortexColor.notchText)
    .frame(width: width, height: notch.height)
    // Rounded like the ears of the closed notch.
    .background(UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14).fill(VortexColor.notch))
    .offset(x: notch.midX - width / 2, y: 0)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}
