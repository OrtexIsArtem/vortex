import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// "Spiral" on Home, 2×1: today, never tomorrow, on `Spiral`'s snail, from 00:00 at the top inside, clockwise and
/// outwards to 24:00 at the top outside.
/// - Each half-hour is in its colour, as the tab's grid draws it; those passed are dimmed.
/// - A hand crosses the turn that holds now, blinking each second while the window is open, steady with Reduce Motion.
/// - In the middle, the queue over what `State.spiralCentre` says: the time to the change "Now"'s header counts down
///   to; with none known ahead, the state now, as "Now"'s current period names it; or why there are no periods, in
///   "Now"'s words.
/// - Beside it, Now over Next, as "Now" shows them.
/// - Without a queue, or with a gone one, it shows what "Now" shows: what to choose (`State.prompt`).
struct OutagesSpiralWidget: View {
  let store: StoreOf<OutagesFeature>

  var body: some View {
    if store.prompt != nil {
      OutagesHomeWidget(store: store)
    } else {
      HStack(spacing: 12) {
        Snail(store: store)
        VStack(alignment: .leading, spacing: 8) {
          CurrentAndNext(store: store, isCompact: true)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      // The snail stays put: a column taller than it, with every line it can have, spills evenly into the card's
      // margins.
      .frame(height: Spiral.standard.side)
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
      case .state(.on):
        label(Text("power on", bundle: .module))
      case .state(.off):
        label(Text("no power", bundle: .module))
      case let .state(state):
        // Now without a schedule, as "Now"'s current period says it.
        label(state.label, wraps: true)
      case let .why(headline):
        label(headline.text, wraps: true)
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
