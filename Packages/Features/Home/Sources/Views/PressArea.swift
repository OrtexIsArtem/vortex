import AppKit
import SwiftUI

extension View {
  /// Outside the editor, a press on this view's own spots: a click (`click`, nothing without one) or a hold of 0.5 s
  /// (`hold`), as `PressRecognizer` tells them. A control inside keeps its press: a SwiftUI button by itself, as this
  /// gesture comes after the gestures of the views inside; one made in AppKit, as Clipboard's rows, Shelf's tiles and
  /// the Timer's drum are, by what AppKit hits under the pointer.
  func press(isEnabled: Bool, click: (@MainActor () -> Void)?, hold: @escaping @MainActor () -> Void) -> some View {
    modifier(PressArea(isEnabled: isEnabled, click: click, hold: hold))
  }
}

private struct PressArea: ViewModifier {
  let isEnabled: Bool
  let click: (@MainActor () -> Void)?
  let hold: @MainActor () -> Void
  @State private var recognizer = PressRecognizer()
  /// When the press the recognizer follows went down.
  @State private var followed: Date?
  @State private var anchor = PressAnchor()
  /// When the press under way went down: nil between presses, however one ends, the hold's wait with it.
  @GestureState private var pressedAt: Date?

  func body(content: Content) -> some View {
    content
      .background(AnchorView(anchor: anchor).allowsHitTesting(false).accessibilityHidden(true))
      .gesture(
        DragGesture(minimumDistance: 0)
          .updating($pressedAt) { value, state, _ in state = state ?? value.time }
          .onChanged { value in
            guard followed == pressedAt else {
              // A new press: it went down where AppKit hits SwiftUI's view, or on a control made in AppKit. A click with
              // Control held opens a menu instead.
              followed = pressedAt
              let isOnControl = !anchor.isOwnSpot(value.startLocation) || NSEvent.modifierFlags.contains(.control)
              recognizer.began(at: value.startLocation, time: value.time, isOnControl: isOnControl)
              return
            }
            tell(recognizer.moved(to: value.location, time: value.time))
          }
          .onEnded { value in
            followed = nil
            tell(recognizer.ended(time: value.time))
          },
        including: isEnabled ? .all : .subviews
      )
      .task(id: pressedAt) {
        guard pressedAt != nil else { return }
        try? await Task.sleep(for: .seconds(PressRecognizer.holdTime))
        guard !Task.isCancelled else { return }
        tell(recognizer.held())
      }
  }

  private func tell(_ outcome: PressRecognizer.Outcome?) {
    switch outcome {
    case .click?: click?()
    case .hold?: hold()
    case nil: break
    }
  }
}

/// The AppKit view behind a press's view: what AppKit hits under the pointer there.
@MainActor
private final class PressAnchor {
  weak var view: NSView?

  /// AppKit hits the hosting view the press's view sits in, of whatever class, as the main window's takes the first
  /// click (the shell's FirstClickHostingView), or another view of SwiftUI's own, at `point`, from the top left of the
  /// press's view: the spot is the view's own, or a SwiftUI control's, which keeps its press by itself. Any other view
  /// there is a control made in AppKit.
  func isOwnSpot(_ point: CGPoint) -> Bool {
    guard let view, let content = view.window?.contentView else { return true }
    let location = view.convert(point, to: nil)
    guard let hit = content.hitTest(content.superview?.convert(location, from: nil) ?? location) else { return false }
    return view.isDescendant(of: hit) || Bundle(for: type(of: hit)).bundleIdentifier?.hasPrefix("com.apple.SwiftUI") == true
  }
}

private struct AnchorView: NSViewRepresentable {
  let anchor: PressAnchor

  func makeNSView(context: Context) -> NSView {
    let view = Anchor()
    anchor.view = view
    return view
  }

  func updateNSView(_ view: NSView, context: Context) {
    anchor.view = view
  }

  /// Flipped, as SwiftUI's points go down from the top; never hit itself.
  final class Anchor: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
}
