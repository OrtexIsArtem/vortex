import ComposableArchitecture
import Foundation
import VortexCore

/// What goes on around a request that waits to come out.
struct Surroundings: Equatable, Sendable {
  /// The bundle id of the app in front.
  var frontApp: String?
  /// Vortex's window, a cover over it or the onboarding shows.
  var isVortexOpen = false
  /// An alarm flashes at the notch and nobody has seen it.
  var isAlarmUnseen = false
  var isAway = false
  var isTyping = false
  /// He works where the card would stand: the pointer is there and has only just moved, clicked or scrolled, or a mouse
  /// button is down.
  var isPlaceTaken = false

  /// A line of news waits for less than a request: it asks nothing of someone who types, and its own app ends it.
  var holdsLines: Bool { isVortexOpen || isAlarmUnseen || isAway || isPlaceTaken }
}

/// What holds a waiting request back, in the order it is checked: the rows of the table in docs/cards.md.
enum Hold: String, CaseIterable, Sendable {
  case itsApp, vortexOpen, alarm, away, typing, placeTaken

  /// How long it holds a request back before that goes into the mark.
  var timeToMark: Duration {
    switch self {
    case .itsApp: .seconds(30)
    case .typing, .placeTaken: .seconds(5)
    case .vortexOpen, .alarm, .away: .zero
    }
  }

  /// The notch flashes too, once, for a request that was never out.
  var flashes: Bool { self == .vortexOpen || self == .away }
}

enum CardRules {
  /// For this long after a request has come into sight an answer and Hide do nothing (`OpenCard.deafTime`).
  static let deafTime = Duration.milliseconds(500)

  /// What holds the card back now; nil lets it out.
  static func hold(on card: NotchCard, in surroundings: Surroundings) -> Hold? {
    if let app = card.app, app == surroundings.frontApp { return .itsApp }
    if surroundings.isVortexOpen { return .vortexOpen }
    if surroundings.isAlarmUnseen { return .alarm }
    if surroundings.isAway { return .away }
    if surroundings.isTyping { return .typing }
    if surroundings.isPlaceTaken { return .placeTaken }
    return nil
  }
}

/// What the person is doing, as far as a request waits for it.
struct Person: Equatable, Sendable {
  enum Presence: Sendable {
    case here
    /// Nobody has touched the Mac for a minute.
    case away
    /// Nor for five.
    case longAway

    init(sinceLastInput: Duration) {
      self = sinceLastInput < .seconds(60) ? .here : sinceLastInput < .seconds(300) ? .away : .longAway
    }
  }

  var presence = Presence.here
  var isTyping = false
  /// The pointer is where the card would stand.
  var isPointerThere = false
  var isPlaceTaken = false
}

extension NotchCard {
  /// What a click on it answers. Another question in its place, or other answers, are deaf at first and come in anew: the
  /// click may be meant for the last ones. How long a row has waited (`note`) is nothing to a click.
  var asked: [String?] {
    [title] + (box?.words ?? []) + rows.flatMap { [$0.id, $0.title, $0.text, $0.detail, $0.opens, "\($0.isButton)"] + $0.sample }
      + buttons.flatMap { [$0.id, $0.title, $0.kind.rawValue] }
  }
}

extension NotchCard.Box {
  /// All that it says.
  var words: [String?] { lines.flatMap { [$0.text, "\($0.kind)"] } + [warning] }
}

// MARK: - The rules

extension NotchCardsFeature.State {
  typealias Request = NotchCardsFeature.Request
  typealias News = NotchCardsFeature.News

  mutating func take(_ action: NotchCardsFeature.Action, at time: Duration) {
    switch action {
    case .timePassed: break
    case let .cardsChanged(features, stopped):
      let running = features.filter { !stopped.contains($0.key) }
      takeRequests(from: running, stopped: stopped, at: time)
      takeNews(from: running, at: time)
    case let .frontAppChanged(app): frontAppChanged(to: app, at: time)
    case let .vortexOpenChanged(isOpen): vortexOpenChanged(isOpen, at: time)
    case let .alarmChanged(isUnseen): alarmChanged(isUnseen: isUnseen, at: time)
    case let .personRead(person): personRead(person, at: time)
    case let .pointerChanged(isInside): pointerChanged(isInside: isInside, at: time)
    case let .buttonPressed(id, button): press(button, of: id, at: time)
    case let .typed(id, text): type(text, for: id)
    case .writingEnded: if isWriting { open?.write(false, at: time) }
    case let .copyPressed(id): copy(id)
    case let .hidePressed(id): hide(id, at: time)
    case let .boxRead(id, box): read(box, of: id)
    case .previousPressed: turn(by: -1, at: time)
    case .nextPressed: turn(by: 1, at: time)
    case .markPressed: callBack(at: time)
    case let .linePressed(id): press(id)
    }
  }

  /// Brings everything in line with the rules, until nothing more changes, and notes when to look again.
  mutating func settle(at time: Duration) {
    var look: Look
    var before: Self
    repeat {
      before = self
      look = Look(at: time)
      settle(&look)
    } while self != before
    nextLook = look.next
  }

  private mutating func settle(_ look: inout Look) {
    isDeaf = !look.hasPassed(open?.deafTime ?? .zero, since: open?.inSightSince)
      || !look.hasPassed(.milliseconds(300), since: open?.stay.pointerInsideSince)
    for request in requests where request.phase == .new && look.hasPassed(.seconds(1), since: request.cameAt) {
      requests[id: request.id]?.phase = .waiting
    }
    // One that its feature took back stays only for the person: for his words, or while he is at it. One that hasn't heard
    // him yet he could never have answered.
    let isHeld = isWriting || open?.stay.pointerInsideSince != nil && !isDeaf
    for request in requests where request.isTakenBack && !request.keepsWords && !(isHeld && open?.inSight == request.id) {
      remove(request.id, at: look.time)
    }
    // The hour takes nothing from under his hands: one that is out ends as the card folds.
    for request in requests where request.life == .untilSeen && request.phase != .over && request.phase != .out {
      if look.hasPassed(request.cameAtTheMac + .seconds(3600), on: atTheMac) { end(request.id, at: look.time) }
    }
    isClosing = false
    if let open, !open.isWriting, open.stay.isOver(&look) {
      isClosing = !open.isCalled && !open.isTouched && !open.stay.isOver(&look, by: .seconds(CardMotion.closing))
      if !isClosing { putAway(to: .folded) }
    }
    endOldNews(&look)
    readAsNeeded(at: look.time)
    letOut(&look)
    letLineOut(&look)
    letMarkSleep(&look)
  }

  // MARK: What features ask

  /// A card under a known id changes in place; one taken back and written again is a new request, which may ask something
  /// else.
  private mutating func takeRequests(
    from features: [FeatureID: NotchCards], stopped: Set<FeatureID>, at time: Duration
  ) {
    let asked = features.sorted { $0.key < $1.key }.flatMap { feature, entry in
      entry.cards.map { (id: Request.ID(feature: feature, card: $0.id), card: $0) }
    }
    for request in requests where !asked.contains(where: { $0.id == request.id }) {
      if stopped.contains(request.id.feature) || request.card.isCalledFor {
        remove(request.id, at: time)
      } else if !request.isTakenBack {
        requests[id: request.id]?.isTakenBack = true
        if request.keepsWords {
          // Out of sight they light no mark and come beside the next card; in sight Copy takes the place of Send.
          if request.phase != .out { requests[id: request.id]?.phase = .folded }
          if open?.inSight == request.id { open?.asksAnew(at: time) }
        }
      }
    }
    for (id, card) in asked {
      if let last = requests[id: id], !last.isTakenBack {
        requests[id: id]?.card = card
        if card.draft != last.card.draft { requests[id: id]?.draft = card.draft ?? "" }
        if card.box != last.card.box { requests[id: id]?.isBoxRead = false }
        if card.rows != last.card.rows { requests[id: id]?.ticks = [] }
        if open?.inSight == id, card.asked != last.card.asked { open?.asksAnew(at: time) }
      } else {
        remove(id, at: time)
        requests.append(Request(id: id, card: card, cameAt: time, cameAtTheMac: atTheMac.read(at: time), draft: card.draft ?? ""))
        if card.isCalledFor { call(for: id, at: time) }
      }
    }
  }

  // MARK: What goes on around

  /// The app shows its question itself now: what was only to be seen is over, and what work waits for folds.
  private mutating func frontAppChanged(to app: String?, at time: Duration) {
    guard app != frontApp else { return }
    frontApp = app
    guard let app else { return }
    for request in requests where request.card.app == app && request.phase != .over {
      if request.life == .untilSeen {
        end(request.id, at: time)
      } else if request.phase == .out {
        leaveCard(request.id, for: request.phaseOffTheCard(.folded), at: time)
      }
    }
  }

  private mutating func vortexOpenChanged(_ isOpen: Bool, at time: Duration) {
    guard isOpen != isVortexOpen else { return }
    isVortexOpen = isOpen
    if isOpen { makeWay() } else { vortexClosedAt = time }
  }

  private mutating func alarmChanged(isUnseen: Bool, at time: Duration) {
    guard isUnseen != (alarmSince != nil) else { return }
    alarmSince = isUnseen ? time : nil
    if !isUnseen { alarmEndedAt = time } else if !isWriting { makeWay() }
  }

  /// Something else takes the notch: requests wait for their moment again, and a line has been.
  private mutating func makeWay() {
    putAway(to: .waiting)
    if let openLine { end(openLine.id) }
  }

  private mutating func personRead(_ person: Person, at time: Duration) {
    if person.presence != .here {
      atTheMac.stop(at: time)
    } else if self.person.presence != .here {
      atTheMac.run(at: time)
      backSince = time
      // What folded by itself comes out once more after a long break, once.
      if self.person.presence == .longAway {
        for request in inMark where request.phase == .folded && !request.cameOnceMore {
          requests[id: request.id]?.waitOnceMore()
        }
      }
    }
    self.person = person
    isPersonRead = true
  }

  /// How often the person has to be read: often while something waits to come out, now and then for the hour and a long
  /// break while there is only the mark or the card, otherwise never.
  private var neededPace: Duration? {
    if requests.contains(where: { $0.phase == .waiting }) || !waitingNews.isEmpty { return .milliseconds(250) }
    return onCard.isEmpty && inMark.isEmpty ? nil : .seconds(60)
  }

  /// As the pace changes he is read anew: what he did up to a minute ago lets nothing out.
  private mutating func readAsNeeded(at time: Duration) {
    guard neededPace != pace else { return }
    pace = neededPace
    isPersonRead = false
    if pace == nil {
      person = Person()
      backSince = nil
      atTheMac.run(at: time)
    }
  }

  /// What ends holds for a second more: pointing at the notch ends an alarm, and the reading of the pointer comes later.
  /// A card that is out covers its place already, so typing and the pointer hold back nothing more.
  private func surroundings(_ look: inout Look) -> Surroundings {
    Surroundings(
      frontApp: frontApp,
      isVortexOpen: isVortexOpen || !look.hasPassed(.seconds(1), since: vortexClosedAt),
      isAlarmUnseen: !look.hasPassed(.seconds(60), since: alarmSince) || !look.hasPassed(.seconds(1), since: alarmEndedAt),
      isAway: person.presence != .here || !look.hasPassed(.seconds(1), since: backSince),
      isTyping: person.isTyping && open == nil,
      isPlaceTaken: person.isPlaceTaken && open == nil
    )
  }

  /// What waits comes out once nothing holds it back, and once a card the person called for has gone.
  private mutating func letOut(_ look: inout Look) {
    guard isPersonRead, !isCalledFor, requests.contains(where: { $0.phase == .waiting }) else { return }
    let surroundings = surroundings(&look)
    var free: [Request.ID] = []
    for var request in requests where request.phase == .waiting {
      let hold = CardRules.hold(on: request.card, in: surroundings)
      let itsAppShowedIt = request.held?.by == .itsApp
      if hold != request.held?.by {
        // From the keys to the pointer and back it is one while.
        let since = hold?.timeToMark == request.held?.by.timeToMark ? request.held?.since : nil
        request.held = hold.map { .init(by: $0, since: since ?? look.time) }
      }
      let isLong = request.held.map { look.hasPassed($0.by.timeToMark, since: $0.since) } ?? false
      if hold == .itsApp ? isLong : itsAppShowedIt || request.card.startsInMark {
        // It doesn't come out by itself: its app showed it, or it was meant for the mark alone.
        request.phase = request.card.startsInMark ? .hidden : .folded
      } else if let hold {
        if isLong { request.isMarked = true }
        if hold.flashes, request.mayFlash {
          request.mayFlash = false
          flashes += 1
        }
      } else {
        free.append(request.id)
      }
      requests[id: request.id] = request
    }
    comeOut(free, at: look.time)
  }

  // MARK: The open card

  /// Requests join the end of the card that is out, or open one on the first of them, with the folded ones beside it in
  /// the order they came. The hidden stay in the mark.
  private mutating func comeOut(_ ids: [Request.ID], at time: Duration) {
    guard let first = ids.first else { return }
    for request in requests where ids.contains(request.id) || open == nil && request.phase == .folded {
      requests[id: request.id]?.comeOut()
    }
    if open == nil {
      openCard(on: first, isCalled: false, at: time)
    } else {
      open?.startOver(at: time)
    }
  }

  /// All that waits in the mark comes back, the oldest in sight, or the one that a row has named.
  private mutating func callBack(_ named: Request.ID? = nil, at time: Duration) {
    guard open == nil, let first = named ?? inMark.first?.id else { return }
    for request in inMark + requests.filter({ $0.isTakenBack || $0.id == named }) {
      requests[id: request.id]?.comeOut()
      requests[id: request.id]?.isCalled = true
    }
    openCard(on: first, isCalled: true, at: time)
  }

  /// The person wants this one now: it comes out alone, whatever holds it back, and what was out goes into the mark.
  private mutating func call(for id: Request.ID, at time: Duration) {
    putAway(to: .folded)
    requests[id: id]?.comeOut()
    requests[id: id]?.isCalled = true
    openCard(on: id, isCalled: true, at: time)
  }

  /// A line makes way for a card at once.
  private mutating func openCard(on id: Request.ID, isCalled: Bool, at time: Duration) {
    if let openLine { end(openLine.id) }
    open = .init(on: id, isCalled: isCalled, isOverPointer: !isCalled && person.isPointerThere, at: time)
  }

  /// The card goes, and what is left on it into `phase`.
  private mutating func putAway(to phase: Request.Phase) {
    guard open != nil else { return }
    for request in onCard {
      requests[id: request.id]?.phase = request.phaseOffTheCard(phase)
      if request.card.isCalledFor { answers.append(.init(feature: request.id.feature, answer: .ended(card: request.id.card))) }
    }
    open = nil
  }

  /// One request goes into `phase`, wherever it is.
  private mutating func leaveCard(_ id: Request.ID, for phase: Request.Phase, at time: Duration) {
    if open?.inSight == id {
      leaveSight(for: phase, at: time)
    } else {
      requests[id: id]?.phase = phase
    }
  }

  /// The request in sight leaves the card for `phase`. The oldest one left that still asks comes into sight, but after an
  /// answer the next one to the right, if there is one. The card goes with the last such one, and what is taken back comes
  /// beside the next.
  private mutating func leaveSight(for phase: Request.Phase, isAnswered: Bool = false, at time: Duration) {
    guard let open, let last = requests.index(id: open.inSight) else { return }
    requests[last].phase = phase
    let left = requests.indices.filter { requests[$0].phase == .out && !requests[$0].isTakenBack }
    guard let next = left.first(where: { isAnswered && $0 > last }) ?? left.first else { return putAway(to: .folded) }
    let id = requests[next].id
    self.open?.turn(to: id, at: time)
  }

  private mutating func remove(_ id: Request.ID, at time: Duration) {
    if open?.inSight == id { leaveSight(for: .over, at: time) }
    requests.remove(id: id)
  }

  /// Not while the last one still slides in: the second click of two quick ones would miss the arrow, or hit the other.
  private mutating func turn(by step: Int, at time: Duration) {
    let ids = onCard.map(\.id)
    guard let open, time - open.inSightSince >= .milliseconds(250), let index = ids.firstIndex(of: open.inSight),
      ids.indices.contains(index + step)
    else { return }
    self.open?.turn(to: ids[index + step], at: time)
  }

  private mutating func pointerChanged(isInside: Bool, at time: Duration) {
    openLine?.stay.pointerChanged(isInside: isInside, at: time)
    open?.pointerChanged(isInside: isInside, at: time)
  }

  // MARK: Own words

  private mutating func type(_ text: String, for id: Request.ID) {
    requests[id: id]?.draft = text
    requests[id: id]?.isDraftCopied = false
  }

  /// Only words that nobody takes any more are there to copy.
  private mutating func copy(_ id: Request.ID) {
    guard open?.inSight == id, !isDeaf, let request = requests[id: id], !request.takesWords else { return }
    requests[id: id]?.isDraftCopied = true
    copied = request.draft
  }

  // MARK: The mark

  /// The one who waits falls asleep once nothing in the mark has changed for two minutes, and wakes as something does.
  private mutating func letMarkSleep(_ look: inout Look) {
    let ids = mark == nil ? [] : inMark.map(\.id)
    if ids != marked {
      marked = ids
      markedSince = look.time
    }
    isMarkAsleep = !ids.isEmpty && look.hasPassed(.seconds(120), since: markedSince)
  }

  // MARK: Answers

  private mutating func read(_ box: NotchCard.Box, of id: Request.ID) {
    if open?.inSight == id, inSight?.box == box { requests[id: id]?.isBoxRead = true }
  }

  /// The ids of the rows and buttons on the card that do something now. A row may lead nowhere, a request that is over
  /// needs no answer, and the main one waits until it is ready.
  var pressable: [String] {
    guard let open, !isOver, let request = requests[id: open.inSight] else { return [] }
    return request.card.rows.filter(\.isButton).map(\.id)
      + request.card.buttons.filter { $0.kind != .main || request.isReady }.map(\.id)
  }

  private mutating func press(_ button: String, of id: Request.ID, at time: Duration) {
    guard open?.inSight == id, !isDeaf, let request = requests[id: id], pressable.contains(button) else { return }
    let card = request.card, kind = card.buttons.first { $0.id == button }?.kind
    let words = request.draft.trimmingCharacters(in: .whitespacesAndNewlines)
    // The answer stays alone on the card first: what comes in its place is deaf from the moment it comes.
    let next = time + .seconds(CardMotion.hold)
    if kind == .write {
      guard isWriting else { open?.write(true, at: time); return }
      guard !words.isEmpty else { return }
    }
    if let row = card.rows.first(where: { $0.id == button }) {
      if let named = row.opens {
        let named = Request.ID(feature: id.feature, card: named)
        guard let other = requests[id: named], other.phase != .over else { return }
        end(id, at: time)
        putAway(to: .folded)
        return callBack(named, at: next)
      }
      if card.takesSeveral {
        requests[id: id]?.ticks.formSymmetricDifference([button])
        open?.isTouched = true
        return
      }
    }
    let answer: NotchCardAnswer = switch kind {
    // What he has written goes with the ticks, whichever of the two he presses.
    case .main where card.takesSeveral, .write where card.takesSeveral:
      .chose(card: id.card, rows: request.chosen, text: words.isEmpty ? nil : words)
    case .write: .wrote(card: id.card, text: words)
    default: .pressed(card: id.card, button: button)
    }
    answers.append(.init(feature: id.feature, answer: answer))
    if kind == .open {
      if request.life == .untilSeen { end(id, at: time) } else { requests[id: id]?.phase = .hidden }
      putAway(to: .folded)
    } else {
      leaveSight(for: .over, isAnswered: true, at: next)
    }
  }

  /// "Later": the request waits in the mark. For one called back from there it is the second time, and it is over, unless
  /// the person has written something for it.
  private mutating func hide(_ id: Request.ID, at time: Duration) {
    guard open?.inSight == id, !isDeaf, let request = requests[id: id] else { return }
    if request.isTakenBack || request.isCalled && !request.keepsWords {
      end(id, at: time)
    } else {
      leaveSight(for: .hidden, at: time)
    }
  }

  /// A request stops waiting unanswered. Its feature hears of it, unless it took the request back itself.
  private mutating func end(_ id: Request.ID, at time: Duration) {
    if requests[id: id]?.isTakenBack == false {
      answers.append(.init(feature: id.feature, answer: .ended(card: id.card)))
    }
    leaveCard(id, for: .over, at: time)
  }

  // MARK: Lines

  /// A line rewritten under its id is news again, also after it has been; the same words never are.
  private mutating func takeNews(from features: [FeatureID: NotchCards], at time: Duration) {
    let told = features.sorted { $0.key < $1.key }.flatMap { feature, entry in
      entry.lines.map { (id: News.ID(feature: feature, line: $0.id), line: $0) }
    }
    for id in news.ids where !told.contains(where: { $0.id == id }) {
      news.remove(id: id)
      if openLine?.id == id { openLine = nil }
    }
    for (id, line) in told where news[id: id]?.line != line {
      // One that has been is the youngest again; one that waits or is out keeps its place.
      if news[id: id]?.isOver == true { news.remove(id: id) }
      news.updateOrAppend(News(id: id, line: line, cameAtTheMac: atTheMac.read(at: time)))
      if openLine?.id == id { openLine?.stay.startOver(line.staysFor, at: time) }
    }
  }

  /// A line goes when its time is over, when it has waited two minutes, or as its own app is in front.
  private mutating func endOldNews(_ look: inout Look) {
    if let openLine, openLine.stay.isOver(&look) { end(openLine.id) }
    for waiting in waitingNews where look.hasPassed(waiting.cameAtTheMac + .seconds(120), on: atTheMac) {
      end(waiting.id)
    }
    for news in news where !news.isOver && news.line.app != nil && news.line.app == frontApp { end(news.id, isSeen: true) }
  }

  private mutating func letLineOut(_ look: inout Look) {
    guard isPersonRead, open == nil, openLine == nil, let next = nextNews, !surroundings(&look).holdsLines
    else { return }
    openLine = .init(id: next.id, stay: Stay(next.line.staysFor, rest: .atLeast(.seconds(1)), at: look.time))
  }

  private mutating func press(_ id: News.ID) {
    guard openLine?.id == id else { return }
    answers.append(.init(feature: id.feature, answer: .lineOpened(id.line)))
    end(id)
  }

  private mutating func end(_ id: News.ID, isSeen: Bool = false) {
    news[id: id]?.isOver = true
    if openLine?.id == id { openLine = nil }
    answers.append(.init(feature: id.feature, answer: .lineEnded(id.line, isSeen: isSeen)))
  }
}
