import CoreGraphics
import Testing
import VortexCore
@testable import VortexShell

struct ScreenGeometryTests {
  /// 14" MacBook Pro in its default scaling: 1512 × 982 points, 185-point notch, 32-point menu bar.
  let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)

  @Test
  func notchComesFromTheUnobscuredCorners() {
    let notch = ScreenGeometry.notchRect(screenFrame: screen, topInset: 32, leftAreaWidth: 663.5, rightAreaWidth: 663.5)
    #expect(notch == CGRect(x: 663.5, y: 950, width: 185, height: 32))
  }

  @Test
  func noNotchWithoutTopInsetOrCorners() {
    #expect(ScreenGeometry.notchRect(screenFrame: screen, topInset: 0, leftAreaWidth: 663.5, rightAreaWidth: 663.5) == nil)
    #expect(ScreenGeometry.notchRect(screenFrame: screen, topInset: 32, leftAreaWidth: nil, rightAreaWidth: nil) == nil)
  }

  @Test
  func notchIsFoundOnASecondaryScreenToo() {
    let external = CGRect(x: -1512, y: 200, width: 1512, height: 982)
    let notch = ScreenGeometry.notchRect(screenFrame: external, topInset: 32, leftAreaWidth: 663.5, rightAreaWidth: 663.5)
    #expect(notch?.minX == -848.5)
    #expect(notch?.maxY == external.maxY)
  }

  @Test
  func windowHangsFromTheNotchWithShoulders() {
    let notch = CGRect(x: 663.5, y: 950, width: 185, height: 32)
    let frame = ScreenGeometry.notchWindowFrame(notch: notch, screenFrame: screen, visibleFrame: screen, size: .regular, shoulder: 10)
    #expect(frame.width == 700)
    #expect(frame.midX == notch.midX)
    #expect(frame.maxY == screen.maxY)
    #expect(frame.height == 440)
  }

  @Test
  func menuBarWindowStaysOnScreen() {
    let visible = CGRect(x: 0, y: 0, width: 1512, height: 957)
    let icon = CGRect(x: 1490, y: 957, width: 22, height: 25)
    let frame = ScreenGeometry.menuBarWindowFrame(anchor: icon, visibleFrame: visible, size: .regular)
    #expect(frame.maxX == visible.maxX - 8)
    #expect(frame.maxY == visible.maxY - 6)
  }

  @Test
  func menuBarWindowCentersUnderTheIconWhenThereIsRoom() {
    let visible = CGRect(x: 0, y: 0, width: 1512, height: 957)
    let icon = CGRect(x: 700, y: 957, width: 22, height: 25)
    let frame = ScreenGeometry.menuBarWindowFrame(anchor: icon, visibleFrame: visible, size: .regular)
    #expect(frame.midX == icon.midX)
  }

  /// The large window keeps the regular one's left edge, so the sidebar doesn't move, and grows right.
  @Test
  func aLargeWindowGrowsRight() {
    let notch = CGRect(x: 663.5, y: 950, width: 185, height: 32)
    let regular = ScreenGeometry.notchWindowFrame(notch: notch, screenFrame: screen, visibleFrame: screen, size: .regular, shoulder: 10)
    let large = ScreenGeometry.notchWindowFrame(notch: notch, screenFrame: screen, visibleFrame: screen, size: .large, shoulder: 10)
    #expect(large.minX == regular.minX && large.maxY == regular.maxY)
    #expect(large.width == 900 && large.height == 440)
    let visible = CGRect(x: 0, y: 0, width: 1512, height: 957)
    let icon = CGRect(x: 700, y: 957, width: 22, height: 25)
    let under = ScreenGeometry.menuBarWindowFrame(anchor: icon, visibleFrame: visible, size: .regular)
    let wide = ScreenGeometry.menuBarWindowFrame(anchor: icon, visibleFrame: visible, size: .large)
    #expect(wide.minX == under.minX && wide.width == 880 && wide.maxY == under.maxY)
  }

  /// On a wide notch, as a 14" MacBook Pro's at More Space, the regular window is wider by as much on both sides: the
  /// notch stays in its middle. The large window and the dock's keep its left edge and grow right, as on any notch.
  @Test
  func aWideNotchWidensTheWindowOnBothSides() {
    let screen = CGRect(x: 0, y: 0, width: 1800, height: 1169)
    let notch = CGRect(x: 790, y: 1137, width: 220, height: 32)
    func frame(_ size: WindowSize) -> CGRect {
      ScreenGeometry.notchWindowFrame(notch: notch, screenFrame: screen, visibleFrame: screen, size: size, shoulder: 10)
    }
    #expect(frame(.regular).width == 714 + 20 && frame(.regular).midX == notch.midX)
    #expect(frame(.large).minX == frame(.regular).minX && frame(.large).width == 914 + 20)
    #expect(frame(.dock).minX == frame(.regular).minX && frame(.dock).width == 770 + 20)
    // (714 − 220) / 2 on either side of the notch.
    let cutout = ScreenGeometry.notchCutout(notch: notch, windowFrame: frame(.regular), shoulder: 10)
    #expect(cutout.minX == 247)
  }

  /// Where there's no room to grow right, the large window moves left just enough to stay on screen.
  @Test
  func aLargeWindowStaysOnScreen() {
    let small = CGRect(x: 0, y: 0, width: 1024, height: 640)
    let visible = CGRect(x: 0, y: 0, width: 1024, height: 615)
    let notch = CGRect(x: 419.5, y: 608, width: 185, height: 32)
    let frame = ScreenGeometry.notchWindowFrame(notch: notch, screenFrame: small, visibleFrame: visible, size: .large, shoulder: 10)
    #expect(frame.minX >= visible.minX && frame.maxX <= visible.maxX)
    #expect(frame.maxX == visible.maxX && frame.width == 900)
    let icon = CGRect(x: 1000, y: 615, width: 22, height: 25)
    let wide = ScreenGeometry.menuBarWindowFrame(anchor: icon, visibleFrame: visible, size: .large)
    #expect(wide.minX >= visible.minX + 8 && wide.maxX == visible.maxX - 8)
  }

  /// The sidebar's second column widens the notch window by half a column at either side, at every size and on a wide
  /// notch too: the regular window stays centred on the notch, so the notch cuts into its content half a column further
  /// right; the large window and the dock's keep its left edge. One column again gives back the frame it had.
  @Test
  func theSidebarsSecondColumnWidensTheNotchWindowEvenly() {
    let extra = SidebarLayout.extraWidth(columns: 2)
    let wide = CGRect(x: 0, y: 0, width: 1800, height: 1169)
    let notches = [
      (screen, CGRect(x: 663.5, y: 950, width: 185, height: 32)),
      (wide, CGRect(x: 790, y: 1137, width: 220, height: 32)),
    ]
    for (screen, notch) in notches {
      func frame(_ size: WindowSize, _ extra: CGFloat) -> CGRect {
        ScreenGeometry.notchWindowFrame(
          notch: notch, screenFrame: screen, visibleFrame: screen, size: size, sidebarExtra: extra, shoulder: 10
        )
      }
      let notchWidth = "a \(notch.width) pt notch"
      #expect(frame(.regular, extra).midX == notch.midX, "\(notchWidth)")
      let cutouts = [0, extra].map {
        ScreenGeometry.notchCutout(notch: notch, windowFrame: frame(.regular, $0), shoulder: 10)
      }
      #expect(cutouts[1].minX == cutouts[0].minX + extra / 2, "\(notchWidth)")
      for size in [WindowSize.regular, .large, .dock] {
        let frames = [0, extra, 0].map { frame(size, $0) }
        #expect(frames[1].minX == frames[0].minX - extra / 2, "\(notchWidth), \(size)")
        #expect(frames[1].maxX == frames[0].maxX + extra / 2, "\(notchWidth), \(size)")
        #expect(frames[1].maxY == frames[0].maxY && frames[1].height == frames[0].height, "\(notchWidth), \(size)")
        #expect(frames[1].minX == frame(.regular, extra).minX, "\(notchWidth), \(size)")
        #expect(frames[2] == frames[0], "\(notchWidth), \(size)")
      }
    }
  }

  /// Under the menu bar icon the sidebar's second column widens the window by half a column at either side too, at every
  /// size: the regular window stays centred under the icon, and the large window and the dock's keep its left edge. One
  /// column again gives back the frame it had.
  @Test
  func theSidebarsSecondColumnWidensTheMenuBarWindowEvenly() {
    let extra = SidebarLayout.extraWidth(columns: 2)
    let visible = CGRect(x: 0, y: 0, width: 1512, height: 957)
    let icon = CGRect(x: 700, y: 957, width: 22, height: 25)
    func frame(_ size: WindowSize, _ extra: CGFloat) -> CGRect {
      ScreenGeometry.menuBarWindowFrame(anchor: icon, visibleFrame: visible, size: size, sidebarExtra: extra)
    }
    #expect(frame(.regular, extra).midX == icon.midX)
    for size in [WindowSize.regular, .large, .dock] {
      let frames = [0, extra, 0].map { frame(size, $0) }
      #expect(frames[1].minX == frames[0].minX - extra / 2 && frames[1].maxX == frames[0].maxX + extra / 2, "\(size)")
      #expect(frames[1].maxY == frames[0].maxY && frames[1].minX == frame(.regular, extra).minX, "\(size)")
      #expect(frames[2] == frames[0], "\(size)")
    }
  }

  /// Where the visible area holds one edge of the window, the sidebar's second column widens it by the whole column at
  /// the other: the large notch window on a small screen, and the window under an icon at the menu bar's right end.
  @Test
  func aWindowTheVisibleAreaHoldsWidensAtItsFreeEdge() {
    let extra = SidebarLayout.extraWidth(columns: 2)
    let small = CGRect(x: 0, y: 0, width: 1024, height: 640)
    let visible = CGRect(x: 0, y: 0, width: 1024, height: 615)
    let notch = CGRect(x: 419.5, y: 608, width: 185, height: 32)
    let frames = [0, extra, 0].map {
      ScreenGeometry.notchWindowFrame(
        notch: notch, screenFrame: small, visibleFrame: visible, size: .large, sidebarExtra: $0, shoulder: 10
      )
    }
    #expect(frames[1].maxX == visible.maxX && frames[0].maxX == visible.maxX)
    #expect(frames[1].minX == frames[0].minX - extra && frames[2] == frames[0])

    let menuBar = CGRect(x: 0, y: 0, width: 1512, height: 957)
    let icon = CGRect(x: 1490, y: 957, width: 22, height: 25)
    for size in [WindowSize.regular, .large, .dock] {
      let frames = [0, extra, 0].map {
        ScreenGeometry.menuBarWindowFrame(anchor: icon, visibleFrame: menuBar, size: size, sidebarExtra: $0)
      }
      #expect(frames[1].maxX == menuBar.maxX - 8 && frames[0].maxX == menuBar.maxX - 8, "\(size)")
      #expect(frames[1].minX == frames[0].minX - extra && frames[2] == frames[0], "\(size)")
    }
  }

  /// QA's window, which opens off the displays, takes the size and the notch's place in it that the same rule gives on a
  /// display with room around the notch: in two columns too, the regular window is centred on the notch, and the large
  /// window and the dock's keep where the notch cuts into it.
  @Test
  func qaPlacesTheNotchWindowByTheSameRule() {
    let notch = CGRect(x: 663.5, y: 950, width: 185, height: 32)
    let shoulder = VortexMetrics.shoulder
    for extra in [0, SidebarLayout.extraWidth(columns: 2)] {
      for size in [WindowSize.regular, .large, .dock] {
        let qa = ScreenGeometry.qaNotchWindow(notchSize: notch.size, size: size, sidebarExtra: extra)
        let live = ScreenGeometry.notchWindowFrame(
          notch: notch, screenFrame: screen, visibleFrame: screen, size: size, sidebarExtra: extra, shoulder: shoulder
        )
        let liveCutout = ScreenGeometry.notchCutout(notch: notch, windowFrame: live, shoulder: shoulder)
        #expect(qa.frame.size == live.size && qa.cutout == liveCutout, "\(size), \(extra) pt more")
        // Where it cuts into the content: the middle of the regular window, the second column with it.
        let regular = WindowSize.regular.size(notchWidth: notch.width).width + extra
        #expect(qa.cutout.midX == regular / 2, "\(size), \(extra) pt more")
      }
    }
  }

  @Test
  func earsWidenTheNotchOnBothSides() {
    let notch = CGRect(x: 663.5, y: 950, width: 185, height: 32)
    #expect(ScreenGeometry.earsFrame(notch: notch, earWidth: 0, shoulder: 10) == notch)
    let frame = ScreenGeometry.earsFrame(notch: notch, earWidth: 60, shoulder: 10)
    #expect(frame.width == notch.width + 2 * (60 + 10))
    #expect(frame.midX == notch.midX)
  }

  // MARK: Cards and lines of news

  /// A card hangs from the middle of the notch, its top edge at the top of the screen, its shoulders beside it. On a wide
  /// notch it is wider.
  @Test
  func aCardHangsFromTheMiddleOfTheNotch() {
    let notch = CGRect(x: 663.5, y: 950, width: 185, height: 32)
    let place = CardPlace.notch(notch, earWidth: 0)
    #expect(place.cardWidth == 440 && place.lineWidth == 400)
    let frame = place.frame(for: CGSize(width: 440, height: 205))
    #expect(frame.midX == notch.midX && frame.maxY == screen.maxY)
    #expect(frame.size == CGSize(width: 460, height: 205))
    #expect(place.bud(for: CGSize(width: 440, height: 205)) == CGRect(x: 127.5, y: 0, width: 185, height: 32))
    #expect(place.with(earWidth: 50).bud(for: CGSize(width: 440, height: 205)) == CGRect(x: 77.5, y: 0, width: 285, height: 32))
    let wide = CardPlace.notch(CGRect(x: 790, y: 1137, width: 220, height: 32), earWidth: 0)
    #expect(wide.cardWidth == 460 && wide.lineWidth == 420)
    #expect(wide.frame(for: CGSize(width: 460, height: 205)).midX == 900)
  }

  /// The ears that stay above a card lie on the straight part of its top edge, however wide they are.
  @Test
  func wideEarsWidenACard() {
    let notch = CGRect(x: 663.5, y: 950, width: 185, height: 32)
    // A running timer's leave a card as it is; a line makes room for them.
    let timer = CardPlace.notch(notch, earWidth: 80)
    #expect(timer.cardWidth == 440 && timer.lineWidth == 425)
    let wide = CardPlace.notch(notch, earWidth: 100)
    #expect(ScreenGeometry.earsFrame(notch: notch, earWidth: 100, shoulder: 10).width == 405)
    #expect(wide.cardWidth == 465 && wide.lineWidth == 465)
  }

  /// Under the menu bar icon a card is centered as far as the screen's sides let it; it grows from right under the icon.
  @Test
  func aCardUnderTheMenuBarIconStaysOnScreen() {
    let visible = CGRect(x: 0, y: 0, width: 1512, height: 957)
    let size = CGSize(width: 440, height: 173)
    func place(iconAt x: CGFloat) -> CardPlace {
      .menuBar(icon: CGRect(x: x, y: 957, width: 22, height: 25), visibleFrame: visible)
    }
    #expect(place(iconAt: 700).cardWidth == 440 && place(iconAt: 700).lineWidth == 400)
    #expect(place(iconAt: 700).frame(for: size) == CGRect(x: 491, y: 778, width: 440, height: 173))
    #expect(place(iconAt: 700).bud(for: size) == CGRect(x: 190, y: 0, width: 60, height: 20))
    #expect(place(iconAt: 1490).frame(for: size).maxX == 1504 && place(iconAt: 1490).bud(for: size).maxX == 440)
    #expect(place(iconAt: 0).frame(for: size).minX == 8 && place(iconAt: 0).bud(for: size).minX == 0)
  }
}
