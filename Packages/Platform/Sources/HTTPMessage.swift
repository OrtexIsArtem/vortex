import Foundation

/// An HTTP/1.1 request, as much of it as Vortex's two listeners read: Keys' MCP server and the socket file.
public struct HTTPRequest: Equatable, Sendable {
  public var method: String
  public var path: String
  /// Names lowercased.
  public var headers: [String: String]
  public var body: Data

  public init(method: String, path: String, headers: [String: String], body: Data) {
    self.method = method
    self.path = path
    self.headers = headers
    self.body = body
  }

  /// Bodies past this are refused.
  public static let maxBody = 1 << 20
  /// The request line and headers past this are refused.
  public static let maxHead = 16 * 1024
  /// Bodies are JSON, and one that nests deeper is refused: reading some hundred levels takes more than a thread's stack,
  /// which ends Vortex.
  public static let maxDepth = 64

  public enum Parsed: Equatable, Sendable {
    case incomplete
    case invalid
    case complete(HTTPRequest)
  }

  /// The request line and headers, once they have all come: what is checked before any of the body is read.
  public struct Head: Equatable, Sendable {
    public var method: String
    public var path: String
    /// Names lowercased.
    public var headers: [String: String]
    /// Where the body starts.
    public var end: Int
  }

  public enum ParsedHead: Equatable, Sendable {
    case incomplete
    case invalid
    case complete(Head)
  }

  public static func head(_ data: Data) -> ParsedHead {
    let bytes = [UInt8](data.prefix(maxHead + 4))
    guard let end = bytes.firstRange(of: [13, 10, 13, 10]) else {
      return data.count > maxHead ? .invalid : .incomplete
    }
    guard let text = String(bytes: bytes[..<end.lowerBound], encoding: .utf8) else { return .invalid }
    var lines = text.components(separatedBy: "\r\n")
    let start = lines.removeFirst().split(separator: " ")
    guard start.count == 3, start[2].hasPrefix("HTTP/1.") else { return .invalid }
    var headers: [String: String] = [:]
    for line in lines {
      guard let colon = line.firstIndex(of: ":") else { return .invalid }
      headers[line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()] = line[line.index(after: colon)...]
        .trimmingCharacters(in: .whitespaces)
    }
    return .complete(Head(method: String(start[0]), path: String(start[1]), headers: headers, end: end.upperBound))
  }

  /// The request at the start of `data`, once all of it has come. A chunked body never says how long it is, so what
  /// goes on past every limit is no request.
  public static func parse(_ data: Data) -> Parsed {
    guard data.count <= maxHead + maxBody + 64 * 1024 else { return .invalid }
    let head: Head
    switch Self.head(data) {
    case .incomplete: return .incomplete
    case .invalid: return .invalid
    case let .complete(complete): head = complete
    }
    let headers = head.headers
    let rest = Array([UInt8](data)[head.end...])
    let body: [UInt8]
    if headers["transfer-encoding"]?.lowercased().contains("chunked") == true {
      switch dechunked(rest) {
      case .incomplete: return .incomplete
      case .invalid: return .invalid
      case let .complete(dechunked): body = dechunked
      }
    } else {
      guard let length = Int(headers["content-length"] ?? "0"), length >= 0, length <= maxBody else { return .invalid }
      guard rest.count >= length else { return .incomplete }
      body = Array(rest[..<length])
    }
    guard isShallow(body) else { return .invalid }
    return .complete(HTTPRequest(method: head.method, path: head.path, headers: headers, body: Data(body)))
  }

  /// Counts the brackets outside of texts. A zero byte is only in JSON of UTF-16, where half of a letter may look like a
  /// quote.
  private static func isShallow(_ body: [UInt8]) -> Bool {
    var depth = 0
    var isText = false
    var isEscaped = false
    for byte in body {
      switch byte {
      case 0:
        return false
      case _ where isEscaped:
        isEscaped = false
      case UInt8(ascii: "\""):
        isText.toggle()
      case UInt8(ascii: "\\"):
        isEscaped = isText
      case _ where isText:
        break
      case UInt8(ascii: "{"), UInt8(ascii: "["):
        depth += 1
        guard depth <= maxDepth else { return false }
      case UInt8(ascii: "}"), UInt8(ascii: "]"):
        depth -= 1
      default:
        break
      }
    }
    return true
  }

  private enum Dechunked {
    case incomplete
    case invalid
    case complete([UInt8])
  }

  /// A chunked body joined; trailers are skipped.
  private static func dechunked(_ bytes: [UInt8]) -> Dechunked {
    var body: [UInt8] = []
    var index = 0
    while true {
      guard let lineEnd = bytes[index...].firstRange(of: [13, 10]) else { return .incomplete }
      let sizeText = String(decoding: bytes[index..<lineEnd.lowerBound], as: UTF8.self)
        .split(separator: ";").first.map(String.init) ?? ""
      // Bounded before adding: a huge size must not overflow.
      guard let size = Int(sizeText.trimmingCharacters(in: .whitespaces), radix: 16), size >= 0, size <= maxBody,
            body.count + size <= maxBody
      else { return .invalid }
      index = lineEnd.upperBound
      if size == 0 { return .complete(body) }
      guard bytes.count >= index + size + 2 else { return .incomplete }
      body += bytes[index..<index + size]
      index += size + 2
    }
  }
}

/// What Vortex sends back; the connection closes after it.
public struct HTTPResponse: Equatable, Sendable {
  public var status: Int
  public var headers: [String: String]
  public var body: Data

  public init(status: Int, headers: [String: String] = [:], body: Data = Data()) {
    self.status = status
    self.headers = headers
    self.body = body
  }

  public var serialized: Data {
    var head = "HTTP/1.1 \(status) \(Self.reason(status))\r\n"
    for (name, value) in headers.sorted(by: { $0.key < $1.key }) {
      head += "\(name): \(value)\r\n"
    }
    head += "Content-Length: \(body.count)\r\nConnection: close\r\n\r\n"
    return Data(head.utf8) + body
  }

  private static func reason(_ status: Int) -> String {
    switch status {
    case 200: "OK"
    case 202: "Accepted"
    case 400: "Bad Request"
    case 401: "Unauthorized"
    case 403: "Forbidden"
    case 404: "Not Found"
    case 405: "Method Not Allowed"
    default: "Error"
    }
  }
}
