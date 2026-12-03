import ComposableArchitecture
import Foundation
import VortexCore
import VortexPlatform

@testable import FeatureAirAlerts

/// The feature on a test clock: the sources' answers, the keychain and the Mac's sleep scripted, and what the feature
/// asked and posted recorded. Time starts at 10:16 UTC on 2 December 2026, a minute after `Fixture.siren`'s capture.
@MainActor
final class Harness {
  let clock = TestClock()
  nonisolated static let start = Fixture.date("2026-12-02T10:16:00Z")
  /// What each path answers, in turn; the last answer stays once the others are used. A path with none never answers,
  /// as a server that's down: `.failed`, a timeout. `.offline` is the Mac without a connection.
  private let answers = LockIsolated<[String: [Outcome]]>([:])
  /// Every request, with the second it was sent at.
  let requests = LockIsolated<[(request: InternetRequest, at: Double)]>([])
  /// What the keychain gives for the token.
  let token = LockIsolated<Result<String?, KeychainError>>(.success(nil))
  let tokenReads = LockIsolated(0)
  /// "id title · body".
  let posted = LockIsolated<[String]>([])
  let pages = LockIsolated<[Permission]>([])
  let written = LockIsolated<[URL]>([])
  /// How long reading the saved region list takes, on the test clock: a relaunch reads the tree and the map again, and
  /// siren.pp.ua could answer first.
  var readTakes = Duration.zero
  private let powerEvents = LockIsolated<AsyncStream<PowerEvent>.Continuation?>(nil)
  /// The store `pass` brings up to date.
  private var store: TestStoreOf<AirAlertsFeature>?

  /// The store, with Poltava's hromada chosen, the bundled tree and map read, and the tab on screen, so the sources are
  /// asked.
  func makeStore(_ edit: (inout AirAlertsFeature.State) -> Void = { _ in }) -> TestStoreOf<AirAlertsFeature> {
    var state = AirAlertsFeature.State()
    state.regions = Fixture.regions
    state.map = Fixture.map
    state.viewsOnScreen = 1
    state.$settings.withLock { $0.hromada = "1060" }
    edit(&state)
    let store = TestStore(initialState: state) {
      AirAlertsFeature()
    } withDependencies: { [self] in
      $0.continuousClock = clock
      $0.elapsedTime = { [clock] in Self.elapsed(clock) }
      $0.date = DateGenerator { [clock] in Self.start.addingTimeInterval(Self.seconds(Self.elapsed(clock))) }
      $0.withRandomNumberGenerator = WithRandomNumberGenerator(Halfway())
      $0.internetClient.get = { [clock, answers, requests] _, request in
        requests.withValue { $0.append((request, Self.seconds(Self.elapsed(clock)))) }
        let outcome = answers.withValue { answers -> Outcome in
          guard var queue = answers[request.url.path()], let first = queue.first else { return .failed }
          if queue.count > 1 {
            queue.removeFirst()
            answers[request.url.path()] = queue
          }
          return first
        }
        switch outcome {
        case let .answer(response): return response
        case let .refused(refusal): throw refusal
        case .offline: throw URLError(.notConnectedToInternet)
        case .failed: throw URLError(.timedOut)
        }
      }
      $0.keychainClient.read = { [token, tokenReads] _, _ in
        tokenReads.withValue { $0 += 1 }
        return try token.value.get()
      }
      $0.keychainClient.save = { [token] _, _, value, _ in token.setValue(.success(value)) }
      $0.keychainClient.delete = { [token] _, _ in token.setValue(.success(nil)) }
      $0.notificationClient.post = { [posted] id, title, body, _ in posted.withValue { $0.append("\(id) \(title) · \(body)") } }
      $0.permissionPage.open = { [pages] permission in pages.withValue { $0.append(permission) } }
      $0.permissionsClient.refresh = {}
      $0.systemClient.powerEvents = { [powerEvents] in
        let (stream, continuation) = AsyncStream.makeStream(of: PowerEvent.self)
        powerEvents.setValue(continuation)
        return stream
      }
      $0.fileClient.read = { [clock, readTakes] _ in
        // A test clock's sleep of no time waits for the clock to move.
        if readTakes > .zero { try await clock.sleep(for: readTakes) }
        throw CocoaError(.fileNoSuchFile)
      }
      $0.fileClient.write = { [written] _, url in written.withValue { $0.append(url) } }
    }
    store.exhaustivity = .off
    self.store = store
    return store
  }

  /// Adds answers for a path, after those it has.
  func answer(_ path: String, _ outcomes: Outcome...) {
    answers.withValue { $0[path, default: []] += outcomes }
  }

  func power(_ event: PowerEvent) {
    powerEvents.value?.yield(event)
  }

  /// The seconds the requests to a path went at.
  func times(_ path: String) -> [Double] {
    requests.value.filter { $0.request.url.path() == path }.map(\.at)
  }

  func requests(to path: String) -> [InternetRequest] {
    requests.value.filter { $0.request.url.path() == path }.map(\.request)
  }

  /// Moves the clock a second at a time, so each request's answer comes and its next one waits before the clock goes on,
  /// then brings the store's state up to what the effects sent meanwhile: a test store shows only asserted actions.
  func pass(_ seconds: Int) async {
    for _ in 0..<seconds {
      await clock.advance(by: .seconds(1))
    }
    await store?.skipReceivedActions(strict: false)
  }

  static let alerts = "/api/v3/alerts"
  static let regions = "/api/v3/regions"
  static let fallback = "/v1/alerts/active.json"
  static let tokenCheck = "/v1/iot/active_air_raid_alerts_by_oblast.json"

  /// siren.pp.ua's full answer, with its ETag and its snapshot's age.
  static func siren(_ body: Data, etag: String = "\"a\"", age: Double = 1) -> Outcome {
    .answer(InternetResponse(status: 200, headers: ["ETag": etag, "X-Snapshot-Age": "\(age)"], body: body))
  }

  static func notModified(age: Double = 1) -> Outcome {
    .answer(InternetResponse(status: 304, headers: ["X-Snapshot-Age": "\(age)"]))
  }

  /// The morning's alerts: a yellow one over Poltava raion, so over Poltava's hromada.
  static let morning = try! Fixture.data("siren-alerts-1.json")
  /// No alert anywhere.
  static let calm = Data("[]".utf8)

  nonisolated static func elapsed(_ clock: TestClock<Duration>) -> Duration {
    TestClock<Duration>.Instant().duration(to: clock.now)
  }

  nonisolated static func seconds(_ duration: Duration) -> Double {
    Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
  }
}

/// Always the middle: the jitter is a second, so siren.pp.ua is asked every 11 s.
private struct Halfway: RandomNumberGenerator, Sendable {
  mutating func next() -> UInt64 { .max / 2 }
}
