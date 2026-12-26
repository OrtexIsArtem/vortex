import ComposableArchitecture
import SwiftUI
import VortexPlatform

/// The frozen screen of a capture: the user drags a frame over it, and once they let go the frame stays while its
/// text is read. Always dark: it lies over a dimmed screen.
struct FramingView: View {
  let store: StoreOf<ScreenTextFeature>

  var body: some View {
    if let capture = store.capture {
      let image = capture.screenshot.image
      ZStack(alignment: .topLeading) {
        Image(decorative: image.cgImage, scale: image.scale)
          .resizable()
          .frame(width: image.size.width, height: image.size.height)
        ScreenFraming(
          capture.screenshot,
          frame: capture.frame,
          hint: store.phase.isReading ? Text("Reading the text…", bundle: .module) : Text("Frame the text", bundle: .module),
          escape: Text("Esc to cancel", bundle: .module),
          onChange: { store.send(.frameChanged($0)) },
          onEnd: { store.send(.frameEnded($0)) }
        )
        // Which feature froze the screen: Tasks' says "Freeze frame".
        NotchPill(notch: capture.screenshot.notch, screenWidth: image.size.width, label: Text(ScreenTextModule.title))
      }
      .frame(width: image.size.width, height: image.size.height, alignment: .topLeading)
      .environment(\.colorScheme, .dark)
      .ignoresSafeArea()
    }
  }
}
