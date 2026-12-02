import ComposableArchitecture
import Foundation
import VortexCore
import VortexPlatform

/// Power outage schedules for Ukraine: the person picks their region, its operator and their queue, and sees today's
/// and tomorrow's schedule half-hour by half-hour, with the time to the next change.
@Reducer
public struct OutagesFeature: Sendable {
  public static let id: FeatureID = "outages"

  @ObservableState
  public struct State: Equatable {
    @Shared(.outagesSettings) var settings
    /// The chosen queue's schedule, once a source has given it.
    var schedule: OutageSchedule?
    /// The day the tab shows.
    var shownDay = ShownDay.today
    /// The time the views read.
    var now = Date.distantPast

    public init() {}

    var region: Region? {
      Region.all.first { $0.id == settings.region }
    }

    var chosenOperator: Operator? {
      region?.operators.first { $0.id == settings.operatorID }
    }

    /// The saved queue, while its operator has it.
    var queue: String? {
      guard let queue = settings.queue, chosenOperator?.queues.queues.contains(queue) == true else { return nil }
      return queue
    }

    /// A saved queue its operator no longer has, as after Kyiv's and Dnipro's renumberings: the person picks another.
    var goneQueue: String? {
      guard let queue = settings.queue, let chosenOperator, !chosenOperator.queues.queues.contains(queue) else { return nil }
      return queue
    }
  }

  public enum ShownDay: CaseIterable, Sendable {
    case today
    case tomorrow
  }

  public enum Action: Equatable, Sendable {
    case regionChosen(String)
    case operatorChosen(String)
    case queueChosen(String)
    case dayChosen(ShownDay)
    /// "Find your queue": the operator's own page, in the browser.
    case queueLookupTapped
  }

  @Dependency(\.fileClient) var files

  public init() {}

  public var body: some ReducerOf<Self> {
    Reduce { state, action in
      switch action {
      case let .regionChosen(id):
        guard id != state.settings.region, let region = Region.all.first(where: { $0.id == id }) else { return .none }
        // The first operator, as most regions have only one; the queue is the person's to pick.
        state.$settings.withLock {
          $0.region = id
          $0.operatorID = region.operators.first?.id
          $0.queue = nil
        }
        state.schedule = nil
        return .none

      case let .operatorChosen(id):
        guard id != state.settings.operatorID, state.region?.operators.contains(where: { $0.id == id }) == true else {
          return .none
        }
        state.$settings.withLock {
          $0.operatorID = id
          $0.queue = nil
        }
        state.schedule = nil
        return .none

      case let .queueChosen(queue):
        guard queue != state.settings.queue, state.chosenOperator?.queues.queues.contains(queue) == true else { return .none }
        state.$settings.withLock { $0.queue = queue }
        state.schedule = nil
        return .none

      case let .dayChosen(day):
        state.shownDay = day
        return .none

      case .queueLookupTapped:
        guard let page = state.chosenOperator?.queueLookup else { return .none }
        return .run { _ in await files.open(page) }
      }
    }
  }
}
