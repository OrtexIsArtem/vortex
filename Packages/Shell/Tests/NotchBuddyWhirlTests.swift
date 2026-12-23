import SwiftUI
import Testing

@testable import VortexShell

/// The whirl's pictures are for the eye; here is only what all of its movements have in common.
@MainActor
struct NotchBuddyWhirlTests {
  typealias Cue = NotchBuddyView.Cue

  static let cues = [
    Cue(), Cue(mood: .asleep), Cue(mood: .worried), Cue(isGlad: true, ground: 1), Cue(ground: 1), Cue(stirs: 1), Cue(stirs: 3),
    Cue(isOut: false), Cue(isGlad: true, isOut: false),
  ]

  /// 21 pt high, on a display with two pixels to a point.
  func picture(_ frame: WhirlFrame) -> Path {
    WhirlDrawing(frame: frame, gaze: .zero, pixel: 0.5).path(in: CGRect(x: 0, y: 0, width: 21, height: 21))
  }

  /// Once a movement is over, it is the still picture of its mood, or out of sight behind its edge.
  @Test(arguments: [true, false])
  func everyMovementEndsInAStillPicture(climbs: Bool) {
    #expect(picture(.hidden).isEmpty)
    for old in Self.cues {
      for new in Self.cues {
        guard let frames = WhirlFrame.movement(from: old, to: new, climbs: climbs) else { continue }
        let film = WhirlFilm(from: .hidden, frames)
        #expect(picture(film.frame(at: film.length)) == picture(new.isOut ? .still(new) : .hidden), "\(old) to \(new)")
      }
    }
  }

  /// Between the button and the arrows there is room for its jumps, and nothing of it hangs below its edge.
  @Test
  func thereIsRoomForItsMovements() {
    for new in Self.cues where new.isOut {
      for frame in WhirlFrame.movement(from: Cue(mood: .asleep, ground: 2, stirs: 2), to: new, climbs: true) ?? [] {
        let bounds = picture(frame).boundingRect
        #expect(bounds.isNull || bounds.minY >= 21 - 37 && bounds.maxY <= 21)
      }
    }
  }
}
