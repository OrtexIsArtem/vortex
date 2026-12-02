import Foundation
import Testing

@testable import FeatureOutages

struct RegistryTests {
  @Test
  func registryHas18RegionsEachWithASourceAndAKnownQueueScheme() {
    #expect(Region.all.count == 18)
    #expect(Set(Region.all.map(\.id)).count == 18)
    for region in Region.all {
      #expect(!region.operators.isEmpty, "\(region.id)")
      #expect(Set(region.operators.map(\.id)).count == region.operators.count, "\(region.id)")
      for chosen in region.operators {
        #expect(!chosen.sources.isEmpty, "\(chosen.id)")
        #expect(Set(chosen.queues.queues).count == chosen.queues.queues.count, "\(chosen.id)")
        #expect([chosen.schedulePage, chosen.queueLookup].allSatisfy { $0.scheme == "https" }, "\(chosen.id)")
      }
    }
  }

  /// The feature declares spec C's 8 hosts, each one a source reaches, and no source reaches another.
  @Test @MainActor
  func everyRequestGoesToADeclaredHostOverHTTPS() throws {
    let declared = Set(try #require(OutagesModule.internetAccess).hosts.map(\.name))
    #expect(
      declared == [
        "app.yasno.ua", "raw.githubusercontent.com", "www.poe.pl.ua", "be-svitlo.oe.if.ua", "www.ztoe.com.ua",
        "www.roe.vsei.ua", "oblenergo.cv.ua", "off.energy.mk.ua",
      ]
    )
    var reached: Set<String> = []
    for chosen in Region.all.flatMap(\.operators) {
      for source in chosen.sources {
        for queue in chosen.queues.queues {
          let requests = source.requests(queue: queue)
          #expect(!requests.isEmpty, "\(source) \(queue)")
          for request in requests {
            #expect(request.scheme == "https" && declared.contains(request.host() ?? ""), "\(request)")
            reached.insert(request.host() ?? "")
          }
        }
      }
    }
    #expect(reached == declared)
  }

  @Test
  func queueSchemesNumberAsTheOperatorsDo() {
    #expect(QueueScheme.halves(6).queues == ["1.1", "1.2", "2.1", "2.2", "3.1", "3.2", "4.1", "4.2", "5.1", "5.2", "6.1", "6.2"])
    #expect(QueueScheme.firstHalves(60).queues.count == 60)
    #expect(QueueScheme.firstHalves(18).queues.last == "18.1")
    #expect(QueueScheme.groups(12).queues == (1...12).map(String.init))
  }

  /// Poltava never reads OE_OUTAGE_DATA, which writes POE's "off, then switching" hour as "msecond", so its off half
  /// reads only as maybe (see `oeOutageDataFixtureGivesQueue5_1`); Svitlobot shows it off.
  @Test
  func poltavaReadsPOEThenSvitlobotOnly() {
    let poltava = Region.all.first { $0.id == "poltava" }?.operators.map(\.sources)
    #expect(poltava == [[.poe, .svitlobot(region: "poltava")]])
  }

  /// Zhytomyr's API takes the queue and the sub-queue apart.
  @Test
  func ztoeAsksForTheQueueAndSubQueue() {
    #expect(Source.ztoe.requests(queue: "5.2") == [URL(string: "https://www.ztoe.com.ua/gpv/api/api-schedule.php?cherga_id=5&pidcherga_id=2")!])
  }
}
