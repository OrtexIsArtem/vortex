#if DEBUG
  import ComposableArchitecture
  import SwiftUI
  import VortexCore

  extension OutagesFeature.State {
    /// 2 December 2026, 12:20 in Kyiv.
    static let previewNow = KyivDay(year: 2026, month: 12, day: 2)!.time(12 * 60 + 20)!

    /// The queue chosen, with the schedule its operator's first source gave at `previewNow`, on a settings file of its
    /// own, so previews don't share one.
    static func preview(
      region: String = "poltava", queue: String = "5.1", days: [ScheduleDay]?, notice: Notice? = nil,
      shownDay: OutagesFeature.ShownDay = .today
    ) -> Self {
      let chosen = Region.all.first { $0.id == region }!
      var settings = OutagesSettings()
      settings.region = region
      settings.operatorID = chosen.operators[0].id
      settings.queue = queue
      var state = Self()
      state.$settings = Shared(value: settings)
      state.now = previewNow
      state.shownDay = shownDay
      state.schedule = days.flatMap {
        try? OutageSchedule(
          Reading(days: $0, updated: previewNow - 3 * 3600, notice: notice),
          queue: queue, source: chosen.operators[0].sources[0], fetched: previewNow
        )
      }
      return state
    }

    /// Poltava's queue 5.1 as Poltavaoblenergo published it for 2 December 2026, and tomorrow not out yet.
    static var previewPublished: Self {
      let pattern = "............XXXXX~......XXXXXXX~....XXXXXX~....."
      return .preview(days: [
        ScheduleDay(KyivDay(previewNow), .published, slots: [SlotState](pattern: pattern)),
        ScheduleDay(KyivDay(previewNow).next, .waiting),
      ])
    }

    /// Kyiv oblast's queue 1.1 on 2 December 2026, under the operator's notice of emergency outages in two raions.
    static var previewEmergencyNotice: Self {
      .preview(
        region: "kyiv-oblast", queue: "1.1",
        days: [
          ScheduleDay(
            KyivDay(previewNow), .published,
            slots: [SlotState](pattern: "....~XXXXXXXX..........XXXXXXXXXXXXXX...........")
          ),
        ],
        notice: Notice(
          text: "За розпорядженням НЕК Укренерго в Бучанському та Вишгородському районах застосовуються екстрені відключення.\nВ інших районах діють графіки стабілізаційних відключень.",
          isEmergency: true
        )
      )
    }
  }

  @MainActor
  private func store(_ state: OutagesFeature.State) -> StoreOf<OutagesFeature> {
    Store(initialState: state) { OutagesFeature() }
  }

  @MainActor
  private func tab(_ state: OutagesFeature.State) -> some View {
    OutagesView(store: store(state))
      .frame(width: 624, height: 440)
      .background(VortexColor.windowBackground)
  }

  #Preview("Tab, published") {
    tab(.previewPublished)
  }

  #Preview("Tab, tomorrow not out yet") {
    tab(.preview(days: OutagesFeature.State.previewPublished.schedule!.days, shownDay: .tomorrow))
  }

  #Preview("Tab, no schedule") {
    tab(.preview(days: nil))
  }

  #Preview("Tab, emergency") {
    let today = KyivDay(OutagesFeature.State.previewNow)
    return tab(.preview(region: "kyiv", queue: "1.1", days: [ScheduleDay(today, .emergency), ScheduleDay(today.next, .emergency)]))
  }

  #Preview("Tab, emergency notice") {
    tab(.previewEmergencyNotice)
  }

  #Preview("Tab, queue gone") {
    tab(.preview(region: "dnipropetrovsk", queue: "5.2", days: nil))
  }

  #Preview("Widget, Small") {
    HomeWidgetPreview(widget(.previewPublished), size: .small)
  }

  #Preview("Widget, Medium") {
    HomeWidgetPreview(widget(.previewPublished), size: .medium)
  }

  #Preview("Widget, Wide") {
    HomeWidgetPreview(widget(.previewPublished), size: .wide)
  }

  #Preview("Widget, Small, emergency notice") {
    HomeWidgetPreview(widget(.previewEmergencyNotice), size: .small)
  }

  #Preview("Widget, Wide, emergency notice") {
    HomeWidgetPreview(widget(.previewEmergencyNotice), size: .wide)
  }

  #Preview("Widget, no queue") {
    HomeWidgetPreview(widget(OutagesFeature.State()), size: .medium)
  }

  #Preview("Spiral") {
    HomeWidgetPreview(spiral(.previewPublished), size: .medium)
  }

  #Preview("Spiral, emergency notice") {
    HomeWidgetPreview(spiral(.previewEmergencyNotice), size: .medium)
  }

  #Preview("Spiral, no schedule") {
    HomeWidgetPreview(spiral(.preview(days: nil)), size: .medium)
  }

  #Preview("Settings") {
    OutagesSettingsView(store: store(.previewPublished))
      .frame(width: 480)
      .padding()
  }

  @MainActor
  private func widget(_ state: OutagesFeature.State) -> HomeWidget {
    HomeWidget(
      id: "outages.now", feature: OutagesModule.id, title: OutagesModule.title, place: .grid([.small, .medium, .wide]),
      view: OutagesHomeWidget(store: store(state))
    )
  }

  @MainActor
  private func spiral(_ state: OutagesFeature.State) -> HomeWidget {
    HomeWidget(
      id: "outages.spiral", feature: OutagesModule.id, title: OutagesModule.title, place: .grid([.medium]),
      view: OutagesSpiralWidget(store: store(state))
    )
  }
#endif
