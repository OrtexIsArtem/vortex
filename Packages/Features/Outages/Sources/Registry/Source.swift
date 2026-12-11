import Foundation

/// A place a schedule is read from, and how it is read. Every source answers for one queue at a time.
enum Source: Hashable, Sendable {
  /// YASNO's public schedule of one region and operator (DSO).
  case yasno(region: Int, dso: Int)
  /// A file of github.com/uapowerguardkit/outage-data-ua, in DTEK's format.
  case outageDataUA(file: String)
  /// A file of github.com/yaroslav2901/OE_OUTAGE_DATA, in DTEK's format.
  case oeOutageData(file: String)
  /// Poltavaoblenergo's page of every sub-queue, and its regimes in force.
  case poe
  /// Prykarpattiaoblenergo's API.
  case prykarpattia
  /// Zhytomyroblenergo's API.
  case ztoe
  /// Rivneoblenergo's page.
  case roe
  /// Chernivtsioblenergo's page, and its page for tomorrow.
  case chernivtsi
  /// Mykolaivoblenergo's API: the schedules in force, and the ids of its queues.
  case mykolaiv
  /// A region of github.com/Svitlobot-official/timetables (CC BY 4.0).
  case svitlobot(region: String)

  /// Who the schedule comes from, as the tab credits it.
  var name: String {
    switch self {
    case .yasno: "YASNO"
    case .outageDataUA: "outage-data-ua"
    case .oeOutageData: "OE_OUTAGE_DATA"
    case .poe: "poe.pl.ua"
    case .prykarpattia: "svitlo.oe.if.ua"
    case .ztoe: "ztoe.com.ua"
    case .roe: "roe.vsei.ua"
    case .chernivtsi: "oblenergo.cv.ua"
    case .mykolaiv: "off.energy.mk.ua"
    case .svitlobot: "Світлобот"
    }
  }

  /// A copy of the operators' schedules that others keep, rather than the operator's own, which YASNO's and the
  /// operators' sites' are: the tab's footer calls it an open source.
  var isMirror: Bool {
    switch self {
    case .outageDataUA, .oeOutageData, .svitlobot: true
    case .yasno, .poe, .prykarpattia, .ztoe, .roe, .chernivtsi, .mykolaiv: false
    }
  }

  /// The page the credit links.
  var page: URL {
    let address = switch self {
    case .yasno: "https://yasno.ua"
    case .outageDataUA: "https://github.com/uapowerguardkit/outage-data-ua"
    case .oeOutageData: "https://github.com/yaroslav2901/OE_OUTAGE_DATA"
    case .poe: "https://www.poe.pl.ua/disconnection/power-outages/"
    case .prykarpattia: "https://svitlo.oe.if.ua/"
    case .ztoe: "https://www.ztoe.com.ua/unhooking-search.php"
    case .roe: "https://www.roe.vsei.ua/disconnections"
    case .chernivtsi: "https://oblenergo.cv.ua/shutdowns/"
    case .mykolaiv: "https://off.energy.mk.ua/"
    case .svitlobot: "https://svitlobot.in.ua"
    }
    return URL(string: address)!
  }

  /// What to fetch for `queue`: every page, in the order `read` takes them.
  func requests(queue: String) -> [URL] {
    let addresses: [String]
    switch self {
    case let .yasno(region, dso):
      addresses = ["https://app.yasno.ua/api/blackout-service/public/shutdowns/regions/\(region)/dsos/\(dso)/planned-outages"]
    case let .outageDataUA(file):
      addresses = ["https://raw.githubusercontent.com/uapowerguardkit/outage-data-ua/main/data/\(file).json"]
    case let .oeOutageData(file):
      addresses = ["https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/\(file).json"]
    case .poe:
      addresses = [
        "https://www.poe.pl.ua/customs/dynamicgpv-info.php",
        "https://www.poe.pl.ua/customs/dynamic-unloading-info.php",
      ]
    case .prykarpattia:
      addresses = ["https://be-svitlo.oe.if.ua/schedule-by-queue?queue=\(queue)"]
    case .ztoe:
      // "5.1" is queue 5, sub-queue 1.
      let parts = queue.split(separator: ".")
      addresses = ["https://www.ztoe.com.ua/gpv/api/api-schedule.php?cherga_id=\(parts.first ?? "")&pidcherga_id=\(parts.last ?? "")"]
    case .roe:
      addresses = ["https://www.roe.vsei.ua/disconnections"]
    case .chernivtsi:
      addresses = ["https://oblenergo.cv.ua/shutdowns/", "https://oblenergo.cv.ua/shutdowns/?next"]
    case .mykolaiv:
      addresses = ["https://off.energy.mk.ua/api/v2/schedule/active", "https://off.energy.mk.ua/api/outage-queue/by-type/3"]
    case let .svitlobot(region):
      addresses = ["https://raw.githubusercontent.com/Svitlobot-official/timetables/main/\(region)/\(queue).json"]
    }
    return addresses.compactMap(URL.init(string:))
  }

  /// Whether its schedule can do without the answer to `url`, read as empty when it fails: POE's regimes give only the
  /// notice.
  func canDoWithout(_ url: URL) -> Bool {
    self == .poe && url.lastPathComponent == "dynamic-unloading-info.php"
  }

  /// The queue's schedule from the answers to `requests(queue:)`, checked (`OutageSchedule.init`): throws when they don't
  /// hold one, and the next source is tried.
  func read(_ answers: [Data], queue: String, now: Date) throws -> OutageSchedule {
    guard answers.count == requests(queue: queue).count else { throw ScheduleError.unreadable("\(answers.count) answers") }
    let reading = switch self {
    case .yasno: try YASNOParser.reading(answers[0], queue: queue)
    case .outageDataUA: try DTEKParser.reading(answers[0], queue: queue, maybeAllHour: false)
    case .oeOutageData: try DTEKParser.reading(answers[0], queue: queue, maybeAllHour: true)
    case .poe: try POEParser.reading(page: answers[0], regimes: answers[1], queue: queue, now: now)
    case .prykarpattia: try PrykarpattiaParser.reading(answers[0], queue: queue)
    case .ztoe: try ZTOEParser.reading(answers[0], queue: queue)
    case .roe: try ROEParser.reading(answers[0], queue: queue)
    case .chernivtsi: try ChernivtsiParser.reading(today: answers[0], next: answers[1], group: queue)
    case .mykolaiv: try MykolaivParser.reading(schedules: answers[0], queues: answers[1], queue: queue)
    case .svitlobot: try SvitlobotParser.reading(answers[0], queue: queue)
    }
    return try OutageSchedule(reading, queue: queue, source: self, fetched: now)
  }
}
