import ComposableArchitecture
import SwiftUI
import VortexCore

/// The Power Outages tab: Today or Tomorrow, the region, operator and queue, then the day: its date, the time to the next
/// change, the operator's emergency notice, and its 24 hours.
public struct OutagesView: View {
  let store: StoreOf<OutagesFeature>

  public init(store: StoreOf<OutagesFeature>) {
    self.store = store
  }

  public var body: some View {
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

      Group {
        if let prompt {
          VStack(alignment: .leading, spacing: 10) {
            prompt
              .font(.system(size: 12.5))
              .foregroundStyle(VortexColor.secondaryText)
            if store.chosenOperator != nil {
              QueueLookupButton(store: store)
            }
          }
        } else {
          DayView(store: store)
        }
      }
      .padding(.top, 14)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .padding(.leading, 10)
    .padding(.trailing, 18)
    .padding(.bottom, 16)
  }

  /// What the person has yet to choose; nil once there is a queue to show.
  private var prompt: Text? {
    if store.region == nil {
      Text("Choose your region to see its schedule.", bundle: .module)
    } else if let chosenOperator = store.chosenOperator, let queue = store.goneQueue {
      if case .groups = chosenOperator.queues {
        Text("Group \(queue) no longer exists. Choose another.", bundle: .module)
      } else {
        Text("Queue \(queue) no longer exists. Choose another.", bundle: .module)
      }
    } else if store.chosenOperator == nil {
      Text("Choose your operator.", bundle: .module)
    } else if store.settings.queue == nil {
      Text("Choose your queue. Don't know it? The operator's page finds it by your address.", bundle: .module)
    } else {
      nil
    }
  }
}

/// The day shown: its date, then what it holds now (the time to the next change, or why there's no schedule to draw),
/// the operator's emergency notice, and its hours.
private struct DayView: View {
  let store: StoreOf<OutagesFeature>

  var body: some View {
    let isToday = store.shownDay == .today
    let date = isToday ? KyivDay(store.now) : KyivDay(store.now).next
    let day = store.schedule?.day(date)
    VStack(alignment: .leading, spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(date.start, format: Self.dateStyle)
          .font(.system(size: 12))
          .foregroundStyle(VortexColor.secondaryText)
        headline(day, isToday: isToday)
          .font(.system(size: 20, weight: .medium).monospacedDigit())
          .lineLimit(1)
          .minimumScaleFactor(0.7)
          .frame(height: 26, alignment: .leading)
      }
      if let notice = store.schedule?.notice {
        NoticeView(notice: notice)
      }
      ScheduleGrid(
        slots: day?.slots ?? Array(repeating: .unknown, count: ScheduleDay.slotCount),
        currentSlot: isToday ? Kyiv.slot(of: store.now) : nil
      )
    }
  }

  /// Today, the time to the next change; on a day without a schedule to draw, why.
  @ViewBuilder
  private func headline(_ day: ScheduleDay?, isToday: Bool) -> some View {
    switch day?.status {
    case .published, .noOutages:
      if isToday, let schedule = store.schedule {
        HStack(spacing: 8) {
          Circle()
            .fill(schedule.state(at: store.now).color)
            .frame(width: 10, height: 10)
          schedule.nextChange(after: store.now)?.text(from: store.now) ?? SlotState.unknown.label
        }
      } else {
        Text("Schedule published", bundle: .module)
          .foregroundStyle(VortexColor.secondaryText)
      }
    case .emergency:
      Text("Emergency outages instead of the schedule", bundle: .module)
    case .waiting, .unknown, nil:
      Group {
        if isToday {
          Text("No schedule for today", bundle: .module)
        } else {
          Text("Tomorrow's schedule isn't out yet", bundle: .module)
        }
      }
      .foregroundStyle(VortexColor.secondaryText)
    }
  }

  /// "Wednesday, 2 December", the Kyiv day.
  private static let dateStyle: Date.FormatStyle = {
    var style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
    style.timeZone = Kyiv.timeZone
    return style
  }()
}

/// The operator's emergency notice, word for word.
private struct NoticeView: View {
  let notice: String

  var body: some View {
    HStack(alignment: .top, spacing: 8) {
      Image(systemName: "exclamationmark.triangle")
        .font(.system(size: 11, weight: .semibold))
      Text(verbatim: notice)
        .font(.system(size: 11.5))
        .lineLimit(3)
        .fixedSize(horizontal: false, vertical: true)
        .help(Text(verbatim: notice))
    }
    .foregroundStyle(VortexColor.primaryText)
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(VortexColor.raised))
  }
}
