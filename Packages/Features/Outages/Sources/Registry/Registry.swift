import Foundation

/// A region of Ukraine whose schedules Vortex reads. Regions without a usable source aren't offered.
struct Region: Identifiable, Equatable, Sendable {
  /// Kept in the settings: never change it.
  let id: String
  let name: LocalizedStringResource
  /// One, except in Dnipropetrovsk Oblast, where the person picks theirs.
  let operators: [Operator]
}

/// A distribution operator: the owner of a schedule.
struct Operator: Identifiable, Equatable, Sendable {
  /// Kept in the settings: never change it.
  let id: String
  let name: LocalizedStringResource
  /// The operator's own schedule, which the disclaimer names.
  let schedulePage: URL
  /// The operator's own "find your queue" page: Vortex never sends an address anywhere.
  let queueLookup: URL
  let queues: QueueScheme
  /// Where Vortex reads the schedule, in order: when one fails, the next is tried.
  let sources: [Source]
}

/// How an operator numbers its queues.
enum QueueScheme: Equatable, Sendable {
  /// Queues 1…n of two halves: 1.1, 1.2 … n.2, the national scheme.
  case halves(Int)
  /// Queues 1…n of one half: 1.1, 2.1 … n.1, as Kyiv's 60 and DTEK Dnipro's 18 since their renumbering.
  case firstHalves(Int)
  /// Groups 1…n, as Chernivtsi's 12.
  case groups(Int)

  var queues: [String] {
    switch self {
    case let .halves(count): (1...count).flatMap { ["\($0).1", "\($0).2"] }
    case let .firstHalves(count): (1...count).map { "\($0).1" }
    case let .groups(count): (1...count).map(String.init)
    }
  }
}

extension Region {
  /// The 18 regions of spec C, each link checked live on 2026-12-02.
  static let all: [Region] = [
    Region(id: "kyiv", name: localized("Kyiv"), operators: [
      Operator(
        id: "dtek-kyiv", name: localized("DTEK Kyiv Electric Networks"),
        schedulePage: "https://www.dtek-kem.com.ua/ua/shutdowns",
        queues: .firstHalves(60), sources: [.yasno(region: 25, dso: 902), .outageDataUA(file: "kyiv")]
      ),
    ]),
    Region(id: "kyiv-oblast", name: localized("Kyiv Oblast"), operators: [
      Operator(
        id: "dtek-kyiv-regional", name: localized("DTEK Kyiv Regional Electric Networks"),
        schedulePage: "https://www.dtek-krem.com.ua/ua/shutdowns",
        queues: .halves(6), sources: [.outageDataUA(file: "kyiv-region"), .svitlobot(region: "kyiv_oblast")]
      ),
    ]),
    Region(id: "dnipropetrovsk", name: localized("Dnipropetrovsk Oblast"), operators: [
      Operator(
        id: "dtek-dnipro", name: localized("DTEK Dnipro Electric Networks"),
        schedulePage: "https://www.dtek-dnem.com.ua/ua/shutdowns",
        queues: .firstHalves(18), sources: [.yasno(region: 3, dso: 301), .outageDataUA(file: "dnipro")]
      ),
      Operator(
        id: "cek", name: localized("CEK"),
        schedulePage: "https://cek.dp.ua/index.php/cpojivaham/vidkliuchennia.html",
        queueLookup: "https://cek.dp.ua/index.php/cpojivaham/pobutovi-spozhyvachi/viznachennya-chergy.html",
        // outage-data-ua's dnipro.json has no CEK queues.
        queues: .halves(6), sources: [.yasno(region: 3, dso: 303), .svitlobot(region: "dnipro_cek")]
      ),
    ]),
    Region(id: "odesa", name: localized("Odesa Oblast"), operators: [
      Operator(
        id: "dtek-odesa", name: localized("DTEK Odesa Electric Networks"),
        schedulePage: "https://www.dtek-oem.com.ua/ua/shutdowns",
        queues: .halves(6), sources: [.outageDataUA(file: "odesa"), .svitlobot(region: "odesa")]
      ),
    ]),
    Region(id: "poltava", name: localized("Poltava Oblast"), operators: [
      Operator(
        id: "poltavaoblenergo", name: localized("Poltavaoblenergo"),
        schedulePage: "https://www.poe.pl.ua/disconnection/power-outages/",
        queueLookup: "https://www.poe.pl.ua/disconnection/poshuk-vidkliuchennia-za-osobovym-rakhunkom/",
        // Not OE_OUTAGE_DATA: it writes POE's "off, then switching" hour as "msecond", whose off half reads only as maybe.
        // Svitlobot reads it as off.
        queues: .halves(6), sources: [.poe, .svitlobot(region: "poltava")]
      ),
    ]),
    Region(id: "ivano-frankivsk", name: localized("Ivano-Frankivsk Oblast"), operators: [
      Operator(
        id: "prykarpattiaoblenergo", name: localized("Prykarpattiaoblenergo"),
        schedulePage: "https://svitlo.oe.if.ua/",
        queues: .halves(6),
        sources: [.prykarpattia, .oeOutageData(file: "Prykarpattiaoblenerho"), .svitlobot(region: "ivano_frankivsk")]
      ),
    ]),
    Region(id: "zhytomyr", name: localized("Zhytomyr Oblast"), operators: [
      Operator(
        id: "zhytomyroblenergo", name: localized("Zhytomyroblenergo"),
        schedulePage: "https://www.ztoe.com.ua/unhooking-search.php",
        queues: .halves(6), sources: [.ztoe, .oeOutageData(file: "Zhytomyroblenergo"), .svitlobot(region: "zhytomyr")]
      ),
    ]),
    Region(id: "rivne", name: localized("Rivne Oblast"), operators: [
      Operator(
        id: "rivneoblenergo", name: localized("Rivneoblenergo"),
        schedulePage: "https://www.roe.vsei.ua/disconnections",
        queues: .halves(6), sources: [.roe, .oeOutageData(file: "Rivneoblenergo"), .svitlobot(region: "rivne")]
      ),
    ]),
    // A single source: no mirror carries Chernivtsi.
    Region(id: "chernivtsi", name: localized("Chernivtsi Oblast"), operators: [
      Operator(
        id: "chernivtsioblenergo", name: localized("Chernivtsioblenergo"),
        schedulePage: "https://oblenergo.cv.ua/shutdowns/", queueLookup: "https://oblenergo.cv.ua/shutdowns-search/",
        queues: .groups(12), sources: [.chernivtsi]
      ),
    ]),
    // A single source: no mirror carries Mykolaiv.
    Region(id: "mykolaiv", name: localized("Mykolaiv Oblast"), operators: [
      Operator(
        id: "mykolaivoblenergo", name: localized("Mykolaivoblenergo"),
        schedulePage: "https://off.energy.mk.ua/",
        queues: .halves(6), sources: [.mykolaiv]
      ),
    ]),
    // The rest only through the mirrors.
    Region(id: "lviv", name: localized("Lviv Oblast"), operators: [
      Operator(
        id: "lvivoblenergo", name: localized("Lvivoblenergo"),
        schedulePage: "https://poweron.loe.lviv.ua/",
        queues: .halves(6), sources: [.oeOutageData(file: "Lvivoblenerho"), .svitlobot(region: "lviv")]
      ),
    ]),
    Region(id: "cherkasy", name: localized("Cherkasy Oblast"), operators: [
      Operator(
        id: "cherkasyoblenergo", name: localized("Cherkasyoblenergo"),
        schedulePage: "https://www.cherkasyoblenergo.com/vidkliuchennia?lang=uk",
        queues: .halves(6), sources: [.oeOutageData(file: "Cherkasyoblenergo"), .svitlobot(region: "cherkasy")]
      ),
    ]),
    Region(id: "chernihiv", name: localized("Chernihiv Oblast"), operators: [
      Operator(
        id: "chernihivoblenergo", name: localized("Chernihivoblenergo"),
        schedulePage: "https://www.energy.cn.ua/", queueLookup: "https://interruptions.energy.cn.ua/",
        queues: .halves(6), sources: [.oeOutageData(file: "Chernihivoblenergo"), .svitlobot(region: "chernihiv")]
      ),
    ]),
    Region(id: "kharkiv", name: localized("Kharkiv Oblast"), operators: [
      Operator(
        id: "kharkivoblenergo", name: localized("Kharkivoblenergo"),
        schedulePage: "https://oblenergo.kharkiv.ua/uk/media_centre_/news",
        // The operator's list of addresses by queue for 2026–27.
        queueLookup: "https://oblenergo.kharkiv.ua/sites/default/files/pdf/%D0%90%D0%B4%D1%80%D0%B5%D1%81%D0%B8%20%D1%82%D0%B0%20%D1%87%D0%B5%D1%80%D0%B3%D0%B8%2026-27.pdf",
        queues: .halves(6), sources: [.oeOutageData(file: "Kharkivoblenerho"), .svitlobot(region: "kharkiv")]
      ),
    ]),
    Region(id: "khmelnytskyi", name: localized("Khmelnytskyi Oblast"), operators: [
      Operator(
        id: "khmelnytskoblenergo", name: localized("Khmelnytskoblenergo"),
        schedulePage: "https://hoe.com.ua/page/pogodinni-vidkljuchennja", queueLookup: "https://hoe.com.ua/shutdown/queue",
        queues: .halves(6), sources: [.oeOutageData(file: "Khmelnytskoblenerho"), .svitlobot(region: "khmelnytskyi")]
      ),
    ]),
    Region(id: "ternopil", name: localized("Ternopil Oblast"), operators: [
      Operator(
        id: "ternopiloblenergo", name: localized("Ternopiloblenergo"),
        schedulePage: "https://poweron.toe.com.ua/",
        queues: .halves(6), sources: [.oeOutageData(file: "Ternopiloblenerho"), .svitlobot(region: "ternopil")]
      ),
    ]),
    Region(id: "zakarpattia", name: localized("Zakarpattia Oblast"), operators: [
      Operator(
        id: "zakarpattiaoblenergo", name: localized("Zakarpattiaoblenergo"),
        schedulePage: "https://zakarpat.energy/customers/break-in-electricity-supply/schedule/",
        queues: .halves(6), sources: [.oeOutageData(file: "Zakarpattiaoblenerho"), .svitlobot(region: "zakarpattia")]
      ),
    ]),
    Region(id: "zaporizhzhia", name: localized("Zaporizhzhia Oblast"), operators: [
      Operator(
        id: "zaporizhzhiaoblenergo", name: localized("Zaporizhzhiaoblenergo"),
        schedulePage: "https://www.zoe.com.ua/outage/",
        queues: .halves(6), sources: [.oeOutageData(file: "Zaporizhzhiaoblenergo"), .svitlobot(region: "zaporizhzhia")]
      ),
    ]),
  ]
}

extension Operator {
  /// For the table: `queueLookup` is the schedule page itself unless the operator has a page of its own for it.
  fileprivate init(
    id: String, name: LocalizedStringResource, schedulePage: String, queueLookup: String? = nil, queues: QueueScheme,
    sources: [Source]
  ) {
    self.init(
      id: id, name: name, schedulePage: URL(string: schedulePage)!, queueLookup: URL(string: queueLookup ?? schedulePage)!,
      queues: queues, sources: sources
    )
  }
}

/// A name in this module's String Catalog.
private func localized(_ key: String.LocalizationValue) -> LocalizedStringResource {
  LocalizedStringResource(key, bundle: .atURL(Bundle.module.bundleURL))
}
