import ComposableArchitecture
import SwiftUI
import VortexCore

/// The Power Outages tab: Today or Tomorrow, the region, operator and queue, then the day: its date, the time to the next
/// change, the source's notice, its 24 hours, and under them when the schedule was updated, its source and
/// the disclaimer.
struct OutagesView: View {
  let store: StoreOf<OutagesFeature>
  @Environment(\.isWindowOpen) private var isWindowOpen

  init(store: StoreOf<OutagesFeature>) {
    self.store = store
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text("Power Outages", bundle: .module)
          .font(.system(size: 13, weight: .semibold))
        Spacer()
        SegmentedPicker(
          selection: Binding(get: { store.shownDay }, set: { store.send(.dayChosen($0)) }),
          options: OutagesFeature.ShownDay.allCases
        ) { day in
          switch day {
          case .today: Text("Today", bundle: .module)
          case .tomorrow: Text("Tomorrow", bundle: .module)
          }
        }
        .frame(width: 180)
      }
      .frame(height: VortexMetrics.headerHeight)

      HStack(spacing: 8) {
        RegionPicker(store: store)
          .fixedSize()
        // The operators' names are long: in Dnipropetrovsk Oblast, the one place with two, the name may be cut short.
        OperatorPicker(store: store)
          .frame(maxWidth: 220)
        QueueMenu(store: store)
      }

      VStack(alignment: .leading, spacing: 10) {
        if let prompt {
          prompt
            .font(.system(size: 12.5))
            .foregroundStyle(VortexColor.secondaryText)
          if store.chosenOperator != nil {
            QueueLookupButton(store: store)
          }
        } else {
          // The day takes the height the footer leaves, its hours growing into it, and the footer stays at the bottom.
          DayView(store: store)
            .frame(maxHeight: .infinity, alignment: .top)
          ScheduleFooter(store: store)
        }
      }
      .padding(.top, 10)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .padding(.leading, 10)
    .padding(.trailing, 18)
    .padding(.bottom, 16)
    // Links in the text open through the feature, in the browser.
    .environment(\.openURL, OpenURLAction { url in
      store.send(.linkTapped(url))
      return .handled
    })
    .task(id: isWindowOpen) {
      if isWindowOpen { store.send(.tabShown) }
    }
  }

  /// What the person has yet to choose; nil once there is a queue to show.
  private var prompt: Text? {
    if store.region == nil {
      Text("Choose your region to see its schedule.", bundle: .module)
    } else if let chosenOperator = store.chosenOperator, let queue = store.goneQueue {
      chosenOperator.queues.gone(queue)
    } else if store.chosenOperator == nil {
      Text("Choose your operator.", bundle: .module)
    } else if store.settings.queue == nil {
      Text("Choose your queue. Don't know it? Find it on the operator's page.", bundle: .module)
    } else {
      nil
    }
  }
}

/// The day shown: its date, then what it holds now (the time to the next change, or why there's no schedule to draw),
/// the source's notice, and its hours.
private struct DayView: View {
  let store: StoreOf<OutagesFeature>
  @Environment(\.locale) private var locale

  var body: some View {
    let isToday = store.shownDay == .today
    let date = isToday ? KyivDay(store.now) : KyivDay(store.now).next
    let day = store.schedule?.day(date)
    let name = date.formatted(Self.dateStyle.locale(locale))
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 2) {
        Group {
          if store.readsKyivTime {
            Text(verbatim: name)
          } else {
            Text(verbatim: name) + Text(verbatim: " · ") + Text("Kyiv time", bundle: .module)
          }
        }
        .font(.system(size: 12))
        .foregroundStyle(VortexColor.secondaryText)
        headline(date, isToday: isToday)
          .font(.system(size: 20, weight: .medium).monospacedDigit())
          .lineLimit(1)
          .minimumScaleFactor(0.7)
          .frame(height: 26, alignment: .leading)
      }
      if let notice = store.schedule?.notice(on: date) {
        NoticeView(notice: notice)
      }
      ScheduleGrid(
        slots: (day?.slots ?? Array(repeating: .unknown, count: ScheduleDay.slotCount)).map(store.state.shown),
        currentSlot: isToday ? Kyiv.slot(of: store.now) : nil
      )
    }
  }

  /// Today, the time to the next change, by the current half-hour's colour, the yellow's too; on a day without a schedule
  /// to draw, why.
  @ViewBuilder
  private func headline(_ date: KyivDay, isToday: Bool) -> some View {
    switch store.state.headline(date) {
    case .schedule:
      if isToday, let schedule = store.schedule {
        HStack(spacing: 8) {
          Circle()
            .fill(store.state.shown(schedule.state(at: store.now)).color)
            .frame(width: 10, height: 10)
          schedule.nextChange(after: store.now)?.text(from: store.now, showsPossibly: store.settings.showsPossibleOutages)
            ?? SlotState.unknown.label
        }
      } else {
        Text("Schedule published", bundle: .module)
          .foregroundStyle(VortexColor.secondaryText)
      }
    case .emergency:
      Text("Emergency outages instead of the schedule", bundle: .module)
    case .noSchedule:
      Group {
        if isToday {
          Text("No schedule for today", bundle: .module)
        } else {
          Text("Tomorrow's schedule isn't out yet", bundle: .module)
        }
      }
      .foregroundStyle(VortexColor.secondaryText)
    case .updating:
      Text("Updating…", bundle: .module)
        .foregroundStyle(VortexColor.secondaryText)
    case .couldNotUpdate:
      Text("Couldn't update", bundle: .module)
        .foregroundStyle(VortexColor.secondaryText)
    }
  }

  /// "Wednesday, 2 December", starting the line: `KyivDay.formatted` reads it on Kyiv's calendar.
  private static let dateStyle: Date.FormatStyle = {
    var style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
    style.capitalizationContext = .beginningOfSentence
    return style
  }()
}

/// The source's notice, word for word; when it says emergency outages are on, a line above it says so, as the queue's
/// schedule may not hold.
private struct NoticeView: View {
  let notice: Notice

  var body: some View {
    HStack(alignment: .top, spacing: 8) {
      Image(systemName: "exclamationmark.triangle")
        .font(.system(size: 11, weight: .semibold))
      VStack(alignment: .leading, spacing: 2) {
        if notice.isEmergency {
          Text("Emergency outages are on. The schedule may not hold.", bundle: .module)
            .font(.system(size: 12, weight: .semibold))
            .fixedSize(horizontal: false, vertical: true)
        }
        Text(verbatim: notice.text)
          .font(.system(size: 11.5))
          .foregroundStyle(notice.isEmergency ? VortexColor.secondaryText : VortexColor.primaryText)
          .lineLimit(3)
          .fixedSize(horizontal: false, vertical: true)
          .help(Text(verbatim: notice.text))
      }
    }
    .foregroundStyle(VortexColor.primaryText)
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(VortexColor.raised))
  }
}

/// Under the schedule: when it was last updated, the source it came from with what that source asks of its users, and
/// the disclaimer with the operator's own schedule.
private struct ScheduleFooter: View {
  let store: StoreOf<OutagesFeature>

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      if let schedule = store.schedule {
        updated(schedule) + (store.keepsStaleSchedule ? Text(verbatim: " · ") + Text("Couldn't update", bundle: .module) : Text(verbatim: ""))
          + Text(verbatim: " · ") + credit(schedule.source)
      }
      if let chosenOperator = store.chosenOperator, let host = chosenOperator.schedulePage.host() {
        Text("Schedules come from open sources and may be inaccurate or out of date. The official schedule is on", bundle: .module)
          + Text(verbatim: " ") + link(host.hasPrefix("www.") ? String(host.dropFirst(4)) : host, chosenOperator.schedulePage)
          + Text(verbatim: ".")
      }
    }
    .font(.system(size: 11))
    .foregroundStyle(VortexColor.tertiaryText)
    .tint(VortexColor.secondaryText)
    .fixedSize(horizontal: false, vertical: true)
  }

  /// "Updated 5 min ago", by the operator's own stamp, or by when it came if that was earlier or the source has none.
  private func updated(_ schedule: OutageSchedule) -> Text {
    let date = schedule.updated ?? schedule.fetched
    return store.now.timeIntervalSince(date) < 60
      ? Text("Updated just now", bundle: .module)
      : Text("Updated \(Text(age: date, now: store.now)) ago", bundle: .module)
  }

  /// "Source: YASNO", and what a mirror asks: outage-data-ua that a schedule isn't power, OE_OUTAGE_DATA its chat for
  /// errors, Svitlobot its licence.
  private func credit(_ source: Source) -> Text {
    let credit = Text("Source:", bundle: .module) + Text(verbatim: " ") + link(source.name, source.page)
    return switch source {
    case .outageDataUA:
      credit + Text(verbatim: ", ") + Text("a schedule doesn't confirm there's power", bundle: .module)
    case .oeOutageData:
      credit + Text(verbatim: ", ") + Text("report errors at", bundle: .module) + Text(verbatim: " ")
        + link("t.me/OUTAGE_CHAT", URL(string: "https://t.me/OUTAGE_CHAT")!)
    case .svitlobot:
      credit + Text(verbatim: " (CC BY 4.0)")
    default:
      credit
    }
  }

  /// A link in the text, underlined, opened through the feature (`openURL` above).
  private func link(_ name: String, _ url: URL) -> Text {
    var text = AttributedString(name)
    text.link = url
    text.underlineStyle = .single
    return Text(text)
  }
}
