import SwiftUI
import VortexCore
import VortexPlatform

extension View {
  /// A tile's preview on the thumbnail's ground: as wide as the tile, 72 pt high on Home, 100 in the tab.
  func tilePreview(isCompact: Bool) -> some View {
    frame(maxWidth: .infinity, minHeight: isCompact ? 72 : 100, maxHeight: isCompact ? 72 : 100)
      .background(VortexColor.thumbnail)
      .clipShape(RoundedRectangle(cornerRadius: isCompact ? 12 : 14, style: .continuous))
  }
}

/// One thing on the shelf: a preview, its name, its size and age.
struct ShelfTile: View {
  let item: ShelfItem
  let info: FileInfo?
  let isSelected: Bool
  let isFresh: Bool
  let isUnavailable: Bool
  let now: Date
  /// Smaller, for the widget on Home: a lower preview and the name only.
  var isCompact = false
  let dragItems: @MainActor () -> [DragItem]
  let send: @MainActor (ShelfFeature.Action) -> Void
  @State private var isHovered = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      preview
        .tilePreview(isCompact: isCompact)
        .overlay {
          // Around the preview, not over it, so it shows on white images too.
          if isSelected {
            RoundedRectangle(cornerRadius: isCompact ? 15 : 17, style: .continuous)
              .strokeBorder(VortexColor.accent, lineWidth: 2)
              .padding(-3)
          }
        }
        .overlay(alignment: .topTrailing) {
          if isFresh {
            freshDot
              .padding(8)
              .accessibilityHidden(true)
          }
        }
      Self.title(title, isCompact: isCompact)
      if !isCompact {
        details
          .font(.system(size: 11))
          .foregroundStyle(VortexColor.tertiaryText)
          .lineLimit(1)
          .padding(.top, 2)
      }
    }
    .opacity(isUnavailable ? 0.45 : 1)
    .overlay {
      DragSourceArea(
        items: dragItems,
        onClick: { send(.itemClicked(item.id, $0)) },
        onHover: { isHovering in
          isHovered = isHovering
          // A new item counts as seen once the pointer rests on it; the shelf keeps the time.
          if !isHovering {
            send(.itemHoverEnded(item.id))
          } else if isFresh {
            send(.itemHoverStarted(item.id))
          }
        }
      )
    }
    .overlay(alignment: .topTrailing) {
      if isHovered {
        Button {
          send(.removeTapped(item.id))
        } label: {
          Image(systemName: "xmark")
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(VortexColor.secondaryText)
            .frame(width: 24, height: 24)
            .background(Circle().fill(VortexColor.raised))
            .frame(width: 34, height: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text("Remove from the shelf", bundle: .module))
        .accessibilityLabel(Text("Remove from the shelf", bundle: .module))
      }
    }
    .contextMenu { menu }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: title))
    // VoiceOver says what the dot shows.
    .accessibilityValue(isFresh ? Text("New", bundle: .module) + Text(verbatim: " · ") + details : details)
    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    .accessibilityAction { send(.itemClicked(item.id, DragSourceClick(count: 1, modifiers: []))) }
    .accessibilityAction(named: Text("Quick Look", bundle: .module)) { send(.quickLookTapped(item.id)) }
    .accessibilityAction(named: Text("Remove from the shelf", bundle: .module)) { send(.removeTapped(item.id)) }
  }

  // MARK: - Preview

  /// The mark of a new item, until the pointer rests on it, a click or Quick Look shows it. A ring in the preview's
  /// background color keeps it apart from a white or a black picture alike.
  private var freshDot: some View {
    let size: CGFloat = isCompact ? 7 : 8
    return Circle()
      .fill(VortexColor.accent)
      .frame(width: size, height: size)
      .padding(1.5)
      .background(Circle().fill(VortexColor.thumbnail))
  }

  @ViewBuilder
  private var preview: some View {
    switch item.content {
    case .file, .copy:
      if let url = item.fileURL {
        if info?.isDirectory == true {
          FileIcon(url: url)
            .frame(width: 56, height: 56)
        } else {
          FileThumbnail(url: url, size: CGSize(width: 150, height: 100)) {
            if url.pathExtension.isEmpty {
              FileIcon(url: url)
                .frame(width: 48, height: 48)
            } else {
              Self.extensionLabel(url.pathExtension)
            }
          }
        }
      }
    case let .text(text):
      Self.textPreview(text)
    case let .link(url):
      Self.linkPreview(url.host() ?? url.absoluteString)
    }
  }

  private var title: String {
    switch item.content {
    case .file, .copy:
      item.fileURL.map(FileName.shown) ?? ""
    case let .text(text):
      Self.firstLine(of: text)
    case let .link(url):
      url.host() ?? url.absoluteString
    }
  }

  // MARK: - The look, which the sample on Home shares

  /// A file's extension where Quick Look has no picture of it: ".pdf".
  static func extensionLabel(_ pathExtension: String) -> some View {
    Text(verbatim: "." + pathExtension.lowercased())
      .font(.system(size: 18, weight: .light, design: .monospaced))
      .foregroundStyle(VortexColor.secondaryText)
      .lineLimit(1)
      .padding(.horizontal, 8)
  }

  /// A text's first lines.
  static func textPreview(_ text: String) -> some View {
    Text(verbatim: String(text.prefix(400)).trimmingCharacters(in: .whitespacesAndNewlines))
      .font(.system(size: 10.5, design: .monospaced))
      .foregroundStyle(VortexColor.secondaryText)
      .lineLimit(5)
      .padding(10)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  /// A link's site under the link's symbol.
  static func linkPreview(_ site: String) -> some View {
    VStack(spacing: 8) {
      Image(systemName: "link")
        .font(.system(size: 16))
      Text(verbatim: site)
        .font(.system(size: 11, weight: .medium))
        .lineLimit(1)
        .padding(.horizontal, 10)
    }
    .foregroundStyle(VortexColor.secondaryText)
  }

  /// A text's name: its first line.
  static func firstLine(of text: String) -> String {
    text.prefix(200).split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
  }

  /// The name under the preview: smaller and quieter on Home.
  static func title(_ title: String, isCompact: Bool) -> some View {
    Text(verbatim: title)
      .font(.system(size: isCompact ? 11 : 12, weight: isCompact ? .regular : .medium))
      .foregroundStyle(isCompact ? VortexColor.secondaryText : VortexColor.primaryText)
      .lineLimit(1)
      .truncationMode(.middle)
      .padding(.top, isCompact ? 6 : 8)
  }

  /// "48.2 MB · now", "Folder · 2 h", "Not found".
  private var details: Text {
    if isUnavailable {
      return Text("Not found", bundle: .module)
    }
    var parts: [Text] = []
    if let info {
      if info.isDirectory {
        parts.append(Text("Folder", bundle: .module))
      } else if let size = info.size {
        parts.append(Text(size, format: .byteCount(style: .file)))
      }
    }
    parts.append(Text(age: item.addedAt, now: now))
    if item.isPinned {
      parts.append(Text(Image(systemName: "pin.fill")))
    }
    return parts.dropFirst().reduce(parts[0]) { $0 + Text(verbatim: " · ") + $1 }
  }

  @ViewBuilder
  private var menu: some View {
    if item.fileURL != nil {
      Button {
        send(.quickLookTapped(item.id))
      } label: {
        Text("Quick Look", bundle: .module)
      }
      .disabled(isUnavailable)
      Button {
        send(.showInFinderTapped(item.id))
      } label: {
        Text("Show in Finder", bundle: .module)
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
      // Like Finder: the menu of a selected item acts on the whole selection.
      send(isSelected ? .removeSelectedPressed : .removeTapped(item.id))
    } label: {
      Text("Remove from the shelf", bundle: .module)
    }
  }
}
