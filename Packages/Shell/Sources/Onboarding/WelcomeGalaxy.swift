import SwiftUI

/// The galaxy over "Vortex" on the first page. A spark falls out of the notch and bursts into it, two eyes open in its
/// heart, and all of it winds slowly in to them. What Vortex holds, a timer, a file and so on, flies in with it: at the
/// line around the eyes each thing bursts, and its dots take the places in the eyes that have become empty by then.
///
/// A picture is a function of the time, of where the eyes look and of how glad they are. The galaxy minds nobody, only the
/// eyes follow the pointer. `x` is counted from the window's middle, `y` from its top edge.
struct WelcomeGalaxy: Sendable {
  static let shared = WelcomeGalaxy()

  /// The middle of the disc and of the eyes, and how far around it the line is.
  static let middle = 170.0
  static let line = 120.0
  /// When the spark bursts.
  static let burst = 0.55
  /// A thing comes to the line every `gap` seconds, the first one at `first`; five are on their way at a time.
  static let first = 4.3
  static let gap = 4.4
  /// So many seconds a dot goes from the line to its place in an eye. Nothing in the middle hurries more than the galaxy.
  static let inward = 5.0

  let stars = (1_400..<6_200).map(Star.init)
  let eyes = EyeDot.places(700).enumerated().flatMap { pair, place in
    [EyeDot(2 * pair, at: place), EyeDot(2 * pair + 1, at: place)]
  }
  let drawings = Self.outlines.map(Self.dots(along:))
}

// MARK: - What it is made of

extension WelcomeGalaxy {
  /// A star runs in along its arm, or by itself between the two, and begins anew at the rim.
  struct Star: Sendable {
    let isLoner: Bool
    let arm, late, light, size, way, aside, height: Double

    init(_ index: Int) {
      let i = Double(index)
      (isLoner, arm) = (index % 5 == 0, index % 2 == 0 ? 0 : .pi)
      (late, light, size) = (chance(i + 97), 0.28 + 0.72 * chance(i + 53), 0.5 + 0.55 * pow(chance(i + 31), 2))
      (way, aside, height) = (pow(chance(i + 11), 0.9), bell(i + 7), bell(i + 501))
    }

    /// Where it is, with `left` of its way before it: 1 at the rim, 0 at the eyes.
    func spot(at time: Double, left: Double) -> Spot {
      let since = time - WelcomeGalaxy.burst, turn = WelcomeGalaxy.turn(time)
      let out = mix(slowing(since / (0.9 + 0.7 * late)), springing(since), 0.35)
      let radius = isLoner ? 84 + 184 * left : 74 + 184 * pow(left, 1.1)
      let angle = isLoner
        ? late * 2 * .pi + 1.4 * (1 - left) + turn * 0.8
        : arm - log(radius / 74) * 2.5 + aside * (0.62 - 0.3 * left) + turn
      return WelcomeGalaxy.spot(radius * out, angle, height * mix(15, 4, left) * out)
    }
  }

  /// A dot of an eye: how far it is along the lids, how far from the upper one to the lower one, and what is its own.
  struct EyeDot: Sendable {
    let index: Int
    let side, along, down, thick, arm, late, light, aside, life: Double

    init(_ index: Int, at place: (along: Double, down: Double)) {
      let i = Double(index)
      (self.index, along, down) = (index, place.along, place.down)
      (side, arm) = index % 2 == 0 ? (-1, 0) : (1, .pi)
      (thick, late, light) = (chance(i + 29) - 0.5, chance(i + 97), 0.28 + 0.72 * chance(i + 53))
      (aside, life) = (bell(i + 7), 16 + 12 * chance(i + 211))
    }

    /// Places in an open eye, each as far from those before it as the best of eight tries.
    fileprivate static func places(_ count: Int) -> [(along: Double, down: Double)] {
      var places: [(along: Double, down: Double)] = [], points: [(x: Double, y: Double)] = []
      for number in 0..<count {
        var best = (place: (along: 0.0, down: 0.0), point: (x: 0.0, y: 0.0), room: -1.0)
        for attempt in 1...8 {
          let n = Double(8 * number + attempt)
          // The middle one of five numbers, as an eye is widest in its middle.
          let u = [1, 2, 3, 4, 5].map { chance(n * 7.13 + $0 * 31.7) }.sorted()[2], down = chance(n * 3.77 + 5)
          let point = (x: 5.016 * (6 * u * u - 4 * u * u * u - 1), y: 27.8 * u * (1 - u) * (2 * down - 1))
          var room = Double.infinity
          for other in points {
            let x = other.x - point.x, y = other.y - point.y, far = x * x + y * y
            if far < room { room = far }
          }
          if room > best.room { best = ((u, down), point, room) }
        }
        places.append(best.place)
        points.append(best.point)
      }
      return places
    }

    /// Whether a thing fills its place: each fills every ninth, not those of the one before it.
    func isFed(by thing: Int) -> Bool { index % 9 == 2 * thing % 9 }

    /// How long ago the last new dot came to its place.
    func age(at time: Double) -> Double { fraction(time / life + late) * life }

    /// The next one on its way along the arm, with `gone` of that behind it: it comes before the old one goes.
    func inward(at time: Double, to place: CGPoint) -> (gone: Double, point: CGPoint)? {
      let gone = 1 - (life - age(at: time)) / WelcomeGalaxy.inward
      guard gone > 0 else { return nil }
      let radius = WelcomeGalaxy.line * mix(1, 0.38, gone), near = smooth(0.3, 1, gone)
      let spot = WelcomeGalaxy.spot(radius, arm - log(radius / 74) * 2.5 + 0.55 * aside + WelcomeGalaxy.turn(time))
      return (gone, CGPoint(x: mix(spot.x, place.x, near), y: mix(spot.y, place.y, near)))
    }
  }

  /// The things, each in parts with their share of its dots: a timer, a file, the clipboard, a task and a key.
  private static let outlines: [[(share: Double, path: Path)]] = [
    [
      (0.74, lines([(-2.6, -11), (2.6, -11)], [(0, -11), (0, -7.4)], ring: CGRect(x: -8.8, y: -7.3, width: 17.6, height: 17.6))),
      (0.26, lines([(0, 1.5), (0, -4.2)])),
    ],
    [(1, lines([(-7, -10), (2, -10), (7, -5), (7, 10), (-7, 10), (-7, -10)], [(2, -10), (2, -5), (7, -5)]))],
    [
      (0.76, lines(
        [(-4, -8), (-7.5, -8), (-7.5, 10), (7.5, 10), (7.5, -8), (4, -8)],
        [(-4, -10.4), (4, -10.4), (4, -6.2), (-4, -6.2), (-4, -10.4)]
      )),
      (0.24, lines([(-3.8, -1.4), (3.8, -1.4)], [(-3.8, 2.4), (3.8, 2.4)], [(-3.8, 6.2), (1.2, 6.2)])),
    ],
    [
      (0.68, lines(ring: CGRect(x: -9.6, y: -9.6, width: 19.2, height: 19.2))),
      (0.32, lines([(-4.4, 0.4), (-1.2, 3.8), (4.8, -3.6)])),
    ],
    [(1, lines([(-0.4, 0), (10, 0), (10, 4.4)], [(5.4, 0), (5.4, 3.6)], ring: CGRect(x: -10.3, y: -4.9, width: 9.8, height: 9.8)))],
  ]

  private static func lines(_ lines: [(Double, Double)]..., ring: CGRect? = nil) -> Path {
    Path { path in
      if let ring { path.addEllipse(in: ring) }
      for line in lines { path.addLines(line.map { CGPoint(x: $0.0, y: $0.1) }) }
    }
  }

  /// Dots all along a drawing, a little off its lines: as many as there are places in the eyes for them.
  private static func dots(along parts: [(share: Double, path: Path)]) -> [CGPoint] {
    parts.enumerated().flatMap { number, part in
      let count = Int((155 * part.share).rounded())
      return (0..<count).map { index in
        let i = Double(index + 200 * number), end = (Double(index) + 0.5) / Double(count)
        let point = part.path.trimmedPath(from: 0, to: end).currentPoint ?? .zero
        return CGPoint(x: point.x + chance(i + 3) - 0.5, y: point.y + chance(i + 5) - 0.5)
      }
    }
  }
}

// MARK: - How it moves

extension WelcomeGalaxy {
  /// A point of the disc as one sees it: from a little above, and leaning to the left.
  struct Spot { var x, y, depth, scale: Double }

  static func spot(_ radius: Double, _ angle: Double, _ height: Double = 0) -> Spot {
    let across = cos(angle) * radius, deep = sin(angle) * radius
    let depth = deep * 0.921 - height * 0.39, scale = 760 / (760 - depth)
    let x = across * scale, y = (deep * 0.39 - height * 0.921) * scale
    return Spot(x: x * 0.9916 + y * 0.1296, y: middle - x * 0.1296 + y * 0.9916, depth: depth, scale: scale)
  }

  /// How far the galaxy has turned: fast at first.
  static func turn(_ time: Double) -> Double { time * 0.17 + 3 * (1 - exp((burst - time) * 0.9)) }

  static func arrival(_ thing: Int) -> Double { first + Double(thing) * gap }

  /// Which thing comes next.
  static func next(at time: Double) -> Int { max(0, Int(((time - first) / gap).rounded(.up))) }

  /// Where on the line a thing arrives: on the near side, now on the left, now on the right.
  static func landing(_ thing: Int) -> Double { .pi / 2 + [0.787, -0.88, 0.905, -0.819, 1.173][thing % 5] }

  /// A thing with `gone` of its way behind it. Its places and turns were searched for: no two things come near each other,
  /// nor any of them the eyes.
  static func thing(_ thing: Int, at time: Double) -> (gone: Double, spot: Spot) {
    let gone = 1 - (arrival(thing) - time) / (5 * gap), way = clamp(gone)
    let angle = landing(thing) - 2.706 * (1 - way) - 0.729 * (1 - way * way * way)
    return (gone, spot(line + 126 * (1 - pow(way, 1.7)), angle, -14.6 * sin(angle)))
  }

  /// Where the eyes look while nobody moves the pointer. They see each thing off its last two seconds, look ahead once
  /// they have it, and glance up at those that are far yet.
  static func idleLook(at time: Double) -> SIMD2<Double> {
    let next = next(at: time), last = next - 1, since = time - arrival(last)
    func toward(_ thing: Int) -> SIMD2<Double> {
      let spot = Self.thing(thing, at: time).spot
      return SIMD2(spot.x / 105, (spot.y - middle) / 75).clamped(lowerBound: SIMD2(-1, -1), upperBound: SIMD2(1, 1))
    }
    if last >= 0, since < 0.4 { return toward(last) }
    if time > 2.7, since > gap - 2.1 { return toward(next) }
    return last >= 0 && since > 1.5 ? SIMD2(last % 2 == 0 ? -0.6 : 0.6, -0.4) : .zero
  }

  static func look(at pointer: CGPoint) -> SIMD2<Double> {
    let way = SIMD2(pointer.x, pointer.y - middle)
    return way / max(hypot(way.x, way.y), 150)
  }
}

// MARK: - A moment of it

extension WelcomeGalaxy {
  /// Dots and lines by how bright they are, in ten steps: a picture is a few dozen fills, not thousands.
  struct Ink: Equatable {
    /// How long ago the button was clicked. Since then its dots go into the notch.
    let away: Double?
    private(set) var dots = [[CGRect]](repeating: [], count: 10)
    private(set) var lines = [Path](repeating: Path(), count: 10)

    init(away: Double?) { self.away = away }

    var isEmpty: Bool { dots.allSatisfy(\.isEmpty) && lines.allSatisfy(\.isEmpty) }

    private static func step(_ light: Double) -> Int { Int((clamp(light) * 10).rounded()) - 1 }

    /// `late`: how much later than another it goes; nil for one that stays where it is.
    mutating func dot(_ x: Double, _ y: Double, _ size: Double, _ light: Double, late: Double? = nil) {
      var (x, y, light) = (x, y, light)
      if let away, let late {
        // Along the whirl, faster and faster.
        let part = clamp((away - late * 0.3) / 0.55), left = 1 - part * part * part, angle = 3.6 * (1 - left), up = y - 16
        (x, y) = ((x * cos(angle) - up * sin(angle)) * left, 16 + abs(x * sin(angle) + up * cos(angle)) * left)
        light *= 1 - smooth(0.9, 1, part)
      }
      let step = Self.step(light)
      if step >= 0 { dots[step].append(CGRect(x: x - size, y: y - size, width: 2 * size, height: 2 * size)) }
    }

    mutating func line(from start: Spot, to end: Spot, _ light: Double) {
      let step = Self.step(light)
      guard step >= 0 else { return }
      lines[step].move(to: CGPoint(x: start.x, y: start.y))
      lines[step].addLine(to: CGPoint(x: end.x, y: end.y))
    }

    func draw(in canvas: GraphicsContext) {
      for step in 0..<10 {
        let ink = GraphicsContext.Shading.color(.white.opacity(Double(step + 1) / 10))
        if !lines[step].isEmpty { canvas.stroke(lines[step], with: ink, style: StrokeStyle(lineWidth: 1.1, lineCap: .round)) }
        if !dots[step].isEmpty { canvas.fill(Path { $0.addRects(dots[step]) }, with: ink) }
      }
    }
  }

  /// Where the dots of the eyes are: between two lids, curved as in `EyesPicture`. Shut, an eye is a line.
  struct EyePlaces {
    let look: SIMD2<Double>
    let shut, smile, stretch: Double

    func place(of dot: EyeDot) -> CGPoint {
      let half = 3.8 + 0.8 * shut, soft = half * (1 - 0.5 * shut), line = 2.4 - 6.9 * smile
      let upper = shut * (line + 8.2) - 8.2, lower = shut * (line - 8.2) + 8.2
      let u = dot.along, rest = 1 - u, bend = 3 * u * rest
      // The eye at the side they look to is farther away.
      let far = max(0, look.x * dot.side)
      let x = (half * (u * u * u - rest * rest * rest) + soft * bend * (u - rest)) * 1.32 * (1 - 0.16 * far)
      let y = (bend * mix(upper, lower, dot.down) * 1.13 + dot.thick * 3 * shut) * (1 - 0.05 * far)
      return CGPoint(
        x: (dot.side * (6.4 + 0.7 * shut - 0.4 * abs(look.x)) + x + look.x * 2.8) * 4.6,
        y: middle + (y + look.y * 2.3) * 4.6 * stretch
      )
    }
  }

  /// The picture at a moment.
  struct Moment {
    /// From the back to the front; between them the dots on their way to the eyes and from them.
    private(set) var back, front, loose, eyes: Ink
    /// The places in the eyes that wait for the dots of the last thing.
    private var empty: [(dot: EyeDot, place: CGPoint)] = []

    let time: Double
    let places: EyePlaces
    private let galaxy = WelcomeGalaxy.shared
    /// How long ago the button was clicked.
    private let away: Double?
    /// The thing that comes next, and the one that has burst.
    private let next, last: Int
    /// Since that has burst, and since the spark has.
    private let since, age: Double
    /// The eyes light up as the dots of a thing reach them.
    private let power: Double

    /// `look`: from -1 to 1 to the right and down; nil: at what comes. `glad`: from 0 to 1, how much the eyes smile.
    init(at time: Double, look: SIMD2<Double>? = nil, glad: Double = 0, away: Double? = nil) {
      (self.time, self.away) = (time, away)
      (back, front, loose, eyes) = (Ink(away: away), Ink(away: away), Ink(away: away), Ink(away: away))
      next = WelcomeGalaxy.next(at: time)
      last = next - 1
      since = last >= 0 ? time - WelcomeGalaxy.arrival(last) : .infinity
      age = time - WelcomeGalaxy.burst
      power = last >= 0 ? smooth(2.4, 3.4, since) * (1 - smooth(3.5, 4.4, since)) : 0
      // They wince as a thing bursts, blink as they turn to the next one, and smile once the button is clicked.
      let smile = away == nil ? glad : 1, shut = max(Self.blink(since - 0.03), Self.blink(since - 2.28), smile)
      places = EyePlaces(look: look ?? WelcomeGalaxy.idleLook(at: time), shut: shut, smile: smile, stretch: 1 + 0.035 * power)
      guard age > 0 else { return }
      addStars()
      addLine()
      addThings()
      addEyes()
      addBurst()
    }

    private static func blink(_ since: Double) -> Double {
      since < 0 ? 0 : since < 0.06 ? since / 0.06 : since < 0.11 ? 1 : 1 - clamp((since - 0.11) / 0.15)
    }

    // MARK: The galaxy

    /// How much of the things is there: they gather out of dots, and are gone at once on the click.
    private var born: Double { smooth(1.6, 2.5, time) * (1 - smooth(0.05, 0.3, away ?? 0)) }
    private var burstSpot: Spot { WelcomeGalaxy.thing(last, at: WelcomeGalaxy.arrival(last)).spot }

    private mutating func addStars() {
      // They keep off a thing, so that one can read it.
      var shades = (next..<next + 5).map { number in
        let (gone, spot) = WelcomeGalaxy.thing(number, at: time)
        return (thing: spot, there: smooth(0, 0.09, gone) * born)
      }
      if since < 0.5 { shades.append((burstSpot, (1 - smooth(0, 0.5, since)) * born)) }
      for star in galaxy.stars {
        let left = fraction(star.way - max(0, age - 0.8) / (star.isLoner ? 25 : 18)), spot = star.spot(at: time, left: left)
        let near = clamp(0.5 + spot.depth / 420), shine = 0.82 + 0.18 * sin(time * (1.5 + 3 * star.late) + star.late * 40)
        var light = star.light * shine * mix(0.34, 1, near) * smooth(1, 0.9, left) * mix(0.12, 1, smooth(0, 0.16, left))
        light = light * (star.isLoner ? 0.55 : 1) + 0.5 * exp(-3.4 * age)
        for (thing, there) in shades where abs(spot.x - thing.x) < 45 {
          let far = hypot(spot.x - thing.x, spot.y - thing.y) / thing.scale
          if far < 30 { light *= 1 - 0.88 * there * smooth(30, 17, far) }
        }
        // By the window's sides they fade, so those never cut the galaxy.
        light *= smooth(2, 34, 280 - abs(spot.x))
        let size = star.size * mix(0.62, 1.25, near) * spot.scale * (star.isLoner ? 0.9 : 1)
        if spot.depth < 0 {
          back.dot(spot.x, spot.y, size, light, late: star.late)
        } else {
          front.dot(spot.x, spot.y, size, light, late: star.late)
        }
      }
    }

    /// The line, and the light that runs round it from where a thing has burst.
    private mutating func addLine() {
      let there = smooth(2.2, 3.2, time) * (1 - smooth(0, 0.2, away ?? 0))
      guard there > 0 else { return }
      var start = WelcomeGalaxy.spot(WelcomeGalaxy.line, 0)
      for part in 1...72 {
        let angle = Double(part) / 72 * 2 * .pi, end = WelcomeGalaxy.spot(WelcomeGalaxy.line, angle)
        var light = mix(0.07, 0.2, 0.5 + 0.5 * sin(angle))
        if since < 2.2 {
          let far = abs((angle - WelcomeGalaxy.landing(last) + 3 * .pi).truncatingRemainder(dividingBy: 2 * .pi) - .pi)
          light += 0.9 * (exp(-5 * pow(far - since * 2.1, 2)) * (1 - since / 2.2) + exp(-9 * far * far - 4 * since))
        }
        if end.depth < 0 {
          back.line(from: start, to: end, light * there)
        } else {
          front.line(from: start, to: end, light * there)
        }
        start = end
      }
    }

    private mutating func addThings() {
      for number in next..<next + 5 {
        let (gone, spot) = WelcomeGalaxy.thing(number, at: time), there = smooth(0, 0.09, gone) * born
        guard there > 0.01 else { continue }
        // The nearer it comes, the brighter it is.
        let light = there * mix(0.5, 1, clamp(0.5 + spot.depth / 420)) * mix(0.85, 1, smooth(0.7, 1, gone))
        let size = mix(1.42, 1.62, smooth(0.6, 1, gone)) * spot.scale, apart = 34 * (1 - there)
        for (index, dot) in galaxy.drawings[number % 5].enumerated() {
          let angle = Double(index) * 2.4
          let x = spot.x + dot.x * size + cos(angle) * apart, y = spot.y + dot.y * size + sin(angle) * apart
          if spot.depth < 0 { back.dot(x, y, 0.84, light) } else { front.dot(x, y, 0.84, light) }
        }
      }
    }

    // MARK: The eyes

    private mutating func addEyes() {
      let hungry = next == 0 ? 2.9 : WelcomeGalaxy.arrival(last) + 1.6, fed = WelcomeGalaxy.arrival(next) - 0.5
      for dot in galaxy.eyes {
        let place = places.place(of: dot)
        // Before a thing comes its places become empty, one after another, and wait for its dots.
        if last >= 0, dot.isFed(by: last), since < Self.landing(dot) {
          empty.append((dot, place))
          continue
        }
        let went = time - mix(hungry, fed, dot.late)
        if dot.isFed(by: next), went > 0 {
          addLeaving(dot, from: place, for: went)
          continue
        }
        let gathered = smooth(1.35 + dot.late * 0.5, 2.1 + dot.late * 0.5, time)
        if gathered < 1 {
          addGathering(dot, to: place, gathered)
          continue
        }
        eyes.dot(place.x, place.y, 1 + 0.1 * power, clamp(0.62 + 0.38 * dot.light + 0.3 * power), late: dot.late)
        // In the others a new dot is there before the old one goes.
        if time > 2.9, let (gone, point) = dot.inward(at: time, to: place) {
          let light = smooth(0, 0.2, gone) * mix(0.35, 0.95, gone) * smooth(2.9, 4.6, time)
          loose.dot(point.x, point.y, 0.85, light, late: dot.late)
        } else if time - dot.age(at: time) > 3.2 {
          addLeaving(dot, from: place, for: dot.age(at: time))
        }
      }
    }

    /// A dot that has done its time: the whirl takes it along, and it fades.
    private mutating func addLeaving(_ dot: EyeDot, from place: CGPoint, for seconds: Double) {
      let gone = seconds / 1.4, angle = 0.5 * gone, far = 1 + 0.42 * gone, up = place.y - WelcomeGalaxy.middle
      guard gone < 1 else { return }
      let x = (place.x * cos(angle) - up * sin(angle)) * far
      let y = WelcomeGalaxy.middle + (place.x * sin(angle) + up * cos(angle)) * far * mix(1, 0.8, gone)
      loose.dot(x, y, mix(1, 0.5, gone), 0.7 * (1 - gone), late: dot.late)
    }

    /// At first the dots swarm in the heart of the galaxy: `gathered` of the way to its place this one has come.
    private mutating func addGathering(_ dot: EyeDot, to place: CGPoint, _ gathered: Double) {
      let angle = 3 * (1 - gathered), up = place.y - WelcomeGalaxy.middle, own = dot.late * 50 + time
      let swarm = (70 * slowing(age / 1.2) + 30 * dot.late) * (1 - gathered)
      let x = place.x * cos(angle) - up * sin(angle) + cos(own) * swarm
      let y = (place.x * sin(angle) + up * cos(angle)) * mix(0.5, 1, gathered) + sin(own) * swarm * 0.45
      let light = mix(dot.light * 0.7, 0.62 + 0.38 * dot.light, gathered)
      eyes.dot(x, WelcomeGalaxy.middle + y, mix(0.7, 1, gathered), light, late: dot.late)
    }

    // MARK: A thing bursts

    /// So long after that a dot of it is in its place.
    private static func landing(_ dot: EyeDot) -> Double { 2.4 + 1.3 * chance(Double(dot.index / 9) + 19) }

    /// It flies apart, hangs there for a moment, and the whirl carries its dots along into the eyes.
    private mutating func addBurst() {
      guard !empty.isEmpty else { return }
      let spot = burstSpot, drawing = galaxy.drawings[last % 5], apart = slowing(since / 0.65), size = 1.62 * spot.scale
      for (dot, place) in empty {
        let number = dot.index / 9, from = drawing[number % drawing.count], own = chance(Double(number) + 71)
        let angle = atan2(from.y, from.x) + 1.5 * (own - 0.5), far = (16 + 46 * chance(Double(number) + 133)) * apart
        let way = smooth(0.3 + 0.3 * own, Self.landing(dot), since), turn = sin(.pi * way) * (0.15 + 0.2 * own)
        let x = mix(spot.x + from.x * size + cos(angle) * far, place.x, way)
        let y = (mix(spot.y + from.y * size + sin(angle) * far * 0.72, place.y, way) - WelcomeGalaxy.middle) / 0.55
        eyes.dot(
          x * cos(turn) - y * sin(turn), WelcomeGalaxy.middle + (x * sin(turn) + y * cos(turn)) * 0.55,
          mix(1.45 - 0.3 * apart, 1, way), 0.78 + 0.22 * own + 0.4 * (1 - apart), late: dot.late
        )
      }
    }

    // MARK: On the canvas

    func draw(in canvas: GraphicsContext, _ size: CGSize) {
      var canvas = canvas
      canvas.translateBy(x: size.width / 2, y: 0)
      if age <= 0 { drawSpark(in: canvas) }
      for ink in [back, front, loose, eyes] { ink.draw(in: canvas) }
      // A ring goes out from the spark as it bursts, and a small one from each thing.
      if age > 0, age < 0.7 {
        let middle = CGPoint(x: 0, y: WelcomeGalaxy.middle)
        drawRing(in: canvas, middle, 330 * slowing(age / 0.7), flat: 0.39, 0.7 * pow(1 - age / 0.7, 2))
      }
      if since < 0.55, away == nil {
        let spot = burstSpot
        drawRing(in: canvas, CGPoint(x: spot.x, y: spot.y), 6 + 38 * slowing(since / 0.55), flat: 0.7, 0.9 * pow(1 - since / 0.55, 2))
      }
      // The notch gulps as the spark leaves it, and as all of it is back.
      let back = Self.wobble((away ?? 0) - 0.5), gulp = Self.wobble(time) * exp(-time) + 1.4 * back
      let notch = HangingShape(width: 132 + 9 * gulp, height: 28 + 5 * gulp, cornerRadius: 10, shoulder: 7).path(in: .zero)
      canvas.fill(notch, with: .color(.black))
      canvas.stroke(notch, with: .color(.white.opacity(0.55 + 0.4 * max(0, back))), lineWidth: 1)
    }

    private static func wobble(_ since: Double) -> Double { since < 0 ? 0 : exp(-7 * since) * sin(22 * since) }

    private func drawSpark(in canvas: GraphicsContext) {
      let part = clamp(time / WelcomeGalaxy.burst), y = mix(20, WelcomeGalaxy.middle, part * part), radius = 1.6 + 1.4 * part
      let spark = CGRect(x: -radius, y: y - radius, width: 2 * radius, height: 2 * radius)
      let (top, bottom) = (CGPoint(x: 0, y: y - 60 * part), CGPoint(x: 0, y: y))
      let tail = GraphicsContext.Shading.linearGradient(
        Gradient(colors: [.white.opacity(0), .white.opacity(0.8)]), startPoint: top, endPoint: bottom
      )
      canvas.fill(Path(ellipseIn: spark), with: .color(.white))
      canvas.stroke(Path { $0.addLines([top, bottom]) }, with: tail, lineWidth: 1.6)
    }

    private func drawRing(in canvas: GraphicsContext, _ middle: CGPoint, _ radius: Double, flat: Double, _ light: Double) {
      var canvas = canvas
      canvas.translateBy(x: middle.x, y: middle.y)
      canvas.rotate(by: .radians(-0.13))
      let ring = CGRect(x: -radius, y: -radius * flat, width: 2 * radius, height: 2 * radius * flat)
      canvas.stroke(Path(ellipseIn: ring), with: .color(.white.opacity(light)), lineWidth: 1.2)
    }
  }
}

// MARK: - Numbers

private func clamp(_ x: Double) -> Double { x < 0 ? 0 : x > 1 ? 1 : x }
private func mix(_ a: Double, _ b: Double, _ part: Double) -> Double { a + (b - a) * part }
/// 0 at `a` and before it, 1 at `b` and after it, and a smooth way between.
private func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
  let part = clamp((x - a) / (b - a))
  return part * part * (3 - 2 * part)
}
/// From 0 to 1, slower and slower.
private func slowing(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 3) }
/// From 0 to 1 and a little over it, as on a spring.
private func springing(_ seconds: Double) -> Double {
  seconds <= 0 ? 0 : 1 - exp(-2.304 * seconds) * (cos(3.498 * seconds) + 0.6586 * sin(3.498 * seconds))
}
private func fraction(_ x: Double) -> Double { x - x.rounded(.down) }
/// The same number from 0 to 1 for the same `n` on every run.
private func chance(_ n: Double) -> Double { fraction(sin(n * 127.1 + 3.7) * 43_758.5453) }
/// From -1 to 1, mostly near 0.
private func bell(_ n: Double) -> Double { (chance(n) + chance(n + 0.31) + chance(n + 0.67)) / 1.5 - 1 }
