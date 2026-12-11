import Testing
import VortexCore

@testable import FeatureTimer

@MainActor
struct TimerModuleTests {
  /// The notification when time is up.
  @Test
  func theTimerNeedsNotifications() {
    #expect(TimerModule.permissionNeeds.map(\.permission) == [.notifications])
    #expect(TimerModule.descriptor.permissionNeeds == TimerModule.permissionNeeds)
  }

  /// Home's row next to the notch takes the timer's widget.
  @Test
  func theTimerWidgetSitsInTheNotchRow() {
    let widgets = TimerModule.makeHomeWidgets()
    #expect(HomeWidget.problems(widgets, feature: TimerModule.id).isEmpty)
    #expect(widgets.map(\.id) == ["timer.timer"])
    #expect(widgets.first?.place == .notchRow)
  }

  /// Home's editor shows the widget's sample, a run with 18:42 left of 25 minutes, drawn from its own numbers: every
  /// client fails this test when it is called, and the sample calls none.
  @Test
  func theWidgetsSampleDrawsFromItsOwnNumbers() throws {
    let widget = try #require(TimerModule.makeHomeWidgets().first)
    #expect(widget.sampleProblems().isEmpty)
  }
}
