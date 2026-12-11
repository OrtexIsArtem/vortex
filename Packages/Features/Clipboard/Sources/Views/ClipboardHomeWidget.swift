import ComposableArchitecture
import SwiftUI
import VortexCore
import VortexPlatform

/// The clipboard on Home: the history as one-line rows. A click copies again, a row drags out, its eye shows it in
/// Quick Look, a drop copies.
struct ClipboardHomeWidget: View {
  let store: StoreOf<ClipboardFeature>
  @State private var isTargeted = false
  /// The row under the pointer, the one row that shows its eye. A row the pointer comes to takes it from the one before,
  /// whose leaving may go unheard, as when Quick Look's panel opens over it.
  @State private var hoveredRow: ClipboardItem.ID?
  @Environment(\.isWindowOpen) private var isWindowOpen

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      WidgetTitle()
      if store.items.isEmpty {
        // What to do first: the history fills by itself as the person copies.
        VStack(alignment: .leading, spacing: 4) {
          Text("Nothing copied yet", bundle: .module)
          Text("Copy text, a link, an image or files, and it appears here.", bundle: .module)
        }
        .font(.system(size: 11.5))
        .foregroundStyle(VortexColor.tertiaryText)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 4)
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            // At most 10 pinned, then the newest: 20 rows (`homeItems`); the tab has the rest.
            ForEach(Array(store.homeItems.enumerated()), id: \.element.id) { index, item in
              if index > 0 {
                Hairline().padding(.leading, ClipboardRow.textInset)
              }
              ClipboardRow(
                item: item,
                isUnavailable: store.unavailable.contains(item.id),
                isJustCopied: store.justCopied == item.id,
                wholeText: store.wholeText?.id == item.id ? store.wholeText?.text : nil,
                isHovered: hoveredRow == item.id,
                onHover: { isOver in
                  if isOver {
                    hoveredRow = item.id
                  } else if hoveredRow == item.id {
                    hoveredRow = nil
                  }
                }
              ) { store.send($0, animation: .snappy(duration: 0.25)) }
            }
          }
        }
        .scrollIndicators(.never)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .overlay {
      if isTargeted {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .strokeBorder(VortexColor.accent, lineWidth: 1.5)
          .padding(-6)
          .overlay {
            Text("Release to copy", bundle: .module)
              .font(.system(size: 12, weight: .medium))
              .padding(.horizontal, 10)
              .padding(.vertical, 6)
              .background(Capsule().fill(VortexColor.raised))
          }
          .allowsHitTesting(false)
      }
    }
    .animation(.easeOut(duration: 0.15), value: isTargeted)
    .dropTarget(isTargeted: $isTargeted) { items in
      store.send(.dropped(items))
    }
    .modifier(ClipboardVisibilityTracking(store: store))
    // A window that closes over a row tells it nothing: its eye would still show when the window opens again.
    .onChange(of: isWindowOpen) { _, isOpen in
      if !isOpen { hoveredRow = nil }
    }
  }
}

/// The widget with sample copies, for Home's editor: one of each kind, newest first, drawn as the history's rows draw
/// them, in the app's language. Never the person's history; nothing in it answers the pointer.
struct ClipboardHomeWidgetSample: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      WidgetTitle()
      VStack(spacing: 0) {
        ForEach(Array(Self.items.enumerated()), id: \.offset) { index, item in
          if index > 0 {
            Hairline().padding(.leading, ClipboardRow.textInset)
          }
          // Files by their names as given: the sample's aren't on disk.
          RowFace(
            leading: ClipboardRow.icon(ClipboardRow.symbol(of: item)),
            line: ClipboardRow.line(of: item, fileName: \.lastPathComponent)
          )
          .frame(height: ClipboardRow.height)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  /// A text, a link, a password a password manager marked secret, a file, an image, a command, an address and three
  /// photos.
  private static var items: [ClipboardItem] {
    func item(_ content: ClipboardItem.Content, isSecret: Bool = false) -> ClipboardItem {
      var item = ClipboardItem(id: UUID(), content: content, source: nil, copiedAt: .distantPast, fingerprint: "")
      item.isConcealed = isSecret
      return item
    }
    func file(_ name: String) -> URL {
      URL(filePath: "/" + name)
    }
    let link = URL(string: String(localized: "https://en.wikipedia.org/wiki/Kyiv", bundle: .module))
    let items: [ClipboardItem?] = [
      item(.text(String(localized: "Meeting moved to 15:30, room 4", bundle: .module))),
      link.map { item(.link($0)) },
      item(.text("sample"), isSecret: true),
      item(.files([file(String(localized: "Invoice March.pdf", bundle: .module))])),
      item(.image(fileName: "Image.png")),
      item(.text("git pull --rebase")),
      item(.text(String(localized: "12 Shevchenko St, apt. 5", bundle: .module))),
      item(.files(["IMG_2041.HEIC", "IMG_2042.HEIC", "IMG_2043.HEIC"].map(file))),
    ]
    return items.compactMap { $0 }
  }
}

/// The widget's name, over its rows.
private struct WidgetTitle: View {
  var body: some View {
    Text("Clipboard", bundle: .module)
      .font(.system(size: 12))
      .foregroundStyle(VortexColor.secondaryText)
      .frame(height: 18)
  }
}

/// A row's look, the history's and the sample's: the picture or the icon in its column, then the start of the item on
/// one line.
private struct RowFace<Leading: View>: View {
  let leading: Leading
  let line: Text

  var body: some View {
    HStack(spacing: ClipboardRow.spacing) {
      leading
        .frame(width: ClipboardRow.leadingWidth)
      line
        .lineLimit(1)
        .truncationMode(.tail)
      Spacer(minLength: 0)
    }
  }
}

/// One item of the history in one line: a tiny picture of an image, an icon for any other kind, and the start of it.
/// Secrets stay dots. Under the pointer, Quick Look's eye shows at its end.
private struct ClipboardRow: View {
  let item: ClipboardItem
  let isUnavailable: Bool
  let isJustCopied: Bool
  /// The whole text of a long item, once read: without it a long text doesn't drag.
  let wholeText: String?
  /// The row is the one under the pointer: its eye shows.
  let isHovered: Bool
  /// The pointer came over the row or left it.
  let onHover: @MainActor (Bool) -> Void
  let send: @MainActor (ClipboardFeature.Action) -> Void

  /// The column of the picture or the icon, as wide as a picture in every row, so all the text starts at one place.
  static let leadingWidth: CGFloat = 22
  static let spacing: CGFloat = 10
  /// Where the text starts; the hairlines between rows start there too.
  static let textInset = leadingWidth + spacing
  static let height: CGFloat = 34
  /// The eye's target: 44 pt wide and as tall as the row, as a taller one would reach into the rows around it.
  static let eyeTarget = CGSize(width: 44, height: height)
  /// What the text leaves the eye at the row's end.
  static let eyeRoom: CGFloat = 28

  private var opensInQuickLook: Bool {
    item.opensInQuickLook(isUnavailable: isUnavailable)
  }

  private var showsEye: Bool {
    isHovered && opensInQuickLook
  }

  var body: some View {
    let line = Self.line(of: item)
    RowFace(leading: leading, line: line)
      .padding(.trailing, showsEye ? Self.eyeRoom : 0)
      .frame(height: Self.height)
      .opacity(isUnavailable ? 0.45 : 1)
      .overlay {
        DragSourceArea(
          // Home has no Show for a secret, so a secret never drags from here.
          items: { isUnavailable ? [] : item.dragItems(isRevealed: false, wholeText: wholeText) },
          onClick: { _ in send(.itemTapped(item.id)) },
          onHover: { isHovered in
            onHover(isHovered)
            // A long text drags out whole: its whole text is read while the pointer is over it.
            if isHovered, item.isTruncated { send(.itemHovered(item.id)) }
          }
        )
      }
      .overlay(alignment: .trailing) {
        if showsEye { eye }
      }
      .contextMenu {
        Button {
          send(.itemTapped(item.id))
        } label: {
          Text("Copy", bundle: .module)
        }
        .disabled(isUnavailable)
        if !item.isConcealed {
          Button {
            send(.quickLookTapped(item.id))
          } label: {
            Text("Quick Look", bundle: .module)
          }
          .disabled(isUnavailable)
        }
        Button {
          send(.pinTapped(item.id))
        } label: {
          item.isPinned ? Text("Unpin", bundle: .module) : Text("Pin", bundle: .module)
        }
        Divider()
        Button {
          send(.deleteTapped(item.id))
        } label: {
          Text("Delete", bundle: .module)
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(item.isConcealed ? Text("Hidden item", bundle: .module) : line)
      .accessibilityHint(Text("Copies it again", bundle: .module))
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { send(.itemTapped(item.id)) }
      .accessibilityActions {
        if opensInQuickLook {
          Button {
            send(.quickLookTapped(item.id))
          } label: {
            Text("Quick Look", bundle: .module)
          }
        }
      }
  }

  /// Quick Look's eye, quiet as the row's icons, at the row's end.
  private var eye: some View {
    Button {
      send(.quickLookTapped(item.id))
    } label: {
      Image(systemName: "eye")
        .font(.system(size: 12))
        .foregroundStyle(VortexColor.secondaryText)
        .frame(width: Self.eyeTarget.width, height: Self.eyeTarget.height, alignment: .trailing)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help(Text("Quick Look", bundle: .module))
    .accessibilityLabel(Text("Quick Look", bundle: .module))
  }

  /// The picture of an image; for anything else, or until the picture is made, the icon of its kind. After a click the
  /// check stands in for the icon, or over the picture.
  @ViewBuilder private var leading: some View {
    if !item.isConcealed, let url = item.imageURL {
      // Quick Look fits the picture inside the size asked and the tile crops it to a square: twice the tile keeps a
      // picture up to twice as wide as tall sharp.
      FileThumbnail(url: url, size: CGSize(width: Self.leadingWidth * 2, height: Self.leadingWidth * 2)) {
        Self.icon("photo")
      }
      .frame(width: Self.leadingWidth, height: Self.leadingWidth)
      .background(VortexColor.thumbnail)
      .overlay {
        if isJustCopied {
          ZStack {
            Color.black.opacity(0.5)
            Image(systemName: "checkmark")
              .font(.system(size: 11, weight: .semibold))
              .foregroundStyle(.white)
          }
          .transition(.opacity)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    } else {
      Self.icon(isJustCopied ? "checkmark" : Self.symbol(of: item))
    }
  }

  static func icon(_ name: String) -> some View {
    Image(systemName: name)
      .font(.system(size: 12))
      .foregroundStyle(VortexColor.tertiaryText)
  }

  /// The icon of the item's kind; a secret's lock.
  static func symbol(of item: ClipboardItem) -> String {
    if item.isConcealed { return "lock" }
    switch item.content {
    case .text: return "text.alignleft"
    case .link: return "link"
    case .image: return "photo"
    case .files: return "doc"
    }
  }

  /// The start of the item in one line; a secret's dots. Files go by `fileName`: the name Finder shows them by.
  static func line(of item: ClipboardItem, fileName: (URL) -> String = FileName.shown) -> Text {
    if item.isConcealed {
      return Text(verbatim: "••••••••").font(.system(size: 12, design: .monospaced))
    }
    switch item.content {
    case let .text(text):
      let line = text.prefix(300).split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
      return Text(verbatim: line).font(.system(size: 11.5, design: .monospaced))
    case let .link(url):
      return Text(verbatim: LinkAddress.readable((url.host() ?? "") + url.path())).font(.system(size: 12))
    case .image:
      return Text("Image", bundle: .module).font(.system(size: 12))
    case let .files(urls):
      let more = urls.count > 1 ? " +\(urls.count - 1)" : ""
      return Text(verbatim: (urls.first.map(fileName) ?? "") + more).font(.system(size: 12))
    }
  }
}
