import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// "Spiral" on Home, 2×1: today, never tomorrow, as a snail from 00:00 at the top inside, clockwise and outwards to
/// 24:00 at the top outside, with a hand on the turn that holds now and the time to the next change in its middle;
/// beside it the day's hours on, off and possibly off. Without a queue, what "Now" says.
struct OutagesSpiralWidget: View {
  let store: StoreOf<OutagesFeature>

  var body: some View {
    if store.queue == nil || store.goneQueue != nil {
      OutagesHomeWidget(store: store)
    } else {
      HStack(spacing: 14) {
        Snail(store: store)
        Totals(store: store)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .accessibilityElement(children: .combine)
    }
  }
}

/// Today's half-hours along the spiral in their colours, those passed dimmed, the hand at now, and in the hole the queue
/// and the time to the next change.
private struct Snail: View {
  let store: StoreOf<OutagesFeature>
  @Environment(\.isWindowOpen) private var isWindowOpen
  @Environment(\.reduceMotion) private var reduceMotion
  private let spiral = Spiral.standard

  var body: some View {
    let hours = store.now.kyivHours
    let slots = store.schedule?.day(KyivDay(store.now))?.slots ?? Array(repeating: .unknown, count: ScheduleDay.slotCount)
    let colors = slots.indices.map { slot in
      store.state.shown(slots[slot]).color.opacity(Spiral.hasPassed(slot, at: hours) ? SlotState.passedOpacity : 1)
    }
    Canvas { context, _ in
      for (piece, color) in zip(spiral.pieces, colors) {
        context.fill(piece, with: .color(color))
      }
    }
    .frame(width: spiral.side, height: spiral.side)
    .overlay { hand(at: hours) }
    .overlay { centre }
  }

  /// Across the turn that holds now, on a halo of the card's colour. While the window is open it blinks softly each
  /// second, drawn by SwiftUI without redrawing the widget; with Reduce Motion it stays steady.
  @ViewBuilder
  private func hand(at hours: Double) -> some View {
    let ends = spiral.hand(at: hours)
    let line = Path { path in
      path.move(to: ends.inner)
      path.addLine(to: ends.outer)
    }
    let hand = ZStack {
      line.stroke(VortexColor.dock, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
      line.stroke(VortexColor.primaryText, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
    }
    if isWindowOpen, !reduceMotion {
      hand.phaseAnimator([1, 0.2]) { content, opacity in
        content.opacity(opacity)
      } animation: { _ in
        .easeInOut(duration: 0.5)
      }
    } else {
      hand
    }
  }

  /// In the hole: the queue, then the time to the next change, or why there's none, each line's baseline set from the
  /// hole's middle.
  private var centre: some View {
    ZStack {
      if let queue = store.queue, let queues = store.chosenOperator?.queues {
        Text(queues.shortName(queue))
          .font(.system(size: 11.5, weight: .semibold))
          .foregroundStyle(VortexColor.primaryText)
          .baseline(-12)
      }
      switch store.state.spiralCentre {
      case let .countdown(change):
        label(change.period.state == .on ? Text("power back in", bundle: .module) : Text("outage in", bundle: .module))
        Text(verbatim: store.now.countdown(to: change.period.start))
          .font(.system(size: 19, weight: .medium).monospacedDigit())
          .foregroundStyle(VortexColor.primaryText)
          .baseline(22)
      case let .state(state):
        label(state == .on ? Text("power on", bundle: .module) : Text("no power", bundle: .module))
      case .noSchedule:
        label(Text("No schedule for today", bundle: .module), wraps: true)
      case .updating:
        label(Text("Updating…", bundle: .module), wraps: true)
      case .couldNotUpdate:
        label(Text("Couldn't update", bundle: .module), wraps: true)
      }
    }
    .multilineTextAlignment(.center)
    .fixedSize(horizontal: false, vertical: true)
    // As wide as the hole where a reason wraps; no taller than the line the baselines are set from.
    .frame(width: 76, height: 0)
    .position(spiral.hole)
  }

  /// The line under the queue, on one line; only a reason there's no countdown wraps.
  private func label(_ text: Text, wraps: Bool = false) -> some View {
    text
      .font(.system(size: 10))
      .foregroundStyle(VortexColor.secondaryText)
      .fixedSize(horizontal: !wraps, vertical: true)
      .baseline(3)
  }
}

extension View {
  /// Its first baseline `y` pt below the line it's aligned on.
  fileprivate func baseline(_ y: CGFloat) -> some View {
    alignmentGuide(VerticalAlignment.center) { $0[.firstTextBaseline] }
      .offset(y: y)
  }
}

/// Beside the snail: the day, today's hours on, off and possibly off, and under them whether emergency outages are on.
private struct Totals: View {
  let store: StoreOf<OutagesFeature>
  @Environment(\.locale) private var locale

  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      Text(verbatim: KyivDay(store.now).name(in: locale))
        .font(.system(size: 11.5))
        .foregroundStyle(VortexColor.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.bottom, 2)
      if let hours = store.state.todayHours {
        // While possible outages are hidden, the yellow counts as on: two rows.
        ForEach(store.settings.showsPossibleOutages ? [SlotState.on, .off, .maybe] : [.on, .off], id: \.self) { state in
          let number = (hours[state] ?? 0).formatted(.number.precision(.fractionLength(0...1)).locale(locale))
          let total = Text("\(number) h", bundle: .module)
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle()
              .fill(state.color)
              .frame(width: 8, height: 8)
              .offset(y: -1)
            total
          }
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(state.label + Text(verbatim: ", ") + total)
        }
      }
      if emergencyOutages {
        Text("Emergency outages are on", bundle: .module)
          .font(.system(size: 11))
          .foregroundStyle(VortexColor.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 4)
      }
    }
    .font(.system(size: 12).monospacedDigit())
    .foregroundStyle(VortexColor.primaryText)
  }

  /// Emergency outages are on today, by the source's notice or instead of the schedule.
  private var emergencyOutages: Bool {
    let today = KyivDay(store.now)
    return store.schedule?.notice(on: today)?.isEmergency == true || store.state.headline(today) == .emergency
  }
}
