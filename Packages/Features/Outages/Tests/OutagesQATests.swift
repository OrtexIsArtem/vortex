import Testing
import VortexPlatform

@testable import FeatureOutages

/// QA mode's `outages` takes only the choices the menus offer, checked before any applies: a region of the list, an
/// operator of the region it leaves chosen, a queue of the operator it leaves chosen.
@MainActor
struct OutagesQATests {
  @Test
  func theMenusArgumentsAreTheMenusChoices() throws {
    let nothing = OutagesSettings()
    // A new region takes its first operator, unless operator= names another.
    try OutagesModule.checkChoice(["region": "poltava", "queue": "5.1"], nothing)
    try OutagesModule.checkChoice(["region": "dnipropetrovsk", "operator": "cek", "queue": "6.2"], nothing)
    #expect(throws: QAError.self) { try OutagesModule.checkChoice(["region": "poltva"], nothing) }
    #expect(throws: QAError.self) { try OutagesModule.checkChoice(["operator": "cek"], nothing) }
    #expect(throws: QAError.self) { try OutagesModule.checkChoice(["queue": "5.1"], nothing) }
    // DTEK Dnipro, the first operator there, has 18 queues of one half.
    #expect(throws: QAError.self) { try OutagesModule.checkChoice(["region": "dnipropetrovsk", "queue": "6.2"], nothing) }

    var cek = OutagesSettings()
    cek.region = "dnipropetrovsk"
    cek.operatorID = "cek"
    try OutagesModule.checkChoice(["queue": "6.2"], cek)
    // The region chosen already keeps its operator.
    try OutagesModule.checkChoice(["region": "dnipropetrovsk", "queue": "6.2"], cek)
    try OutagesModule.checkChoice(["operator": "dtek-dnipro", "queue": "18.1"], cek)
    #expect(throws: QAError.self) { try OutagesModule.checkChoice(["operator": "poltavaoblenergo"], cek) }
    #expect(throws: QAError.self) { try OutagesModule.checkChoice(["queue": "7.1"], cek) }
    #expect(throws: QAError.self) { try OutagesModule.checkChoice(["region": "poltava", "operator": "cek"], cek) }
  }
}
