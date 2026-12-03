import ComposableArchitecture
import SwiftUI
import VortexCore

/// "Now" on Home: the time to the next change in the header, then the current period and the next, with their times,
/// which change only at the half-hours. Small stacks them; Medium sets them side by side; Wide adds the next 12 hours.
/// Without them, it says why, as the tab.
struct OutagesHomeWidget: View {
  let store: StoreOf<OutagesFeature>
  @Environment(\.homeWidgetSize) private var size

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      header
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

  /// The queue, then the time to the next change: "Queue 5.1 · power back in 0:59", on Small, which has no room for the
  /// queue, "Power back in 0:59". Without a change to count to, the feature's name and the queue, or that it couldn't
  /// update.
  @ViewBuilder
  private var header: some View {
    if let change = store.headerChange, let queue = store.queue, let chosenOperator = store.chosenOperator {
      let left = store.now.countdown(to: change.period.start)
      let isOn = change.period.state == .on
      if size == .small {
        (isOn ? Text("Power back in \(left)", bundle: .module) : Text("Outage in \(left)", bundle: .module))
          .foregroundStyle(VortexColor.primaryText)
      } else {
        Text(chosenOperator.queues.name(queue)) + Text(verbatim: " · ")
          + (isOn ? Text("power back in \(left)", bundle: .module) : Text("outage in \(left)", bundle: .module))
          .foregroundStyle(VortexColor.primaryText)
      }
    } else {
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
      }
    }
  }

  /// The source says emergency outages are on today, so the schedule may not hold: a line says so, on Small in Next's
  /// place, as there's no room for both, on Medium and Wide under the periods.
  private var emergencyOutages: Bool {
    store.schedule?.notice(on: KyivDay(store.now))?.isEmergency == true
  }

  /// The current period and the next, each with the yellow in it while possible outages show, and on Wide the next 12
  /// hours.
  @ViewBuilder
  private var currentAndNext: some View {
    let periods = store.schedule?.periods(from: store.now) ?? []
    let (current, next) = (periods.first, periods.dropFirst().first)
    // Outside Kyiv time, the times say they're Kyiv's on a line above them: Small's header has room only for the
    // countdown, and the queue and the countdown fill Medium's.
    let kyivTime = store.readsKyivTime ? nil : Text("Kyiv time", bundle: .module)
    if size == .small {
      PeriodView(title: kyivTime, period: current, note: note(current), now: store.now, large: true)
      // At the bottom, with no spacing over the room between.
      Group {
        if emergencyOutages {
          EmergencyLine()
        } else {
          PeriodView(title: Text("Next", bundle: .module), period: next, note: note(next), now: store.now, large: false)
        }
      }
      .frame(maxHeight: .infinity, alignment: .bottomLeading)
    } else {
      if let kyivTime {
        kyivTime
          .font(.system(size: 11))
          .foregroundStyle(VortexColor.tertiaryText)
      }
      HStack(alignment: .top, spacing: 16) {
        PeriodView(title: Text("Now", bundle: .module), period: current, note: note(current), now: store.now, large: true)
          .frame(maxWidth: .infinity, alignment: .leading)
        PeriodView(title: Text("Next", bundle: .module), period: next, note: note(next), now: store.now, large: true)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      if emergencyOutages {
        EmergencyLine()
      }
      if size == .wide, let schedule = store.schedule {
        HourStrip(now: store.now) { store.state.shown(schedule.state(at: $0)) }
          .frame(maxHeight: .infinity, alignment: .bottom)
      }
    }
  }

  /// The yellow in `period`, while possible outages show.
  private func note(_ period: Period?) -> Text? {
    store.settings.showsPossibleOutages ? period?.possibleOutageNote(seenAt: store.now) : nil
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

/// A period: its state by colour and name, its times, an end on the next day named, and the note on the yellow in it.
/// Without one, the schedule doesn't say.
private struct PeriodView: View {
  let title: Text?
  let period: Period?
  let note: Text?
  let now: Date
  let large: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      if let title {
        title
          .font(.system(size: 11))
          .foregroundStyle(VortexColor.tertiaryText)
      }
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Circle()
          .fill((period?.state ?? .unknown).color)
          .frame(width: large ? 9 : 7, height: large ? 9 : 7)
        (period?.state ?? .unknown).label
          .font(.system(size: large ? 15 : 12, weight: large ? .medium : .regular))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      if let period, period.state != .unknown {
        Text(verbatim: "\(period.start.kyivClock())–\(period.end.kyivEnd(seenAt: now))")
          .font(.system(size: large ? 12 : 11).monospacedDigit())
          .foregroundStyle(VortexColor.secondaryText)
      }
      if let note {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
          Circle()
            .fill(SlotState.maybe.color)
            .frame(width: 6, height: 6)
          note
            .font(.system(size: 11).monospacedDigit())
            .foregroundStyle(VortexColor.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(.top, 2)
      }
    }
    // Its full height, never scaled down to share it with Wide's hours or the room over Small's Next.
    .fixedSize(horizontal: false, vertical: true)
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

/// The 12 hours from the current one, each its two half-hours side by side over its hour: "15:00". The current hour is
/// outlined, its passed half dimmed, and «00:00» starts the next day in secondary text.
private struct HourStrip: View {
  let now: Date
  /// A half-hour's state as drawn, by its start.
  let state: (Date) -> SlotState

  var body: some View {
    // Kyiv's clocks are whole hours off UTC, so its hours start with UTC's; the clocks' changes skip or repeat one.
    let hour = Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate / 3600).rounded(.down) * 3600)
    let radius: CGFloat = 14 / 3
    HStack(spacing: 4) {
      ForEach(0..<12, id: \.self) { index in
        let start = hour + TimeInterval(index) * 3600
        VStack(spacing: 4) {
          HStack(spacing: 1.5) {
            UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: radius)
              .fill(state(start).color)
              .opacity(index == 0 && now >= start + Kyiv.halfHour ? SlotState.passedOpacity : 1)
            UnevenRoundedRectangle(bottomTrailingRadius: radius, topTrailingRadius: radius)
              .fill(state(start + Kyiv.halfHour).color)
          }
          .frame(height: 14)
          .overlay {
            if index == 0 {
              // 2.5 pt out, and quieter than the tab's 1.5 pt.
              RoundedRectangle(cornerRadius: radius + 2.5).strokeBorder(VortexColor.primaryText, lineWidth: 1).padding(-2.5)
            }
          }
          Text(verbatim: start.kyivClock())
            .font(.system(size: 9.5).monospacedDigit())
            .foregroundStyle(
              index == 0
                ? VortexColor.primaryText : Kyiv.slot(of: start) == 0 ? VortexColor.secondaryText : VortexColor.tertiaryText
            )
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
      }
    }
  }
}
