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
        // Shrunk only as it must, never cut: «Графіки відключень», a little wider than Small, to 95 %, the longest
        // countdown, «Вимкнуть через 23:59», to about 82 %.
        .minimumScaleFactor(0.8)

      switch store.prompt {
      case nil:
        CurrentAndNext(store: store)
      case .regionAndQueue?:
        prompt(Text("Choose your region and queue in Power Outages.", bundle: .module))
      case .queue?:
        prompt(Text("Choose your queue in Power Outages.", bundle: .module))
      case let .anotherQueue(queue)?:
        if let chosenOperator = store.chosenOperator {
          prompt(chosenOperator.queues.gone(queue))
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

  /// What the person has to choose first.
  private func prompt(_ text: Text) -> some View {
    text
      .font(.system(size: 11.5))
      .foregroundStyle(VortexColor.tertiaryText)
  }
}

/// The current period and the next, each with the yellow in it while possible outages show, or why there are none, in
/// the tab's words (`State.whyNoPeriods`): under "Now"'s header, on Small one over the other, on Medium and Wide side by
/// side, Wide with the next 12 hours under them; beside the snail, one over the other in smaller type.
struct CurrentAndNext: View {
  let store: StoreOf<OutagesFeature>
  /// Beside the snail: Now over Next, in smaller type.
  var isCompact = false
  @Environment(\.homeWidgetSize) private var widgetSize

  var body: some View {
    if let why = store.state.whyNoPeriods {
      status(why.text, why == .emergency ? VortexColor.primaryText : VortexColor.secondaryText)
    } else {
      periods
    }
  }

  @ViewBuilder
  private var periods: some View {
    let ahead = store.schedule?.periods(from: store.now) ?? []
    let (current, next) = (ahead.first, ahead.dropFirst().first)
    // Outside Kyiv time, the times say they're Kyiv's: on Small in the current period's title, as its header has room
    // only for the countdown; elsewhere on a line above them, as the queue and the countdown fill Medium's.
    let kyivTime = store.readsKyivTime ? nil : Text("Kyiv time", bundle: .module)
    if widgetSize == .small {
      periodView(kyivTime, current, .large)
      // At the bottom, with no spacing over the room between; the emergency line in its place, as there's no room for
      // both.
      Group {
        if emergencyOutages {
          emergencyLine
        } else {
          periodView(Text("Next", bundle: .module), next, .small)
        }
      }
      .frame(maxHeight: .infinity, alignment: .bottomLeading)
    } else {
      if let kyivTime {
        kyivTime
          .font(.system(size: isCompact ? 10 : 11))
          .foregroundStyle(VortexColor.tertiaryText)
      }
      let layout = isCompact
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
        : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
      layout {
        periodView(Text("Now", bundle: .module), current, isCompact ? .compact : .large)
          .frame(maxWidth: .infinity, alignment: .leading)
        periodView(Text("Next", bundle: .module), next, isCompact ? .compact : .large)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      if emergencyOutages {
        emergencyLine
      }
      if widgetSize == .wide, let schedule = store.schedule {
        HourStrip(now: store.now) { store.state.shown(schedule.state(at: $0)) }
          .frame(maxHeight: .infinity, alignment: .bottom)
      }
    }
  }

  /// `period` under `title`, with the yellow in it while possible outages show.
  private func periodView(_ title: Text?, _ period: Period?, _ size: PeriodView.Size) -> PeriodView {
    let note = store.settings.showsPossibleOutages ? period?.possibleOutageNote(seenAt: store.now) : nil
    return PeriodView(title: title, period: period, note: note, now: store.now, size: size)
  }

  /// The source says emergency outages are on today, so the schedule may not hold.
  private var emergencyOutages: Bool {
    store.schedule?.notice(on: KyivDay(store.now))?.isEmergency == true
  }

  /// "Emergency outages are on", as the source says, in red to catch the eye. Two lines on Small and beside the snail.
  private var emergencyLine: some View {
    Text("Emergency outages are on", bundle: .module)
      .font(isCompact ? .system(size: 10) : .system(size: 12, weight: .medium))
      .foregroundStyle(Color(nsColor: .systemRed))
      .fixedSize(horizontal: false, vertical: true)
  }

  /// Why there are no periods to show, in the tab's words, as large as a period's state.
  private func status(_ text: Text, _ color: Color) -> some View {
    text
      .font(.system(size: isCompact ? 13 : 15, weight: .medium))
      .foregroundStyle(color)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// A period: its state by colour and name, its times, an end on the next day named, and the note on the yellow in it.
/// Without one, the schedule doesn't say.
private struct PeriodView: View {
  /// How large it's drawn where it shows: Medium's and Wide's columns and Small's current period; Small's Next, under
  /// it; the snail's column, so narrow that the note wraps rather than shrinks.
  struct Size {
    var title: CGFloat = 11
    var dot: CGFloat
    var state: Font
    var times: CGFloat
    var note: CGFloat = 11
    var noteDot: CGFloat = 6
    /// The note takes as many lines as it needs.
    var noteWraps = false
    var spacing: CGFloat = 3

    static let large = Size(dot: 9, state: .system(size: 15, weight: .medium), times: 12)
    static let small = Size(dot: 7, state: .system(size: 12), times: 11)
    static let compact = Size(
      title: 10, dot: 7, state: .system(size: 13, weight: .medium), times: 11, note: 10, noteDot: 5, noteWraps: true,
      spacing: 1.5
    )
  }

  let title: Text?
  let period: Period?
  let note: Text?
  let now: Date
  let size: Size

  var body: some View {
    VStack(alignment: .leading, spacing: size.spacing) {
      if let title {
        title
          .font(.system(size: size.title))
          .foregroundStyle(VortexColor.tertiaryText)
      }
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Circle()
          .fill((period?.state ?? .unknown).color)
          .frame(width: size.dot, height: size.dot)
        (period?.state ?? .unknown).label
          .font(size.state)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      if let period, period.state != .unknown {
        Text(verbatim: "\(period.start.kyivClock())–\(period.end.kyivEnd(seenAt: now))")
          .font(.system(size: size.times).monospacedDigit())
          .foregroundStyle(VortexColor.secondaryText)
      }
      if let note {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
          Circle()
            .fill(SlotState.maybe.color)
            .frame(width: size.noteDot, height: size.noteDot)
          lines(of: note)
            .foregroundStyle(VortexColor.secondaryText)
        }
        .padding(.top, 2)
      }
    }
    // Its full height, never scaled down to share it with Wide's hours or the room over Small's Next.
    .fixedSize(horizontal: false, vertical: true)
  }

  /// The note on one line, at 90 % if it must, else on two, as "possible outage 14:00–14:30" is wider than Small's and
  /// Medium's columns; beside the snail, on as many as it takes.
  @ViewBuilder
  private func lines(of note: Text) -> some View {
    let font = Font.system(size: size.note).monospacedDigit()
    if size.noteWraps {
      note.font(font)
    } else {
      ViewThatFits(in: .horizontal) {
        note.font(font)
        note.font(.system(size: size.note * 0.9).monospacedDigit())
        note.font(font).lineLimit(2).minimumScaleFactor(0.8)
      }
    }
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

extension OutagesFeature.State {
  /// The widgets' sample in Home's editor: Kyiv's queue 3.1 at 12:20, the power on till 13:00, on a day of three
  /// outages with the switching after two of them. Its settings are its own, never the person's, and its store does
  /// nothing: no round, no clock.
  static var sample: Self {
    var settings = OutagesSettings()
    settings.region = "kyiv"
    settings.operatorID = "dtek-kyiv"
    settings.queue = "3.1"
    var state = Self(settings: Shared(value: settings))
    let today = KyivDay(year: 2026, month: 12, day: 2)!
    state.now = today.time(12 * 60 + 20)!
    let day = ScheduleDay(today, .published, slots: [SlotState](pattern: "............XXXXXX~.......XXXXXXX~......XXXXXX.."))
    if let source = state.chosenOperator?.sources.first {
      state.schedule = try? OutageSchedule(
        Reading(days: [day], updated: state.now - 3 * 3600), queue: "3.1", source: source, fetched: state.now
      )
    }
    state.lastRound = .updated
    return state
  }
}
