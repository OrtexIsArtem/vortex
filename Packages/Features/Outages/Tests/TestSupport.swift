import ComposableArchitecture
import Foundation
import VortexCore
import VortexPlatform

@testable import FeatureOutages

/// The feature's Fixtures folder, next to Sources and Tests: real answers its README says where and when were recorded.
private let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
  .appending(path: "Fixtures")

/// A recorded answer, read by its file name.
func fixture(_ name: String) throws -> Data {
  try Data(contentsOf: fixtures.appending(path: name))
}

/// 2 December 2026, 12:20 in Kyiv: when the fixtures were recorded.
let recorded = KyivDay(year: 2026, month: 12, day: 2)!.time(12 * 60 + 20)!

/// The feature's store on everything a test stands in for: the clock, the internet (answers by how a URL starts), the
/// files, notifications, the permission page and the Mac's sleep.
@MainActor
final class Harness {
  let clock = TestClock()
  let now = LockIsolated(recorded)
  /// Every request, in order.
  let requests = LockIsolated<[InternetRequest]>([])
  /// The answer to a URL that starts so; one with none fails as offline.
  let answers = LockIsolated<[String: InternetResponse]>([:])
  let files = LockIsolated<[URL: Data]>([:])
  /// "id: title, body" of each notification posted.
  let posted = LockIsolated<[String]>([])
  let opened = LockIsolated<[URL]>([])
  let permissionPages = LockIsolated<[Permission]>([])
  let power = AsyncStream.makeStream(of: PowerEvent.self)
  let store: TestStoreOf<OutagesFeature>

  /// `random` is every number the random generator gives: by default the middle one, so a poll's random minute either
  /// way is none; 1 is a minute early, `.max` a minute late.
  init(
    region: String = "poltava", queue: String? = "5.1", timeZone: TimeZone = Kyiv.timeZone, schedule: OutageSchedule? = nil,
    random: UInt64 = 1 << 63
  ) {
    var state = OutagesFeature.State()
    let chosen = Region.all.first { $0.id == region }
    state.$settings.withLock {
      $0.region = region
      $0.operatorID = chosen?.operators.first?.id
      $0.queue = queue
    }
    state.schedule = schedule
    store = TestStore(initialState: state) {
      OutagesFeature()
    } withDependencies: { [clock, now, requests, answers, files, posted, opened, permissionPages, power] in
      $0.continuousClock = clock
      $0.date = DateGenerator { now.value }
      $0.timeZone = timeZone
      $0.withRandomNumberGenerator = WithRandomNumberGenerator(FixedGenerator(value: random))
      $0.internetClient.get = { feature, request in
        requests.withValue { $0.append(request) }
        let url = request.url.absoluteString
        guard feature == OutagesFeature.id,
              let start = answers.value.keys.filter({ url.hasPrefix($0) }).max(by: { $0.count < $1.count })
        else { throw URLError(.notConnectedToInternet) }
        return answers.value[start]!
      }
      $0.fileClient.read = { url in
        guard let data = files.value[url] else { throw CocoaError(.fileReadNoSuchFile) }
        return data
      }
      $0.fileClient.write = { data, url in files.withValue { $0[url] = data } }
      $0.fileClient.remove = { url in files.withValue { $0[url] = nil } }
      $0.fileClient.open = { url in opened.withValue { $0.append(url) } }
      $0.notificationClient.post = { id, title, body, _ in posted.withValue { $0.append("\(id): \(title), \(body)") } }
      $0.permissionPage.open = { permission in permissionPages.withValue { $0.append(permission) } }
      $0.permissionsClient.refresh = {}
      $0.systemClient.powerEvents = { power.stream }
    }
    store.exhaustivity = .off
    // A limit that only stops a hang: a run of every suite at once keeps the threads busy for seconds.
    store.timeout = .seconds(60)
  }

  /// Answers requests whose URL starts with `start`.
  func answer(_ start: String, _ status: Int = 200, headers: [String: String] = [:], body: Data = Data()) {
    answers.withValue { $0[start] = InternetResponse(status: status, headers: headers, body: body) }
  }

  /// Answers with a recorded fixture.
  func answer(_ start: String, fixture name: String, headers: [String: String] = [:]) throws {
    answer(start, headers: headers, body: try fixture(name))
  }

  /// Poltavaoblenergo's two pages, as recorded.
  func answerPOE() throws {
    try answer(poe + "dynamicgpv-info.php", fixture: "poe-dynamicgpv-info.html")
    try answer(poe + "dynamic-unloading-info.php", fixture: "poe-dynamic-unloading-info.json")
  }

  func stopAnswering() {
    answers.setValue([:])
  }

  /// Starts the feature and waits for its first round to end.
  func start() async {
    await store.send(.start)
    await store.receive(\.lastGoodLoaded)
    await store.receive(\.roundEnded)
  }

  /// Moves the date the feature reads and the clock its effects sleep on, a minute at a time, as the clock would.
  func pass(minutes: Int) async {
    for _ in 0..<minutes {
      await pass(seconds: 60)
    }
  }

  func pass(seconds: Int) async {
    now.withValue { $0 += TimeInterval(seconds) }
    await clock.advance(by: .seconds(seconds))
  }

  /// The state as the actions the effects sent so far left it: a test store shows them only once they are received.
  func settle() async {
    await store.skipReceivedActions(strict: false)
  }

  /// Requests made to URLs that start so.
  func requests(to start: String) -> [InternetRequest] {
    requests.value.filter { $0.url.absoluteString.hasPrefix(start) }
  }
}

/// A generator whose every number is the same.
struct FixedGenerator: RandomNumberGenerator {
  let value: UInt64

  mutating func next() -> UInt64 { value }
}

let poe = "https://www.poe.pl.ua/customs/"
let svitlobot = "https://raw.githubusercontent.com/Svitlobot-official/timetables/main/"
