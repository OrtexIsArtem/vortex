import CoreGraphics
import Foundation
import Testing

@testable import FeatureHome

/// A press outside the editor, event by event: a click, a hold, a move that makes it neither, and a control that keeps
/// its own click.
struct PressRecognizerTests {
  let start = CGPoint(x: 100, y: 100)
  let down = Date(timeIntervalSinceReferenceDate: 1_000)

  func after(_ seconds: TimeInterval) -> Date {
    down.addingTimeInterval(seconds)
  }

  /// Let go before 0.5 s, within 6 pt, it is a click; the hold's moment then finds it over.
  @Test
  func aPressLetGoBeforeHalfASecondIsAClick() {
    var press = PressRecognizer()
    press.began(at: start, time: down)
    #expect(press.moved(to: CGPoint(x: 104, y: 103), time: after(0.1)) == nil)
    #expect(press.ended(time: after(0.3)) == .click)
    #expect(press.held() == nil)
  }

  /// Still down at 0.5 s, it is a hold, at that moment; letting go then tells nothing more.
  @Test
  func aPressDownForHalfASecondIsAHold() {
    var press = PressRecognizer()
    press.began(at: start, time: down)
    #expect(press.moved(to: CGPoint(x: 103, y: 100), time: after(0.2)) == nil)
    #expect(press.held() == .hold)
    #expect(press.moved(to: CGPoint(x: 160, y: 100), time: after(0.7)) == nil)
    #expect(press.ended(time: after(0.9)) == nil)
  }

  /// Moved 6 pt or more before 0.5 s, it is neither: no hold at 0.5 s, no click as it is let go, even back where it
  /// started.
  @Test
  func aPressThatMoves6PtFirstIsNeither() {
    var press = PressRecognizer()
    press.began(at: start, time: down)
    #expect(press.moved(to: CGPoint(x: 106, y: 100), time: after(0.1)) == nil)
    #expect(press.moved(to: start, time: after(0.2)) == nil)
    #expect(press.held() == nil)
    #expect(press.ended(time: after(0.3)) == nil)
  }

  /// A press a control under it takes, a button or a row, is the control's: neither a click nor a hold.
  @Test
  func aControlKeepsItsOwnClick() {
    var press = PressRecognizer()
    press.began(at: start, time: down, isOnControl: true)
    #expect(press.ended(time: after(0.1)) == nil)
    press.began(at: start, time: down, isOnControl: true)
    #expect(press.held() == nil)
    #expect(press.ended(time: after(0.8)) == nil)
  }

  /// No dead zone: let go just before 0.5 s it is a click, at 0.5 s a hold, though the hold's moment went by untold,
  /// as on a busy main thread; so is a move that comes after it.
  @Test
  func halfASecondDividesAClickFromAHold() {
    var press = PressRecognizer()
    press.began(at: start, time: down)
    #expect(press.ended(time: after(0.499)) == .click)
    press.began(at: start, time: down)
    #expect(press.ended(time: after(0.5)) == .hold)
    press.began(at: start, time: down)
    #expect(press.moved(to: CGPoint(x: 140, y: 100), time: after(0.6)) == .hold)
    #expect(press.ended(time: after(0.7)) == nil)
  }

  /// Each press starts over: one a control took, or one that moved away, leaves the next one a click.
  @Test
  func theNextPressStartsOver() {
    var press = PressRecognizer()
    press.began(at: start, time: down)
    _ = press.moved(to: CGPoint(x: 120, y: 100), time: after(0.1))
    press.began(at: start, time: after(1))
    #expect(press.ended(time: after(1.2)) == .click)
  }
}
