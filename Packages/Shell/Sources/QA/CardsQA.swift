#if DEBUG
  import ComposableArchitecture
  import Foundation
  import VortexCore
  import VortexPlatform

  /// Cards and lines of news at the closed notch in a QA run: the samples stand for a feature that asks and tells, the
  /// `card` command for it and for the person. Their panel opens off the displays without animation, as the window does.
  @MainActor
  enum CardsQA {
    static func install(store: StoreOf<NotchCardsFeature>) {
      QA.registerWindow(id: "card", mode: { store.open == nil ? store.openLine.map { _ in "line" } : "card" }) {
        CardController.shared.qaPanel
      }
      QA.registerState(section: "cards") { State(store.state) }
      QA.register(command: "card") { arguments in try perform(arguments, store: store) }
      // What a feature hears of its cards and lines goes to the run's log.
      @Dependency(\.notchCardClient) var notchCards
      let answers = notchCards.answers(CardSamples.feature)
      Task {
        for await answer in answers {
          // The person's own words stay out of every log.
          switch answer {
          case let .wrote(card, text): QA.log("cards", "wrote \(text.count) letters on \(card)")
          case let .chose(card, rows, text): QA.log("cards", "chose \(rows) and \(text?.count ?? 0) letters on \(card)")
          default: QA.log("cards", "\(answer)")
          }
        }
      }
    }

    /// `card sample=<1–12>`, `card line=a|b`: a sample comes, anew if it is there; `card remove=<1–12>|a|b`: its feature
    /// takes it back; `card press=<button or row id>|hide|previous|next|line`: a click on what shows, a line being one
    /// button; `card press=read`: a box that scrolls was read to its end; `card write=<text>`: typed into the line that
    /// `press=write` has opened and then sends, `press=back` leaves it, and `press=copy` takes words that nobody takes any more;
    /// `card pointer=in|out`: the pointer is on what is out, or where the next would stand, or away from both; `card
    /// point=<x>,<y>`: it rests there, from the card's top left corner, as on a row whose sample is to show.
    static func perform(_ arguments: [String: String], store: StoreOf<NotchCardsFeature>) throws {
      let cards = CardSamples.cards.map(\.id)
      let lines = CardSamples.lines.map(\.id)
      if let id = arguments["sample"], cards.contains(id) {
        CardSamples.show(id)
      } else if let id = arguments["line"], lines.contains(id) {
        CardSamples.show(id)
      } else if let id = arguments["remove"], (cards + lines).contains(id) {
        CardSamples.takeBack(id)
      } else if let control = arguments["press"] {
        store.send(try press(control, in: store.state))
      } else if let text = arguments["write"] {
        guard let line = CardController.shared.qaPanel?.firstResponder as? CardTextView.Line, store.isWriting else {
          throw QAError("no line to write in: card press=write opens it")
        }
        line.insertText(text, replacementRange: line.selectedRange())
      } else if let place = arguments["pointer"], ["in", "out"].contains(place) {
        CardController.shared.qaMovePointer(isInPlace: place == "in")
      } else if let place = arguments["point"]?.split(separator: ",").compactMap({ Double($0) }), place.count == 2 {
        CardController.shared.qaPoint(at: CGPoint(x: place[0], y: place[1]))
      } else {
        throw QAError(
          "card takes sample=<1–12>, line=a|b, remove=<1–12>|a|b, press=<button or row id>|hide|previous|next|line|read|back|copy, write=<text>, pointer=in|out or point=<x>,<y>"
        )
      }
    }

    /// What a click on a control does. Only what shows can be pressed.
    static func press(_ control: String, in state: NotchCardsFeature.State) throws -> NotchCardsFeature.Action {
      if control == "line" {
        guard let line = state.openLine else { throw QAError("no line is out") }
        return .linePressed(line.id)
      }
      guard let id = state.open?.inSight, let position = state.position else { throw QAError("no card is out") }
      switch control {
      case "hide":
        return .hidePressed(id)
      case "previous", "next":
        let isOn = control == "previous" ? position.index > 1 : position.index < position.count
        guard isOn else { throw QAError("no arrow to press: the card shows \(position.index) of \(position.count)") }
        return control == "previous" ? .previousPressed : .nextPressed
      case "read":
        guard let box = state.inSight?.box else { throw QAError("nothing to read: the card has no box") }
        return .boxRead(id, box)
      case "back":
        guard state.isWriting else { throw QAError("no way back: nobody writes") }
        return .writingEnded
      case "copy":
        guard let request = state.requests[id: id], request.keepsWords, !request.takesWords else { throw QAError("nothing to copy") }
        return .copyPressed(id)
      default:
        let buttons = state.pressable
        guard buttons.contains(control) else {
          throw QAError("no button \(control); the card has \(buttons.isEmpty ? "none" : buttons.joined(separator: ", "))")
        }
        return .buttonPressed(id, button: control)
      }
    }

    /// The cards in the state dump.
    struct State: Encodable {
      /// Every request in the order it came: "<id> <phase>", then " held=<what holds it back>" and " marked", as the mark
      /// counts it, while it waits.
      var requests: [String]
      /// "<id> 1 of 2", then " called" for a card the mark called back, " over" once its buttons are off, " unread" as long
      /// as its main answer waits for the end of the box, " chosen=<the rows ticked>", " writing" while its line is open and
      /// " draft=<how many letters>"; null without a card.
      var card: String?
      /// An answer and Hide do nothing yet.
      var isDeaf: Bool
      /// How many wait in the mark, with "!" for a problem; null without a mark.
      var mark: String?
      /// The line that is out; null without one.
      var line: String?
      var waitingLines: [String]
      /// How often the notch has flashed for a request.
      var flashes: Int

      init(_ state: NotchCardsFeature.State) {
        requests = state.requests.map { request in
          "\(request.id.card) \(request.phase)"
            + (request.phase == .waiting ? request.held.map { " held=\($0.by)" } ?? "" : "")
            + (request.phase == .waiting && request.isMarked ? " marked" : "")
        }
        card = state.open.flatMap { open in
          state.position.map { "\(open.inSight.card) \($0.index) of \($0.count)" }
            .map { $0 + (open.isCalled ? " called" : "") + (state.isOver ? " over" : "") }
            .map { $0 + (state.requests[id: open.inSight]?.isRead == false ? " unread" : "") }
            .map { $0 + (state.requests[id: open.inSight].flatMap { $0.chosen.isEmpty ? nil : " chosen=" + $0.chosen.joined(separator: ",") } ?? "") }
            .map { $0 + (open.isWriting ? " writing" : "") }
            .map { $0 + (state.requests[id: open.inSight].flatMap { $0.keepsWords ? " draft=\($0.draft.count)" : nil } ?? "") }
        }
        isDeaf = state.isDeaf
        mark = state.mark.map { "\($0.count)" + ($0.isProblem ? "!" : "") }
        line = state.openLine?.id.line
        waitingLines = state.waitingNews.map(\.id.line)
        flashes = state.flashes
      }

      private enum CodingKeys: String, CodingKey {
        case requests, card, isDeaf, mark, line, waitingLines, flashes
      }

      /// Every key, `null` for what is absent.
      func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(requests, forKey: .requests)
        try container.encode(card, forKey: .card)
        try container.encode(isDeaf, forKey: .isDeaf)
        try container.encode(mark, forKey: .mark)
        try container.encode(line, forKey: .line)
        try container.encode(waitingLines, forKey: .waitingLines)
        try container.encode(flashes, forKey: .flashes)
      }
    }
  }
#endif
