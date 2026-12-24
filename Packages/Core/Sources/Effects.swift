import Combine
import ComposableArchitecture

extension Effect {
  /// A `run` in place of the last one under `id`, also for actions one right after the other. One that is `cancellable`
  /// takes its id only as its task begins, so the older of two may begin last and cancel the newer; a publisher takes it
  /// as the store gets it.
  public static func replacing(
    _ id: some Hashable & Sendable, _ operation: @escaping @Sendable (_ send: Send<Action>) async throws -> Void
  ) -> Self {
    withEscapedDependencies { escaped in
      Self.publisher {
        Deferred {
          let actions = UncheckedSendable(PassthroughSubject<Action, Never>())
          let task = Task { @MainActor in
            await escaped.yield {
              do { try await operation(Send { actions.value.send($0) }) } catch is CancellationError {} catch { reportIssue(error) }
            }
            actions.value.send(completion: .finished)
          }
          return actions.value.handleEvents(receiveCancel: task.cancel)
        }
      }
    }
    .cancellable(id: id, cancelInFlight: true)
  }
}
