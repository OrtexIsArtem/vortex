import ComposableArchitecture
import Foundation
import Testing
import VortexCore
import VortexPlatform

@testable import FeatureAirAlerts

/// Spec B's fallback: alerts.in.ua with the person's own token, read once per start, only while siren.pp.ua is stale,
/// and hidden until it is released.
@MainActor
struct TokenTests {
  @Test
  func tokenIsReadOncePerStart() async {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), Harness.notModified())
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.tokenRead)
    await harness.pass(120)
    #expect(harness.tokenReads.value == 1)
    #expect(store.state.token == "t0k3n")

    await store.send(.stop)
    #expect(store.state.token == nil)
    await store.send(.start)
    await store.receive(\.tokenRead)
    #expect(harness.tokenReads.value == 2)
    await store.send(.stop)
  }

  @Test
  func refusedTokenShowsTryAgainAndPollsThePrimaryOnly() async {
    let harness = Harness()
    harness.token.setValue(.failure(KeychainError(status: errSecAuthFailed)))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.tokenUnreadable)
    #expect(store.state.tokenProblem == .unreadable)

    // siren.pp.ua is offline for two minutes: with no token to hand, alerts.in.ua is never asked.
    await harness.pass(120)
    #expect(harness.requests(to: Harness.fallback).isEmpty)
    #expect(harness.times(Harness.alerts).count > 1)

    // "Try again" reads the keychain once more.
    harness.token.setValue(.success("t0k3n"))
    await store.send(.tryTokenAgainTapped)
    await store.receive(\.tokenRead)
    #expect(store.state.token == "t0k3n")
    #expect(store.state.tokenProblem == nil)
    #expect(harness.tokenReads.value == 2)
    await store.send(.stop)
  }

  /// A token saved in the settings is checked at once; removed, it leaves the keychain and alerts.in.ua at once, and
  /// siren.pp.ua serves alone.
  @Test
  func aSavedTokenIsCheckedAtOnceAndARemovedOneHandsBack() async throws {
    let harness = Harness()
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .failed)
    harness.answer(Harness.tokenCheck, .answer(InternetResponse(status: 200, body: Data("NNNN".utf8))))
    harness.answer(Harness.fallback, .answer(InternetResponse(status: 200, body: try Fixture.data("alerts-in-ua-active.json"))))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await store.send(.tokenSaveTapped(" t0k3n\n"))
    await store.receive(\.tokenSaved)
    #expect((try? harness.token.value.get()) == "t0k3n")
    #expect(harness.times(Harness.tokenCheck) == [0])

    // siren.pp.ua is stale 30 s on: alerts.in.ua stands in, until the token is removed.
    await harness.pass(31)
    #expect(store.state.source == .fallback)
    await store.send(.tokenRemoveTapped)
    #expect(store.state.source == .primary)
    await harness.pass(60)
    #expect((try? harness.token.value.get()) == .some(nil))
    #expect(harness.requests(to: Harness.fallback).count == 1)
    await store.send(.stop)
  }

  @Test
  func fallbackPollsEvery20sWithIfModifiedSinceAndTheToken() async {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), .failed)
    let modified = "Wed, 02 Dec 2026 10:16:30 GMT"
    let active = try! Fixture.data("alerts-in-ua-active.json")
    harness.answer(
      Harness.fallback,
      .answer(InternetResponse(status: 200, headers: ["Last-Modified": modified], body: active)),
      .answer(InternetResponse(status: 304))
    )
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    #expect(store.state.source == .primary)

    // 30 s without a good answer from siren.pp.ua: alerts.in.ua stands in, every 20 s.
    await harness.pass(30)
    #expect(harness.requests(to: Harness.fallback).isEmpty)
    await harness.pass(1)
    #expect(store.state.source == .fallback)
    #expect(store.state.snapshot == (try? Snapshot(alertsInUA: active)))
    #expect(store.state.reading == .live)
    await harness.pass(20)

    let requests = harness.requests(to: Harness.fallback)
    let times = harness.times(Harness.fallback)
    #expect(times.count == 2 && abs(times[1] - times[0] - 20) < 0.001)
    #expect(requests.allSatisfy { $0.headers["Authorization"] == "Bearer t0k3n" })
    #expect(requests.map { $0.headers["If-Modified-Since"] } == [nil, modified])
    // siren.pp.ua is still asked, to come back once it answers again.
    #expect(harness.times(Harness.alerts).count > 2)
    await store.send(.stop)
  }

  /// alerts.in.ua stands in 30 s after siren.pp.ua's last good answer, even while siren.pp.ua's requests take 10 s to fail.
  @Test
  func fallbackTakesOverOnTimeWhileRequestsTimeOut() async throws {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    harness.answer(Harness.alerts, Harness.siren(Harness.morning))
    harness.answer(Harness.fallback, .answer(InternetResponse(status: 200, body: try Fixture.data("alerts-in-ua-active.json"))))
    let store = harness.makeStore()
    let get = store.dependencies.internetClient.get
    let (alerts, asked) = (Harness.alerts, LockIsolated(0))
    store.dependencies.internetClient.get = { [clock = harness.clock] feature, request in
      if request.url.path() == alerts, asked.withValue({ $0 += 1; return $0 }) > 1 {
        try await clock.sleep(for: .seconds(10))
        throw URLError(.timedOut)
      }
      return try await get(feature, request)
    }
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(31)
    let first = try #require(harness.times(Harness.fallback).first)
    #expect(first > 30 && first < 30.1)
    await store.send(.stop)
  }

  /// alerts.in.ua refuses the token, with a 401 or a 403: it is sent no more, neither checked nor used to stand in, until
  /// another is saved or the next start.
  @Test
  func aRefusedTokenIsSentNoMore() async {
    // The check while siren.pp.ua serves, at 15 min, is refused: none follows.
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    harness.answer(Harness.alerts, Harness.siren(Harness.morning), Harness.notModified())
    harness.answer(Harness.tokenCheck, .answer(InternetResponse(status: 401)))
    let store = harness.makeStore()
    await store.send(.start)
    await store.receive(\.primaryAnswered)
    await harness.pass(31 * 60)
    #expect(store.state.tokenProblem == .refused)
    #expect(harness.times(Harness.tokenCheck).count == 1)
    await store.send(.stop)

    // alerts.in.ua, standing in, answers 403: siren.pp.ua is back on its own, and alerts.in.ua isn't asked again.
    let standIn = Harness()
    standIn.token.setValue(.success("t0k3n"))
    standIn.answer(Harness.fallback, .answer(InternetResponse(status: 403)))
    let next = standIn.makeStore()
    await next.send(.start)
    await standIn.pass(31)
    #expect(next.state.tokenProblem == .refused)
    #expect(next.state.source == .primary)
    await standIn.pass(31 * 60)
    #expect(standIn.requests(to: Harness.fallback).count == 1)
    #expect(standIn.requests(to: Harness.tokenCheck).isEmpty)
    await next.send(.stop)
  }

  /// A 429 from alerts.in.ua waits for its Retry-After, or 10 minutes without one.
  @Test
  func aFallback429WaitsForRetryAfterOr10Minutes() async {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    harness.answer(Harness.fallback, .answer(InternetResponse(status: 429)))
    let store = harness.makeStore()
    await store.send(.start)
    await harness.pass(31 + 600)
    let times = harness.times(Harness.fallback)
    #expect(times.count == 2 && abs(times[1] - times[0] - 600) < 0.01)
    await store.send(.stop)
  }

  @Test
  func primaryReturnsAfterThreeGoodAnswers() async {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    let active = try! Fixture.data("alerts-in-ua-active.json")
    harness.answer(Harness.fallback, .answer(InternetResponse(status: 200, body: active)))
    let store = harness.makeStore()
    // siren.pp.ua offline from the start: 30 s on, alerts.in.ua stands in.
    await store.send(.start)
    await harness.pass(31)
    #expect(store.state.source == .fallback)

    // siren.pp.ua answers again at its next try, at 60 s, then every 11 s: the third good answer, at 82 s, brings it back.
    harness.answer(Harness.alerts, Harness.siren(Harness.morning))
    await harness.pass(39)
    #expect(store.state.source == .fallback)
    await harness.pass(13)
    #expect(store.state.source == .primary)
    #expect(store.state.snapshot == Fixture.siren)
    await store.send(.stop)
  }

  /// alerts.in.ua lists cities of its own beside their hromadas' alerts, ids the official tree doesn't know (5000 + the
  /// hromada's): in the live pair 5564 and 5351, air alerts, and 5349, artillery. They are left out: never shown, never
  /// counted.
  @Test
  func alertsInUAsOwnCitiesAreLeftOut() async throws {
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    let live = try Fixture.data("alertsinua-20261202T231427Z.json")
    harness.answer(Harness.fallback, .answer(InternetResponse(status: 200, body: live)))
    let store = harness.makeStore()
    await store.send(.start)
    await harness.pass(31)
    #expect(store.state.source == .fallback)
    let shown = try #require(store.state.snapshot)
    #expect(shown.alerts.count == 30)
    #expect(shown.alerts.allSatisfy { Fixture.regions.regions[$0.region] != nil })
    await store.send(.stop)
  }

  /// A build that doesn't offer alerts.in.ua, as a release until it is released, hides it everywhere: no host and no word
  /// of a token in the catalog, no token read or saved, and no request there however stale siren.pp.ua is.
  @Test
  func fallbackIsHiddenUntilReleased() async {
    #expect(AirAlertsFeature.internetAccess(withFallback: false).hosts.map(\.name) == ["siren.pp.ua"])
    #expect(AirAlertsFeature.internetAccess(withFallback: true).hosts.map(\.name) == ["siren.pp.ua", "api.alerts.in.ua"])
    #expect(!AirAlertsFeature.keeps(withFallback: false).key.contains("token"))
    #expect(AirAlertsFeature.keeps(withFallback: true).key.contains("token"))
    #expect(AirAlertsFeature.eraseNote(withFallback: false) == nil)
    #expect(AirAlertsFeature.eraseNote(withFallback: true) != nil)
    // The catalog says what the build offers.
    let offers = AirAlertsFeature.offersFallback
    let descriptor = AirAlertsModule.descriptor
    #expect(descriptor.internetAccess == AirAlertsFeature.internetAccess(withFallback: offers))
    #expect(descriptor.keeps == AirAlertsFeature.keeps(withFallback: offers))
    #expect(descriptor.eraseNote == AirAlertsFeature.eraseNote(withFallback: offers))

    // Running, it reads no token, saves none, and never asks alerts.in.ua, however stale siren.pp.ua is.
    let harness = Harness()
    harness.token.setValue(.success("t0k3n"))
    let store = harness.makeStore { $0.offersFallback = false }
    await store.send(.start)
    await store.send(.tokenSaveTapped("an0th3r"))
    await harness.pass(120)
    #expect(harness.tokenReads.value == 0)
    #expect((try? harness.token.value.get()) == "t0k3n")
    #expect(harness.requests.value.allSatisfy { $0.request.url.host() == "siren.pp.ua" })
    await store.send(.stop)
  }

  @Test
  func eraseDataDeletesTheToken() async {
    let deleted = LockIsolated<[String]>([])
    await withDependencies {
      $0.keychainClient.delete = { service, account in deleted.withValue { $0.append("\(service) \(account)") } }
    } operation: {
      await AirAlertsModule.eraseData()
    }
    #expect(deleted.value == ["io.github.ortexisartem.vortex.airalerts alerts.in.ua"])
  }
}
