import Foundation
import Testing

@testable import FeatureOutages

/// Each source's real answer, recorded on 2026-12-02, read for one queue: all 48 half-hours compared to what the
/// answer says, checked by hand against its own second account where it gives one (POE's list of periods, Svitlobot's
/// `outages`, YASNO's intervals).
struct ParserTests {
  let today = KyivDay(recorded)

  @Test
  func yasnoFixtureGivesQueue3_1() throws {
    let schedule = try Source.yasno(region: 3, dso: 301).read([fixture("yasno-dnipro-301.json")], queue: "3.1", now: recorded)
    #expect(schedule.days.map(\.day) == [today, today.next])
    #expect(schedule.days[0].status == .published)
    #expect(schedule.days[0].slots.pattern == "XXX...........XXXXXXX...........XXXXXXX.........")
    #expect(schedule.days[1].status == .waiting)
    #expect(schedule.updated == isoDate("2026-12-02T09:30:05+00:00"))
    #expect(schedule.notice == nil)
  }

  @Test
  func yasnoEmergencyIsUnknownAllDay() throws {
    let schedule = try Source.yasno(region: 25, dso: 902).read([fixture("yasno-kyiv-902-emergency.json")], queue: "1.1", now: recorded)
    #expect(schedule.days.map(\.status) == [.emergency, .emergency])
    #expect(schedule.days.allSatisfy { $0.slots == Array(repeating: .unknown, count: 48) })
  }

  @Test
  func outageDataUAFixtureGivesQueue1_1AndItsNotice() throws {
    let schedule = try Source.outageDataUA(file: "kyiv-region").read([fixture("outage-data-ua-kyiv-region.json")], queue: "1.1", now: recorded)
    #expect(schedule.days.map(\.day) == [today])
    #expect(schedule.days[0].slots.pattern == ".....XXXXXXXXX.............XXXXXXXXXXXXXXX......")
    #expect(schedule.updated == Kyiv.date(dotted: "02.12.2026 11:14"))
    // Emergency outages in two raions, stabilisation outages in the others: the queue's schedule may not hold.
    #expect(schedule.notice?.text.hasPrefix("За розпорядженням НЕК Укренерго в Бучанському та Вишгородському районах") == true)
    #expect(schedule.notice?.isEmergency == true)
  }

  /// Kyiv oblast's answer with another `attention`.
  func kyivRegion(attention: Any) throws -> Data {
    var file = try #require(try JSONSerialization.jsonObject(with: fixture("outage-data-ua-kyiv-region.json")) as? [String: Any])
    file["attention"] = attention
    return try JSONSerialization.data(withJSONObject: file)
  }

  /// The operator's words say emergency outages are on while a clause of them names them and doesn't call them off:
  /// stabilisation outages alone, emergency outages called off, past commas too, and emergency repairs don't, after a
  /// comma neither; schedules called off after a comma leave them on.
  @Test(arguments: [
    ("За наказом НЕК Укренерго у Києві діють стабілізаційні відключення.", false),
    ("За командою НЕК «Укренерго» застосовано ГАВ.", true),
    ("Діють графіки аварійних відключень.", true),
    ("Застосовано екстрені відключення, графіки стабілізаційних відключень не діють.", true),
    ("Екстрені відключення скасовано. Діють графіки стабілізаційних відключень.", false),
    ("Аварійні відключення, запроваджені зранку, скасовано.", false),
    ("Графіки аварійних відключень, які діяли з 08:00, скасовано.", false),
    ("Екстрені відключення, на щастя, вже не діють.", false),
    ("Укренерго скасувало аварійні відключення", false),
    ("Замість екстрених відключень знову діють графіки стабілізаційних відключень.", false),
    ("Тривають аварійно-відновлювальні роботи.", false),
    ("Діють графіки стабілізаційних відключень, тривають аварійно-відновлювальні роботи.", false),
    ("Частину споживачів відключено, тривають аварійно-відновлювальні роботи.", false),
    ("Застосовано екстрені відключення, графіки не діють.", true),
    ("За командою Укренерго застосовано ГАВ, графіки не діють.", true),
    ("Діють аварійні відключення, черговість не застосовується.", true),
  ])
  func outageDataUANoticeIsEmergencyByItsWords(attention: String, isEmergency: Bool) throws {
    let answer = try kyivRegion(attention: ["text": "\n\(attention) "])
    let schedule = try Source.outageDataUA(file: "kyiv-region").read([answer], queue: "1.1", now: recorded)
    #expect(schedule.notice == Notice(text: attention, isEmergency: isEmergency))
  }

  /// A null `attention`, or one without words, is no notice.
  @Test
  func outageDataUAWithoutAttentionHasNoNotice() throws {
    let attentions: [Any] = [NSNull(), ["text": NSNull()], ["text": " \n"]]
    for attention in attentions {
      let schedule = try Source.outageDataUA(file: "kyiv-region").read([kyivRegion(attention: attention)], queue: "1.1", now: recorded)
      #expect(schedule.notice == nil)
    }
  }

  /// The mirror writes POE's "off, then switching" hour as "msecond", which DTEK's legend reads as on, then maybe:
  /// 08:00–08:30 would be on where POE's own table (below) has it off. In the mirror's files an m-word is maybe all hour.
  /// Poltava still reads POE first (`poltavaReadsPOEThenSvitlobotOnly`); the format is the other oblenergos' files'.
  @Test
  func oeOutageDataFixtureGivesQueue5_1() throws {
    let schedule = try Source.oeOutageData(file: "Poltavaoblenergo").read([fixture("oe-poltava.json")], queue: "5.1", now: recorded)
    #expect(schedule.days[0].slots.pattern == "............XXXX~~......XXXXXX~~....XXXXXX~~....")
    #expect(schedule.state(at: today.time(8 * 60)!) == .maybe)
    #expect(schedule.updated == Kyiv.date(dotted: "01.12.2026 19:21"))
  }

  @Test
  func poeFixtureGivesQueue5_1() throws {
    let answers = [try fixture("poe-dynamicgpv-info.html"), try fixture("poe-dynamic-unloading-info.json")]
    let schedule = try Source.poe.read(answers, queue: "5.1", now: recorded)
    #expect(schedule.days.map(\.day) == [today])
    #expect(schedule.days[0].slots.pattern == "............XXXXX~......XXXXXXX~....XXXXXX~.....")
    #expect(schedule.updated == Kyiv.date(dotted: "01.12.2026 19:21"))
    // The only regime in force is ГОП, for businesses: no emergency.
    #expect(schedule.notice == nil)
  }

  @Test
  func poeFixtureHasEverySubQueue() throws {
    let answers = [try fixture("poe-dynamicgpv-info.html"), try fixture("poe-dynamic-unloading-info.json")]
    for queue in QueueScheme.halves(6).queues {
      let schedule = try Source.poe.read(answers, queue: queue, now: recorded)
      #expect(schedule.days[0].slots.count == 48, "\(queue)")
    }
  }

  @Test
  func prykarpattiaFixtureGivesQueue1_1() throws {
    let schedule = try Source.prykarpattia.read([fixture("prykarpattia-1.1.json")], queue: "1.1", now: recorded)
    // 10:30–14:00, 17:30–20:00, and 22:00 to the day's end, written "00:00".
    #expect(schedule.days[0].slots.pattern == ".....................XXXXXXX.......XXXXX....XXXX")
    // The later of when the day was drawn up and when its change was approved.
    #expect(schedule.updated == Kyiv.date(dotted: "02.12.2026 11:33"))
  }

  @Test
  func ztoeFixtureGivesQueue1_1() throws {
    let schedule = try Source.ztoe.read([fixture("ztoe-1.1.json")], queue: "1.1", now: recorded)
    #expect(schedule.days[0].slots.pattern == "...................XXXXXXX......XXXXXXXX........")
    #expect(schedule.updated == nil)
  }

  @Test
  func roeFixtureGivesQueue1_1() throws {
    let schedule = try Source.roe.read([fixture("roe-disconnections.html")], queue: "1.1", now: recorded)
    #expect(schedule.days[0].slots.pattern == "............................XXXXXXXX............")
    // Tomorrow's cells say "Очікується".
    #expect(schedule.days[1].day == today.next)
    #expect(schedule.days[1].status == .waiting)
    #expect(schedule.updated == Kyiv.date(dotted: "02.12.2026 12:00"))
  }

  @Test
  func chernivtsiFixtureGivesGroup1() throws {
    // Before tomorrow is out, its page is today's again.
    let answers = [try fixture("chernivtsi-shutdowns.html"), try fixture("chernivtsi-shutdowns-next.html")]
    let schedule = try Source.chernivtsi.read(answers, queue: "1", now: recorded)
    #expect(schedule.days.map(\.day) == [today])
    #expect(schedule.days[0].slots.pattern == "................XXXX~.....XXXX~............XXXX~")
  }

  @Test
  func mykolaivFixtureGivesQueue1_1() throws {
    let answers = [try fixture("mykolaiv-schedule-active.json"), try fixture("mykolaiv-outage-queue-by-type-3.json")]
    let schedule = try Source.mykolaiv.read(answers, queue: "1.1", now: recorded)
    #expect(schedule.days.map(\.day) == [today])
    #expect(schedule.days[0].slots.pattern == "................~XXXX~~.......~XXXXX~.......~XXX")
    #expect(schedule.updated == isoDate("2026-12-02T09:23:00Z"))
  }

  /// The half-hours' ids, as Mykolaivoblenergo's `schedule/time-series` gives them: 1 is 00:00, 48 is 23:30.
  @Test
  func mykolaivHalfHourIdsAreTheDaysHalfHoursInOrder() throws {
    struct HalfHour: Decodable {
      let id: Int
      /// "00:30:00".
      let start: String
    }
    let halfHours = try JSONDecoder().decode([HalfHour].self, from: fixture("mykolaiv-time-series.json"))
    #expect(halfHours.map(\.id) == Array(1...48))
    #expect(halfHours.allSatisfy { Kyiv.minutes($0.start.prefix(5)) == ($0.id - 1) * 30 })
  }

  /// A day of the schedule without a row for the queue says nothing of it: unknown, never on.
  @Test
  func mykolaivDayWithoutTheQueuesRowsIsUnknown() throws {
    let schedules = #"[{"id": 209, "from": "2026-12-01T22:00:00.000000Z", "series": []}]"#
    let answers = [Data(schedules.utf8), try fixture("mykolaiv-outage-queue-by-type-3.json")]
    let schedule = try Source.mykolaiv.read(answers, queue: "1.1", now: recorded)
    #expect(schedule.days.map(\.status) == [.unknown])
    #expect(schedule.state(at: recorded) == .unknown)
  }

  /// A row of a queue the list doesn't have means the ids changed under the list: the answer isn't read.
  @Test
  func mykolaivRejectsARowOfAnUnknownQueue() throws {
    let row = #"{"time_series_id": 30, "outage_queue_id": 99, "type": "OFF"}"#
    let schedules = #"[{"id": 209, "from": "2026-12-01T22:00:00.000000Z", "series": [\#(row)]}]"#
    let answers = [Data(schedules.utf8), try fixture("mykolaiv-outage-queue-by-type-3.json")]
    #expect(throws: ScheduleError.unreadable("a queue id 99")) {
      try Source.mykolaiv.read(answers, queue: "1.1", now: recorded)
    }
  }

  @Test
  func svitlobotFixtureGivesQueue1_1() throws {
    let schedule = try Source.svitlobot(region: "poltava").read([fixture("svitlobot-poltava-1.1.json")], queue: "1.1", now: recorded)
    // The week's other days are left out; tomorrow is null, not out yet.
    #expect(schedule.days.map(\.day) == [today, today.next])
    #expect(schedule.days[0].slots.pattern == "....XX..........XXXXXX......XXXXXXXX....XXXXXXXX")
    #expect(schedule.days[1].status == .unknown)
    #expect(schedule.updated == isoDate("2026-12-01T20:49:06+02:00"))
  }

  // MARK: Mappings

  @Test
  func yasnoDefiniteIsOffAndNotPlannedIsOn() throws {
    let answer = """
      {"1.1": {"today": {"slots": [{"start": 0, "end": 60, "type": "NotPlanned"}, {"start": 60, "end": 150, "type": "Definite"},
      {"start": 150, "end": 1440, "type": "NotPlanned"}], "date": "2026-12-02T00:00:00+02:00", "status": "ScheduleApplies"},
      "tomorrow": {"slots": [], "date": "2026-12-03T00:00:00+02:00", "status": "NoOutages"}}}
      """
    let schedule = try Source.yasno(region: 3, dso: 301).read([Data(answer.utf8)], queue: "1.1", now: recorded)
    #expect(schedule.days[0].slots.pattern == "..XXX" + String(repeating: ".", count: 43))
    #expect(schedule.days[1].status == .noOutages)
    #expect(schedule.days[1].slots == Array(repeating: .on, count: 48))
  }

  /// A half-hour no interval covers says nothing: unknown, never on.
  @Test
  func yasnoUncoveredHalfHourIsUnknown() throws {
    let answer = """
      {"1.1": {"today": {"slots": [{"start": 0, "end": 60, "type": "NotPlanned"}, {"start": 90, "end": 1440, "type": "Definite"}],
      "date": "2026-12-02T00:00:00+02:00", "status": "ScheduleApplies"},
      "tomorrow": {"slots": [], "date": "2026-12-03T00:00:00+02:00", "status": "WaitingForSchedule"}}}
      """
    let schedule = try Source.yasno(region: 3, dso: 301).read([Data(answer.utf8)], queue: "1.1", now: recorded)
    #expect(schedule.days[0].slots.pattern == "..?" + String(repeating: "X", count: 45))
  }

  /// DTEK's own legend, in outage-data-ua's files: "mfirst" is maybe for the first half only. In OE_OUTAGE_DATA's, an
  /// m-word is maybe all hour.
  @Test
  func dtekHalvesAndMaybesMapToSlots() throws {
    let words = ["yes", "no", "first", "second", "maybe", "mfirst", "msecond"] + Array(repeating: "yes", count: 17)
    let hours = words.enumerated().map { #""\#($0.offset + 1)": "\#($0.element)""# }.joined(separator: ", ")
    let midnight = Int(today.start.timeIntervalSince1970)
    let answer = Data(#"{"fact": {"data": {"\#(midnight)": {"GPV2.1": {\#(hours)}}}, "update": "02.12.2026 08:00"}}"#.utf8)
    let dtek = try Source.outageDataUA(file: "kyiv-region").read([answer], queue: "2.1", now: recorded)
    #expect(dtek.days[0].slots.pattern == "..XXX..X~~~..~" + String(repeating: ".", count: 34))
    let oe = try Source.oeOutageData(file: "Lvivoblenerho").read([answer], queue: "2.1", now: recorded)
    #expect(oe.days[0].slots.pattern == "..XXX..X~~~~~~" + String(repeating: ".", count: 34))
  }

  @Test
  func poeSwitchingHalfHoursAreMaybe() throws {
    let cells = ["gpv-s1", "gpv-s2", "gpv-s3"] + Array(repeating: "gpv-s1", count: 45)
    let row = cells.map { #"<td class="gpv-c \#($0) gpv-past" title=""></td>"# }.joined()
    let page = #"""
      <div class="gpvinfodetail"> в Полтавській області <b>2 грудня 2026 року</b><br><b>з 00:00 по 23:59</b> ГПВ
      <table class="gpv-table"><tbody><tr class="gpv-first"><td class="gpv-q" title="Черга 1, підчерга 1">1.1</td>\#(row)</tr></tbody></table>
      <div style="text-align: end;font-size: 10px;">Оновлено: 1 грудня 2026 20:00</div></div>
      """#
    let schedule = try Source.poe.read([Data(page.utf8), Data("[]".utf8)], queue: "1.1", now: recorded)
    #expect(schedule.days[0].slots.pattern == ".X~" + String(repeating: ".", count: 45))
  }

  /// Today's ГАВ as the site words it, its type and its note, says emergency outages are on; yesterday's СГАВ is over,
  /// and a row's empty hour is no matter.
  @Test
  func poeEmergencyRegimeTodayIsTheNotice() throws {
    let regimes = #"""
      [{"unloaddata":"02-12-2026","beginhour":null,"unloadingtypeid":1,"unloadingtypename":"ГАВ","note":"з 08:00 по 23:59"},
       {"unloaddata":"01-12-2026","beginhour":9,"unloadingtypeid":2,"unloadingtypename":"СГАВ","note":"з 09:30 по 23:59"}]
      """#
    let schedule = try Source.poe.read([fixture("poe-dynamicgpv-info.html"), Data(regimes.utf8)], queue: "5.1", now: recorded)
    #expect(schedule.notice == Notice(text: "ГАВ з 08:00 по 23:59", isEmergency: true))
  }

  /// The regimes give only the notice: when they can't be read, POE's table shows without one.
  @Test
  func poeUnreadableRegimesAreNoNotice() throws {
    let answers = [try fixture("poe-dynamicgpv-info.html"), Data("<html>Помилка</html>".utf8)]
    let schedule = try Source.poe.read(answers, queue: "5.1", now: recorded)
    #expect(schedule.days[0].slots.pattern == "............XXXXX~......XXXXXXX~....XXXXXX~.....")
    #expect(schedule.notice == nil)
  }

  @Test
  func poeEmptyPageIsNoScheduleToday() throws {
    let schedule = try Source.poe.read([Data(), Data("[]".utf8)], queue: "5.1", now: recorded)
    #expect(schedule.days.map(\.status) == [.unknown])
  }

  @Test
  func svitlobotCodesMapToHalves() throws {
    let hours = ["0", "1", "2", "3", "null"] + Array(repeating: "0", count: 19)
    let answer = #"{"group": "1.1", "days": [{"date": "2026-12-02", "slots": [\#(hours.joined(separator: ", "))]}]}"#
    let schedule = try Source.svitlobot(region: "poltava").read([Data(answer.utf8)], queue: "1.1", now: recorded)
    #expect(schedule.days[0].slots.pattern == "..XXX..X??" + String(repeating: ".", count: 38))
  }
}
