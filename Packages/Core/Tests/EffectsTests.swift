import ComposableArchitecture
import Foundation
import Testing

@testable import VortexCore

/// Every number waits in place of the last one, until it is told to stop.
private struct Waiting: Reducer {
  @ObservableState
  struct State: Equatable {
    var begun: [Int] = []
  }

  enum Action {
    case wait(Int)
    case begun(Int)
    case stop
  }

  let ended: LockIsolated<[Int]>

  var body: some Reducer<State, Action> {
    Reduce { state, action in
      switch action {
      case let .wait(number):
        return .replacing("wait") { send in
          defer { ended.withValue { $0.append(number) } }
          await send(.begun(number))
          try await Task.never()
        }
      case let .begun(number):
        state.begun.append(number)
        return .none
      case .stop:
        return .cancel(id: "wait")
      }
    }
  }
}

/// Says which language it was given, and fails.
private struct Telling: Reducer {
  struct State: Equatable {
    var told: String?
  }

  enum Action {
    case tell
    case told(String)
  }

  struct Failure: Error {}

  @Dependency(\.locale) var locale

  var body: some Reducer<State, Action> {
    Reduce { state, action in
      switch action {
      case .tell:
        return .replacing("tell") { send in
          await send(.told(locale.identifier))
          throw Failure()
        }
      case let .told(text):
        state.told = text
        return .none
      }
    }
  }
}

@MainActor
struct EffectsTests {
  private let ended = LockIsolated<[Int]>([])

  /// Whichever task begins first: a `run` that is `cancellable` takes its id only then. Nothing comes of the others.
  @Test(.timeLimit(.minutes(1)))
  func ofManyRightAfterOneAnotherTheLastGoesOn() async throws {
    let store = Store(initialState: Waiting.State()) { Waiting(ended: ended) }
    let lasts = Array(stride(from: 20, through: 1000, by: 20))
    for last in lasts {
      for number in last - 19...last { store.send(.wait(number)) }
      await wait { ended.value.count >= last - 1 }
      try #require(!ended.value.contains(last))
      await wait { store.begun.last == last }
    }
    #expect(store.begun == lasts)
    store.send(.stop)
    await wait { ended.value.count == 1000 }
    #expect(ended.value.last == 1000)
  }

  /// As any other effect it is given what its reducer was, and doesn't pass over an error in silence.
  @Test
  func itHasItsReducersDependenciesAndReportsItsErrors() async {
    let store = Store(initialState: Telling.State()) { Telling().dependency(\.locale, Locale(identifier: "uk_UA")) }
    await withKnownIssue {
      await store.send(.tell).finish()
    } matching: {
      $0.comments.contains { $0.rawValue.contains("Failure") } || "\($0)".contains("Failure")
    }
    #expect(store.withState(\.told) == "uk_UA")
  }

  /// A test past its time limit is cancelled, and nothing else would end the wait.
  private func wait(until condition: () -> Bool) async {
    while !condition(), !Task.isCancelled { await Task.yield() }
  }
}
