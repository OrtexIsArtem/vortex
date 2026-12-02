import ComposableArchitecture
import Foundation
import VortexCore

// The only file of the app that may name URLSession: scripts/check-no-network.sh allows it here and in its test.

/// A GET request a feature makes on the internet, through `InternetClient`.
public struct InternetRequest: Equatable, Sendable {
  public var url: URL
  /// Sent as given and never logged: If-None-Match, If-Modified-Since, Authorization. The client sets the User-Agent.
  public var headers: [String: String]
  /// The longest body the feature takes: a longer one ends the request with `InternetRefusal.tooLarge`.
  public var maxBytes: Int

  public init(url: URL, headers: [String: String] = [:], maxBytes: Int = 4_000_000) {
    self.url = url
    self.headers = headers
    self.maxBytes = maxBytes
  }
}

/// A server's answer. Every status comes back as one, 304, 429 and 5xx too: what it means is the feature's call.
public struct InternetResponse: Equatable, Sendable {
  public var status: Int
  public var headers: [String: String]
  public var body: Data

  public init(status: Int, headers: [String: String] = [:], body: Data = Data()) {
    self.status = status
    self.headers = headers
    self.body = body
  }

  /// A header's value, its name in any case: `header("etag")`.
  public func header(_ name: String) -> String? {
    headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
  }
}

/// Why the client refused a request: before sending it, or, for a redirect or a body too long, before going on.
public enum InternetRefusal: Error, Equatable {
  /// The feature may reach nothing now: it doesn't run, or it declares no hosts.
  case notAllowed
  /// Not a host the feature declares.
  case undeclaredHost(String)
  case notHTTPS
  case notPort443
  case hasUserInfo
  /// The server sent the request on to a host the feature doesn't declare, or not by https on port 443.
  case redirectToUndeclaredHost(String)
  /// The body is longer than the request's `maxBytes`.
  case tooLarge
}

/// A request the client sent, as `recent` keeps it: its host and path, never its query or headers.
public struct InternetEvent: Equatable, Sendable {
  public var date: Date
  public var host: String
  public var path: String
  /// The answer's status; nil when none came: a failure, a refusal on the way, or a cancel.
  public var status: Int?

  public init(date: Date, host: String, path: String, status: Int?) {
    self.date = date
    self.host = host
    self.path = path
    self.status = status
  }
}

/// The only way Vortex reaches the internet, and it denies by default: a feature reaches only the hosts the shell allows
/// it (`InternetGate`), those it declares (`FeatureModule.internetAccess`), from just before it starts to just after it
/// stops. A request goes by https, on port 443, with no user info in its URL; a redirect only to an allowed host. The
/// session is ephemeral, with no cookies and no cache; a request waits 10 s for data and 20 s in all.
@DependencyClient
public struct InternetClient: Sendable {
  /// GETs the request's URL for the feature. Throws `InternetRefusal` for what the client refuses, and the URL loading
  /// system's error when no answer comes.
  public var get: @Sendable (_ feature: FeatureID, _ request: InternetRequest) async throws -> InternetResponse
}

/// What a feature may reach through `InternetClient`: the shell's alone, which `make check` keeps it to by its name.
@DependencyClient
public struct InternetGate: Sendable {
  /// The hosts a feature may reach while it runs. Nil takes them back and cancels the feature's requests in flight, which
  /// then throw `InternetRefusal.notAllowed`.
  public var allow: @Sendable (_ feature: FeatureID, _ hosts: Set<String>?) async -> Void
  /// The feature's latest requests, oldest first: Settings › Features shows when it last went online.
  public var recent: @Sendable (_ feature: FeatureID) async -> [InternetEvent] = { _ in [] }
}

extension InternetClient: DependencyKey {
  public static let liveValue = Gatekeeper.live.client

  public static let testValue = InternetClient()

  /// The live client's session: ephemeral, with no cookie storage and no cache. `stub`, a URLProtocol, answers in the
  /// network's place, for tests.
  static func session(stub: URLProtocol.Type? = nil) -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.httpCookieStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.urlCache = nil
    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    configuration.waitsForConnectivity = false
    configuration.timeoutIntervalForRequest = 10
    configuration.timeoutIntervalForResource = 20
    if let stub { configuration.protocolClasses = [stub] }
    return URLSession(configuration: configuration)
  }

  /// What the requests say Vortex is, as the letters to the sources' authors promised.
  static var userAgent: String {
    "Vortex/\(AppVersion.current.short) (+https://github.com/OrtexIsArtem/vortex)"
  }

  /// Sends one GET on the session and reads at most `maxBytes` of the body.
  fileprivate static func fetch(
    _ request: InternetRequest,
    allowed hosts: Set<String>,
    in session: URLSession
  ) async throws -> InternetResponse {
    var urlRequest = URLRequest(url: request.url)
    urlRequest.httpShouldHandleCookies = false
    for (name, value) in request.headers {
      urlRequest.setValue(value, forHTTPHeaderField: name)
    }
    urlRequest.setValue(userAgent, forHTTPHeaderField: "User-Agent")
    let redirects = Redirects(allowed: hosts)
    let (bytes, response) = try await session.bytes(for: urlRequest, delegate: redirects)
    if let host = redirects.refused {
      bytes.task.cancel()
      throw InternetRefusal.redirectToUndeclaredHost(host)
    }
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    var body = Data()
    for try await byte in bytes {
      guard body.count < request.maxBytes else {
        bytes.task.cancel()
        throw InternetRefusal.tooLarge
      }
      body.append(byte)
    }
    var headers: [String: String] = [:]
    for case let (name as String, value) in http.allHeaderFields {
      headers[name] = "\(value)"
    }
    return InternetResponse(status: http.statusCode, headers: headers, body: body)
  }
}

/// Lets a redirect go on only as a request could: to an allowed host, by https on port 443. One that goes to another
/// host leaves the Authorization header behind: a token is for the host it was given to.
private final class Redirects: NSObject, URLSessionTaskDelegate, Sendable {
  private let allowed: Set<String>
  private let stopped = LockIsolated<String?>(nil)

  init(allowed: Set<String>) {
    self.allowed = allowed
  }

  /// The host of the redirect it stopped, if it stopped one.
  var refused: String? { stopped.value }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest
  ) async -> URLRequest? {
    guard let url = request.url, (try? Gatekeeper.check(url, allowed: allowed)) != nil else {
      stopped.setValue(request.url?.host() ?? "")
      return nil
    }
    var request = request
    if url.host() != response.url?.host() {
      request.setValue(nil, forHTTPHeaderField: "Authorization")
    }
    return request
  }
}

extension InternetGate: DependencyKey {
  public static let liveValue = Gatekeeper.live.gate

  public static let testValue = InternetGate()
}

/// What a client and its gate, live or QA's, share: the hosts each running feature may reach, its requests in flight,
/// which a revoke cancels, and its recent requests.
final class Gatekeeper: Sendable {
  private struct State {
    var allowed: [FeatureID: Set<String>] = [:]
    var inFlight: [FeatureID: [UUID: Task<InternetResponse, any Error>]] = [:]
    var recent: [FeatureID: [InternetEvent]] = [:]
  }

  /// How many requests `recent` keeps for each feature.
  static let recentLimit = 20
  private let state = LockIsolated(State())
  /// Sends what the gatekeeper lets through, with the hosts the feature may reach, for redirects.
  private let send: @Sendable (FeatureID, InternetRequest, _ allowed: Set<String>) async throws -> InternetResponse

  init(send: @escaping @Sendable (FeatureID, InternetRequest, _ allowed: Set<String>) async throws -> InternetResponse) {
    self.send = send
  }

  /// One that sends on a URLSession: the live one's, or a test's.
  convenience init(session: URLSession) {
    self.init { _, request, hosts in try await InternetClient.fetch(request, allowed: hosts, in: session) }
  }

  static let live = Gatekeeper(session: InternetClient.session())

  var client: InternetClient {
    InternetClient(get: { feature, request in try await self.get(feature, request) })
  }

  var gate: InternetGate {
    InternetGate(
      allow: { feature, hosts in self.allow(feature, hosts) },
      recent: { feature in self.state.value.recent[feature] ?? [] }
    )
  }

  /// Whether `url` may be reached with these hosts: https, port 443 or none, no user info, and one of the hosts exactly.
  static func check(_ url: URL, allowed hosts: Set<String>) throws {
    guard url.scheme?.lowercased() == "https" else { throw InternetRefusal.notHTTPS }
    guard url.user() == nil, url.password() == nil else { throw InternetRefusal.hasUserInfo }
    guard url.port == nil || url.port == 443 else { throw InternetRefusal.notPort443 }
    let host = url.host()?.lowercased() ?? ""
    guard hosts.contains(host) else { throw InternetRefusal.undeclaredHost(host) }
  }

  private func get(_ feature: FeatureID, _ request: InternetRequest) async throws -> InternetResponse {
    let id = UUID()
    // Checked and tracked at once, so a revoke can't come between the two.
    let task = try state.withValue { state in
      guard let hosts = state.allowed[feature] else { throw InternetRefusal.notAllowed }
      try Self.check(request.url, allowed: hosts)
      let task = Task { [send] in try await send(feature, request, hosts) }
      state.inFlight[feature, default: [:]][id] = task
      return task
    }
    do {
      let response = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
      finish(feature, id, request.url, status: response.status)
      return response
    } catch {
      finish(feature, id, request.url, status: nil)
      // Cancelled by a revoke, not by the feature: it may reach nothing now.
      if task.isCancelled, !Task.isCancelled, state.value.allowed[feature] == nil { throw InternetRefusal.notAllowed }
      throw error
    }
  }

  private func allow(_ feature: FeatureID, _ hosts: Set<String>?) {
    let revoked = state.withValue { state -> [Task<InternetResponse, any Error>] in
      state.allowed[feature] = hosts
      guard hosts == nil, let requests = state.inFlight.removeValue(forKey: feature) else { return [] }
      return Array(requests.values)
    }
    revoked.forEach { $0.cancel() }
  }

  private func finish(_ feature: FeatureID, _ id: UUID, _ url: URL, status: Int?) {
    let event = InternetEvent(date: Date(), host: url.host() ?? "", path: url.path(), status: status)
    state.withValue { state in
      state.inFlight[feature]?[id] = nil
      state.recent[feature] = Array((state.recent[feature, default: []] + [event]).suffix(Self.recentLimit))
    }
  }
}

extension DependencyValues {
  public var internetClient: InternetClient {
    get { self[InternetClient.self] }
    set { self[InternetClient.self] = newValue }
  }

  public var internetGate: InternetGate {
    get { self[InternetGate.self] }
    set { self[InternetGate.self] = newValue }
  }
}
