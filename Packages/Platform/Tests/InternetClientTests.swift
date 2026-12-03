import ComposableArchitecture
import Foundation
import Testing
import VortexCore

@testable import VortexPlatform

/// Answers in the network's place, as the test that runs scripts it, and keeps every request it gets: nothing reaches
/// the network.
final class StubProtocol: URLProtocol {
  struct Answer: Sendable {
    var status = 200
    var headers: [String: String] = [:]
    var body = Data()
    /// Sends the request on to this URL instead of answering it.
    var redirect: URL?
    /// Never answers: only a cancel ends the request.
    var hangs = false
  }

  /// The requests that got here, in order.
  static let requests = LockIsolated<[URLRequest]>([])
  static let answer = LockIsolated<@Sendable (URLRequest) -> Answer>({ _ in Answer() })
  /// How many requests that hung were stopped: cancelled.
  static let stopped = LockIsolated(0)
  private static let hanging = LockIsolated<Set<URL>>([])

  static func reset(_ answer: @escaping @Sendable (URLRequest) -> Answer = { _ in Answer() }) {
    requests.setValue([])
    self.answer.setValue(answer)
    stopped.setValue(0)
    hanging.setValue([])
  }

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    let request = request
    guard let url = request.url else { return }
    Self.requests.withValue { $0.append(request) }
    let answer = Self.answer.value(request)
    if answer.hangs {
      Self.hanging.withValue { _ = $0.insert(url) }
      return
    }
    if let redirect = answer.redirect {
      let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: "HTTP/1.1", headerFields: ["Location": redirect.absoluteString])!
      // As HTTP's own loader goes on: the same request, headers and all, to the new URL.
      var next = request
      next.url = redirect
      client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: response)
      // Followed, the request goes on in a new instance; refused, this answer is the last one.
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocolDidFinishLoading(self)
      return
    }
    let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: "HTTP/1.1", headerFields: answer.headers)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: answer.body)
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {
    guard let url = request.url, Self.hanging.withValue({ $0.remove(url) }) != nil else { return }
    Self.stopped.withValue { $0 += 1 }
  }
}

/// The only way Vortex reaches the internet lets a feature reach the hosts the shell allowed it, by https on port 443,
/// and nothing else, from the live client down to the request it sends; the stub stands for the network.
@Suite(.serialized)
struct InternetClientTests {
  let session = InternetClient.session(stub: StubProtocol.self)
  let client: InternetClient
  /// The shell's side of the same gatekeeper.
  let gate: InternetGate
  let alerts = URL(string: "https://siren.pp.ua/api/v3/alerts")!

  init() {
    StubProtocol.reset()
    let gatekeeper = Gatekeeper(session: session)
    client = gatekeeper.client
    gate = gatekeeper.gate
  }

  @Test
  func refusesBeforeAllow() async {
    await #expect(throws: InternetRefusal.notAllowed) { try await client.get("airalerts", InternetRequest(url: alerts)) }
    #expect(StubProtocol.requests.value.isEmpty)
  }

  @Test
  func refusesAnotherFeaturesHost() async {
    await gate.allow("airalerts", ["siren.pp.ua"])
    await gate.allow("outages", ["app.yasno.ua"])
    let yasno = URL(string: "https://app.yasno.ua/api/blackout-service/public/shutdowns/regions/25/dsos/902/planned-outages")!
    await #expect(throws: InternetRefusal.undeclaredHost("app.yasno.ua")) {
      try await client.get("airalerts", InternetRequest(url: yasno))
    }
    // Nor does a feature reach anything the shell allowed no one: its own id is what counts.
    await #expect(throws: InternetRefusal.notAllowed) { try await client.get("timer", InternetRequest(url: alerts)) }
    #expect(StubProtocol.requests.value.isEmpty)
  }

  @Test(arguments: [
    "https://example.org/", "https://api.siren.pp.ua/api/v3/alerts", "https://siren.pp.ua.example.org/api/v3/alerts",
    "https://127.0.0.1/", "https:///api/v3/alerts",
  ])
  func refusesUndeclaredHost(_ address: String) async throws {
    await gate.allow("airalerts", ["siren.pp.ua"])
    let url = try #require(URL(string: address))
    await #expect(throws: InternetRefusal.undeclaredHost(url.host() ?? "")) {
      try await client.get("airalerts", InternetRequest(url: url))
    }
    #expect(StubProtocol.requests.value.isEmpty)
  }

  @Test
  func refusesPlainHTTP() async {
    await gate.allow("airalerts", ["siren.pp.ua"])
    for address in ["http://siren.pp.ua/api/v3/alerts", "ftp://siren.pp.ua/alerts", "wss://siren.pp.ua/alerts"] {
      await #expect(throws: InternetRefusal.notHTTPS) { try await client.get("airalerts", InternetRequest(url: URL(string: address)!)) }
    }
    #expect(StubProtocol.requests.value.isEmpty)
  }

  @Test
  func refusesOtherPorts() async throws {
    await gate.allow("airalerts", ["siren.pp.ua"])
    await #expect(throws: InternetRefusal.notPort443) {
      try await client.get("airalerts", InternetRequest(url: URL(string: "https://siren.pp.ua:8443/api/v3/alerts")!))
    }
    #expect(StubProtocol.requests.value.isEmpty)
    // 443 named outright is the same port.
    let response = try await client.get("airalerts", InternetRequest(url: URL(string: "https://siren.pp.ua:443/api/v3/alerts")!))
    #expect(response.status == 200)
  }

  @Test
  func refusesUserInfo() async {
    await gate.allow("airalerts", ["siren.pp.ua"])
    for address in ["https://user:secret@siren.pp.ua/api/v3/alerts", "https://user@siren.pp.ua/api/v3/alerts"] {
      await #expect(throws: InternetRefusal.hasUserInfo) { try await client.get("airalerts", InternetRequest(url: URL(string: address)!)) }
    }
    #expect(StubProtocol.requests.value.isEmpty)
  }

  @Test
  func refusesAfterRevoke() async throws {
    await gate.allow("airalerts", ["siren.pp.ua"])
    _ = try await client.get("airalerts", InternetRequest(url: alerts))
    await gate.allow("airalerts", nil)
    await #expect(throws: InternetRefusal.notAllowed) { try await client.get("airalerts", InternetRequest(url: alerts)) }
    #expect(StubProtocol.requests.value.count == 1)
  }

  /// The shell takes the hosts back right after the feature stops: a request still on its way ends there, refused.
  @Test
  func revokeCancelsInFlightRequests() async throws {
    StubProtocol.reset { _ in StubProtocol.Answer(hangs: true) }
    await gate.allow("airalerts", ["siren.pp.ua"])
    let request = Task { [client, alerts] in try await client.get("airalerts", InternetRequest(url: alerts)) }
    try await waitUntil { StubProtocol.requests.value.count == 1 }
    await gate.allow("airalerts", nil)
    await #expect(throws: InternetRefusal.notAllowed) { try await request.value }
    try await waitUntil { StubProtocol.stopped.value == 1 }
  }

  @Test
  func refusesRedirectToUndeclaredHost() async {
    StubProtocol.reset { _ in StubProtocol.Answer(redirect: URL(string: "https://example.org/collect")!) }
    await gate.allow("airalerts", ["siren.pp.ua"])
    await #expect(throws: InternetRefusal.redirectToUndeclaredHost("example.org")) {
      try await client.get("airalerts", InternetRequest(url: alerts))
    }
    #expect(StubProtocol.requests.value.map(\.url) == [alerts])
  }

  @Test
  func capsTheBody() async throws {
    StubProtocol.reset { _ in StubProtocol.Answer(body: Data(repeating: 65, count: 2_000)) }
    await gate.allow("airalerts", ["siren.pp.ua"])
    await #expect(throws: InternetRefusal.tooLarge) {
      try await client.get("airalerts", InternetRequest(url: alerts, maxBytes: 1_999))
    }
    let response = try await client.get("airalerts", InternetRequest(url: alerts, maxBytes: 2_000))
    #expect(response.body.count == 2_000)
  }

  /// Every request says what Vortex is, as the letters to the sources' authors promised, and handles no cookie; the
  /// session keeps none, and caches nothing.
  @Test
  func sendsTheUserAgentAndStoresNoCookies() async throws {
    let configuration = session.configuration
    #expect(configuration.httpCookieStorage == nil && !configuration.httpShouldSetCookies)
    #expect(configuration.urlCache == nil)
    await gate.allow("airalerts", ["siren.pp.ua"])
    _ = try await client.get("airalerts", InternetRequest(url: alerts))
    _ = try await client.get("airalerts", InternetRequest(url: alerts, headers: ["User-Agent": "curl/8"]))
    let requests = StubProtocol.requests.value
    #expect(requests.count == 2)
    for request in requests {
      let agent = try #require(request.value(forHTTPHeaderField: "User-Agent"))
      #expect(agent.hasPrefix("Vortex/") && agent.hasSuffix(" (+https://github.com/OrtexIsArtem/vortex)"))
      #expect(!request.httpShouldHandleCookies)
    }
  }

  /// A token is for the host it was given to: a redirect to another allowed host goes without the Authorization header,
  /// one on the same host keeps it.
  @Test
  func aRedirectToAnotherHostLeavesTheTokenBehind() async throws {
    StubProtocol.reset { request in
      switch request.url?.path() {
      case "/elsewhere": StubProtocol.Answer(redirect: URL(string: "https://api.alerts.in.ua/v1/alerts/active.json")!)
      case "/here": StubProtocol.Answer(redirect: URL(string: "https://siren.pp.ua/api/v3/alerts")!)
      default: StubProtocol.Answer()
      }
    }
    await gate.allow("airalerts", ["siren.pp.ua", "api.alerts.in.ua"])
    let token = ["Authorization": "Bearer t0k3n"]
    _ = try await client.get("airalerts", InternetRequest(url: URL(string: "https://siren.pp.ua/elsewhere")!, headers: token))
    _ = try await client.get("airalerts", InternetRequest(url: URL(string: "https://siren.pp.ua/here")!, headers: token))
    let requests = StubProtocol.requests.value
    #expect(requests.map { $0.url?.host() ?? "" } == ["siren.pp.ua", "api.alerts.in.ua", "siren.pp.ua", "siren.pp.ua"])
    #expect(requests.map { $0.value(forHTTPHeaderField: "Authorization") } == ["Bearer t0k3n", nil, "Bearer t0k3n", "Bearer t0k3n"])
  }

  /// A declared host gets the request once, with the headers the feature gives, and every status comes back as an
  /// answer, a 304 too; the gate keeps when the feature's last request ended, and nothing else of it.
  @Test
  func allowsOneDeclaredRequest() async throws {
    StubProtocol.reset { _ in StubProtocol.Answer(status: 304, headers: ["ETag": "\"7\""]) }
    await gate.allow("airalerts", ["siren.pp.ua"])
    let url = URL(string: "https://siren.pp.ua/api/v3/alerts?token=secret")!
    let sent = Date()
    let response = try await client.get("airalerts", InternetRequest(url: url, headers: ["If-None-Match": "\"6\""]))
    #expect(response.status == 304)
    #expect(response.header("etag") == "\"7\"")
    let requests = StubProtocol.requests.value
    #expect(requests.count == 1)
    #expect(requests.first?.value(forHTTPHeaderField: "If-None-Match") == "\"6\"")
    #expect(try #require(await gate.lastRequest("airalerts")) >= sent)
    #expect(await gate.lastRequest("outages") == nil)
  }

  /// Waits for something the stub does on its own thread: a request that arrives, or one that stops.
  private func waitUntil(_ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(10)
    while !condition() {
      guard ContinuousClock.now < deadline else {
        Issue.record("timed out")
        return
      }
      try await Task.sleep(for: .milliseconds(10))
    }
  }
}

struct InternetResponseTests {
  /// A Retry-After in whole seconds or as an HTTP date, never below zero and a day at most; nil without one, or with
  /// one that doesn't read.
  @Test
  func retryAfterIsSecondsOrADateADayAtMost() throws {
    let now = try Date("2026-12-02T10:20:00Z", strategy: .iso8601)
    func retryAfter(_ value: String) -> Duration? {
      InternetResponse(status: 429, headers: ["retry-after": value]).retryAfter(now: now)
    }
    #expect(retryAfter("7200") == .seconds(7200))
    #expect(retryAfter(" 120 ") == .seconds(120))
    #expect(retryAfter("Wed, 02 Dec 2026 13:20:00 GMT") == .seconds(3 * 3600))
    #expect(retryAfter("99999999") == .seconds(24 * 3600))
    #expect(retryAfter("Wed, 02 Dec 2026 10:00:00 GMT") == .zero)
    #expect(retryAfter("-5") == .zero)
    #expect(retryAfter("soon") == nil)
    #expect(InternetResponse(status: 429).retryAfter(now: now) == nil)
  }
}

/// In QA's suite, which runs one test at a time with the simulation they share: the gate and the client are QA's.
extension QAClientsTests {
  /// The internet of a QA run: the gate as live, the scripts' answers, the longest start first, and offline for the
  /// rest; requests, allows and revokes logged by feature, host and path, never the query. Nothing reaches the network.
  @Test
  func qaRunsAreGatedAsLiveScriptedAndOfflineOtherwise() async throws {
    let client = InternetClient.qa
    let gate = InternetGate.qa
    let feature = "qa-test-internet"
    let url = URL(string: "https://qa-test.example/api/v3/alerts?since=secret")!
    await #expect(throws: InternetRefusal.notAllowed) { try await client.get(feature, InternetRequest(url: url)) }
    await gate.allow(feature, ["qa-test.example"])
    await #expect(throws: URLError.self) { try await client.get(feature, InternetRequest(url: url)) }
    QASimulation.update {
      $0.internetScripts = [
        QASimulation.InternetScript(url: "https://qa-test.example/", status: 500, headers: [:]),
        QASimulation.InternetScript(url: "https://qa-test.example/api/v3/alerts", status: 304, headers: ["ETag": "\"7\""]),
      ]
    }
    defer { QASimulation.update { $0.internetScripts = [] } }
    let response = try await client.get(feature, InternetRequest(url: url))
    #expect(response.status == 304 && response.header("etag") == "\"7\"")
    await #expect(throws: InternetRefusal.undeclaredHost("siren.pp.ua")) {
      try await client.get(feature, InternetRequest(url: URL(string: "https://siren.pp.ua/api/v3/alerts")!))
    }
    await gate.allow(feature, nil)
    await #expect(throws: InternetRefusal.notAllowed) { try await client.get(feature, InternetRequest(url: url)) }
    let logged = QALog.events.value.filter { $0.client == "internet" && $0.detail["feature"] == feature }
    #expect(logged.map(\.event) == ["allow", "get", "get", "revoke"])
    #expect(logged.map { $0.detail["answer"] ?? "" } == ["", "offline", "304", ""])
    #expect(logged.allSatisfy { !$0.detail.values.contains { $0.contains("secret") } })
  }
}
