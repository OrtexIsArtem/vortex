import Foundation
import Testing
import VortexPlatform

struct HTTPMessageTests {
  @Test
  func requestsAreReadWholeAlsoChunked() {
    let plain = "POST /mcp HTTP/1.1\r\nHost: 127.0.0.1:1\r\nContent-Length: 2\r\n\r\n{}"
    #expect(HTTPRequest.parse(Data(plain.utf8)) == .complete(HTTPRequest(
      method: "POST",
      path: "/mcp",
      headers: ["host": "127.0.0.1:1", "content-length": "2"],
      body: Data("{}".utf8)
    )))
    #expect(HTTPRequest.parse(Data(plain.dropLast().utf8)) == .incomplete)
    let chunked = "POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n2\r\n{}\r\n0\r\n\r\n"
    guard case let .complete(request) = HTTPRequest.parse(Data(chunked.utf8)) else {
      Issue.record("Not read")
      return
    }
    #expect(request.body == Data("{}".utf8))
    #expect(HTTPRequest.parse(Data("nonsense\r\n\r\n".utf8)) == .invalid)
    // A chunk size made to overflow is refused, not a crash.
    let huge = "POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n1\r\nA\r\n7fffffffffffffff\r\n"
    #expect(HTTPRequest.parse(Data(huge.utf8)) == .invalid)
    // So is one that never ends.
    let endless = "POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n" + String(repeating: "1", count: 2 * HTTPRequest.maxBody)
    #expect(HTTPRequest.parse(Data(endless.utf8)) == .invalid)
    let head = "POST /mcp HTTP/1.1\r\nHost: 127.0.0.1:1\r\nContent-Length: 999\r\n\r\npartial"
    guard case let .complete(parsed) = HTTPRequest.head(Data(head.utf8)) else {
      Issue.record("No head")
      return
    }
    #expect(parsed.headers["content-length"] == "999")
    #expect(HTTPRequest.parse(Data(head.utf8)) == .incomplete)
  }
}
