import ComposableArchitecture
import SwiftUI
import VortexCore

/// The schedule on Home: the current period and the next, with their times, which change only at the half-hours. Small
/// stacks them; Medium sets them side by side; Wide adds today's 48 half-hours. Without them, it says why, as the tab.
struct OutagesHomeWidget: View {
  let store: StoreOf<OutagesFeature>
  @Environment(\.homeWidgetSize) private var size

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        // A stale schedule stays, and the name's line says it couldn't update: Small has no room for another.
        if store.keepsStaleSchedule {
          Text("Couldn't update", bundle: .module)
        } else {
          Text("Power Outages", bundle: .module)
        }
        // Small has room only for the name.
        if size != .small, store.goneQueue == nil, let queue = store.queue, let chosenOperator = store.chosenOperator {
          Text(chosenOperator.queues.name(queue))
            .foregroundStyle(VortexColor.tertiaryText)
        }
        // Wide's half-hours leave no room for it under the periods once a Mac outside Kyiv time adds its own line, and
        // its header has the width.
        if size == .wide, emergencyOutages {
          Spacer(minLength: 12)
          EmergencyLine()
        }
      }
      .font(.system(size: 12))
      .foregroundStyle(VortexColor.secondaryText)
      .lineLimit(1)
      // «Графіки відключень» is a little wider than Small.
      .minimumScaleFactor(0.9)

      if let chosenOperator = store.chosenOperator, let queue = store.goneQueue {
        prompt(chosenOperator.queues.gone(queue))
      } else if store.queue == nil {
        prompt(Text("Choose your queue in Power Outages.", bundle: .module))
      } else {
        switch store.state.headline(KyivDay(store.now)) {
        case .schedule, .noSchedule:
          currentAndNext
        case .emergency:
          status(Text("Emergency outages instead of the schedule", bundle: .module), VortexColor.primaryText)
        case .updating:
          status(Text("Updating…", bundle: .module), VortexColor.secondaryText)
        case .couldNotUpdate:
          status(Text("Couldn't update", bundle: .module), VortexColor.secondaryText)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  /// The source says emergency outages are on today, so the schedule may not hold: a line says so, on Small in Next's
  /// place, as there's no room for both, on Medium under the periods, on Wide in the header.
  private var emergencyOutages: Bool {
    store.schedule?.notice(on: KyivDay(store.now))?.isEmergency == true
  }

  /// The current period and the next, and on Wide today's half-hours.
  @ViewBuilder
  private var currentAndNext: some View {
    let periods = store.schedule?.periods(from: store.now) ?? []
    // Outside Kyiv time, the times say they're Kyiv's on a line above them: Small's header has room only for the name,
    // and «Графіки відключень» and the queue fill Medium's.
    let kyivTime = store.readsKyivTime ? nil : Text("Kyiv time", bundle: .module)
    if size == .small {
      PeriodView(title: kyivTime, period: periods.first, now: store.now, large: true)
      Spacer(minLength: 0)
      if emergencyOutages {
        EmergencyLine()
      } else {
        PeriodView(title: Text("Next", bundle: .module), period: periods.dropFirst().first, now: store.now, large: false)
      }
    } else {
      if let kyivTime {
        kyivTime
          .font(.system(size: 11))
          .foregroundStyle(VortexColor.tertiaryText)
      }
      HStack(alignment: .top, spacing: 16) {
        PeriodView(title: Text("Now", bundle: .module), period: periods.first, now: store.now, large: true)
          .frame(maxWidth: .infinity, alignment: .leading)
        PeriodView(title: Text("Next", bundle: .module), period: periods.dropFirst().first, now: store.now, large: true)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      if size == .medium, emergencyOutages {
        EmergencyLine()
      }
      Spacer(minLength: 0)
      if size == .wide {
        DayStrip(
          slots: store.schedule?.day(KyivDay(store.now))?.slots ?? Array(repeating: .unknown, count: ScheduleDay.slotCount),
          currentSlot: Kyiv.slot(of: store.now)
        )
      }
    }
  }

  /// Why there are no periods to show, in the tab's words, as large as the current period.
  private func status(_ text: Text, _ color: Color) -> some View {
    text
      .font(.system(size: 15, weight: .medium))
      .foregroundStyle(color)
      .fixedSize(horizontal: false, vertical: true)
  }

  /// What the person has to choose first.
  private func prompt(_ text: Text) -> some View {
    text
      .font(.system(size: 11.5))
      .foregroundStyle(VortexColor.tertiaryText)
  }
}

/// A period: its state by colour and name, and its times, an end on the next day named. Without one, the schedule
/// doesn't say.
private struct PeriodView: View {
  let title: Text?
  let period: Period?
  let now: Date
  let large: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      if let title {
        title
          .font(.system(size: 11))
          .foregroundStyle(VortexColor.tertiaryText)
      }
      // Maybe's name, «Світла може не бути», is too long for one line even scaled: it takes two, the dot by the first.
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Circle()
          .fill((period?.state ?? .unknown).color)
          .frame(width: large ? 9 : 7, height: large ? 9 : 7)
        (period?.state ?? .unknown).label
          .font(.system(size: large ? 15 : 12, weight: large ? .medium : .regular))
          .lineLimit(period?.state == .maybe ? 2 : 1)
          .minimumScaleFactor(0.8)
          .fixedSize(horizontal: false, vertical: true)
      }
      if let period, period.state != .unknown {
        Text(verbatim: "\(period.start.kyivClock())–\(period.end.kyivEnd(seenAt: now))")
          .font(.system(size: large ? 12 : 11).monospacedDigit())
          .foregroundStyle(VortexColor.secondaryText)
      }
    }
  }
}

/// "Emergency outages are on", as the source says: the queue's schedule may not hold. Two lines on Small.
private struct EmergencyLine: View {
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 5) {
      Image(systemName: "exclamationmark.triangle")
        .font(.system(size: 10.5, weight: .semibold))
      Text("Emergency outages are on", bundle: .module)
        .font(.system(size: 12, weight: .medium))
        .fixedSize(horizontal: false, vertical: true)
    }
    .foregroundStyle(VortexColor.primaryText)
  }
}

/// Today's 48 half-hours in a row, the past ones dimmed and the current one marked, with the hours 00, 06, 12, 18 and 24
/// under it.
private struct DayStrip: View {
  let slots: [SlotState]
  let currentSlot: Int

  var body: some View {
    VStack(spacing: 3) {
      HStack(spacing: 1) {
        ForEach(slots.indices, id: \.self) { slot in
          Rectangle()
            .fill(slots[slot].color)
            .opacity(slot < currentSlot ? 0.45 : 1)
        }
      }
      .frame(height: 12)
      .clipShape(RoundedRectangle(cornerRadius: 3))
      .overlay(alignment: .leading) {
        GeometryReader { proxy in
          Rectangle()
            .fill(VortexColor.primaryText)
            .frame(width: 2, height: 16)
            .offset(x: proxy.size.width * CGFloat(currentSlot) / CGFloat(slots.count), y: -2)
        }
      }
      HStack {
        ForEach([0, 6, 12, 18, 24], id: \.self) { hour in
          Text(verbatim: String(format: "%02ld", hour))
          if hour < 24 { Spacer(minLength: 0) }
        }
      }
      .font(.system(size: 9.5).monospacedDigit())
      .foregroundStyle(VortexColor.tertiaryText)
    }
  }
}
