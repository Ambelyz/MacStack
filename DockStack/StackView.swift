import AppKit
import SwiftUI

struct StackView: View {
    let model: PresentationModel
    let store: AppStore
    @Bindable var settings: SettingsStore
    let onLaunch: (AppEntry) -> Void
    let onResize: () -> Void
    let onOpenManager: () -> Void
    let onOpenSettings: () -> Void

    @Environment(GlassPreferences.self) private var glass
    @State private var targeted = false
    @State private var hoveredID: String?
    @State private var tileFrames: [String: CGRect] = [:]

    private static let slide: CGFloat = 28
    private static let spring = Animation.spring(response: 0.32, dampingFraction: 0.8)
    private var position: DockPosition { model.position }
    private var horizontal: Bool { position == .bottom }

    private var openFolder: ResolvedFolder? { store.folder(id: model.openFolder) }

    private var size: CGSize {
        FloatingPanel.contentSize(count: store.barItems.count, iconSize: settings.iconSize, showNames: settings.showNames,
                                  openFolderApps: openFolder.map { $0.apps.count + $0.shortcuts.count },
                                  position: position, visible: model.visibleSize)
    }

    private var radius: CGFloat {
        openFolder != nil ? FloatingPanel.cardRadius
            : FloatingPanel.barRadius(thickness: FloatingPanel.thickness(iconSize: settings.iconSize, showNames: settings.showNames, horizontal: horizontal))
    }

    var body: some View {
        let size = size
        let shown = model.isPresented
        // Everything derives from this one bool so the controller's close completion stays in charge.
        let hiddenMotion = !shown && !glass.reduceMotion
        let isCard = openFolder != nil
        let hidden = hiddenMotion && !isCard
        container(size)
            .frame(width: size.width, height: size.height)
            // Like the website demo: size changes are instant, only the position animates.
            .animation(nil, value: size)
            // The card fades faster (0.22 s) than it moves (0.42 s).
            .opacity(shown ? 1 : 0)
            .animation(glass.reduceMotion ? nil : .easeInOut(duration: 0.22), value: shown)
            // Animated by the controller's withAnimation so its completion handler fires.
            // Materialize: blurred, squashed toward the Dock edge (more along the bar than across), then settles.
            // With Reduce Transparency the surface stays sharp; only the tiles blur.
            .blur(radius: hidden && !glass.style.solid ? 18 : 0, opaque: false)
            .offset(x: hidden ? offsetX : 0, y: hidden ? offsetY : (hiddenMotion ? 14 : 0))
            .scaleEffect(x: hidden ? (horizontal ? 0.82 : 0.90) : (hiddenMotion ? 0.9 : 1),
                         y: hidden ? (horizontal ? 0.90 : 0.82) : (hiddenMotion ? 0.9 : 1),
                         anchor: isCard ? .bottom : anchor)
            .padding(FloatingPanel.insets(for: position))
            // Anchored at the Dock edge so a bar<->card resize grows away from the Dock.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: windowAlignment)
            .onChange(of: store.revision) { onResize() }
            .onChange(of: model.openFolder) { onResize() }
            .onChange(of: settings.iconSize) { onResize() }
            .onChange(of: settings.showNames) { onResize() }
            .onChange(of: model.isPresented) { if !model.isPresented { hoveredID = nil } }
    }

    // Translate toward the Dock edge so the bar appears to grow out of the icon.
    private var offsetX: CGFloat { position == .left ? -Self.slide : position == .right ? Self.slide : 0 }
    private var offsetY: CGFloat { position == .bottom ? Self.slide : 0 }
    private var anchor: UnitPoint {
        switch position {
        case .bottom: .bottom
        case .left: .leading
        case .right: .trailing
        }
    }
    private var windowAlignment: Alignment {
        switch position {
        case .bottom: .bottom
        case .left: .leading
        case .right: .trailing
        }
    }

    private func container(_ size: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack {
            if let folder = openFolder {
                FolderCard(folder: folder, model: model, store: store, settings: settings,
                           onLaunch: onLaunch)
                    .id(folder.id).transition(.opacity)
            } else {
                bar.transition(.opacity)
            }
        }
        .animation(nil, value: model.openFolder)
        .frame(width: size.width, height: size.height)
        .modifier(GlassBackground(shape: shape, container: true))
        .overlay(shape.strokeBorder(Color.white.opacity(targeted ? 0.85 : 0), lineWidth: 2).allowsHitTesting(false))
        .coordinateSpace(name: "bar")
        .onPreferenceChange(TileFrameKey.self) { tileFrames = $0 }
        .overlay(alignment: .top) { banner(size) }
        .overlay(alignment: .topLeading) { tooltip(size) }
        .dropDestination(for: URL.self) { urls, _ in
            let result = DropValidator.validate(urls, excluding: store.bundleIDs)
            // Finder drops land in the open folder, otherwise at the end of the bar.
            store.handleDrop(result, intoFolder: openFolder?.id)
            return !result.accepted.isEmpty
        } isTargeted: { targeted = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("MacStack")
    }

    // MARK: Bar

    private var bar: some View {
        let overflow = FloatingPanel.barLength(count: store.barItems.count, iconSize: settings.iconSize,
                                               showNames: settings.showNames, horizontal: horizontal)
            > FloatingPanel.maxBarLength(horizontal: horizontal, visible: model.visibleSize)
        let thickness = FloatingPanel.thickness(iconSize: settings.iconSize, showNames: settings.showNames, horizontal: horizontal)
        return stack {
            tiles(overflow: overflow)
            separator(thickness: thickness)
            gearButton
        }
        .padding(FloatingPanel.barPadding)
    }

    private func stack<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let layout = horizontal ? AnyLayout(HStackLayout(spacing: FloatingPanel.tileSpacing))
                                : AnyLayout(VStackLayout(spacing: FloatingPanel.tileSpacing))
        return layout { content() }
    }

    @ViewBuilder
    private func tiles(overflow: Bool) -> some View {
        if store.barItems.isEmpty {
            emptyState
        } else if overflow {
            ScrollView(horizontal ? .horizontal : .vertical, showsIndicators: false) { tileStack }
                .scrollClipDisabled()
        } else {
            tileStack
        }
    }

    private var tileStack: some View {
        let highlight = max(radius - FloatingPanel.barPadding, 8)
        return stack {
            ForEach(Array(store.barItems.enumerated()), id: \.element.id) { index, item in
                let hover: (Bool) -> Void = { hoveredID = $0 ? item.id : (hoveredID == item.id ? nil : hoveredID) }
                switch item {
                case .app(let entry):
                    AppTile(id: entry.id, name: entry.name, appURL: entry.url, index: index, isPresented: model.isPresented,
                            iconSize: settings.iconSize, showName: settings.showNames, highlightRadius: highlight, onHover: hover,
                            onLaunch: { onLaunch(entry) }, menu: AnyView(appMenu(entry)))
                case .link(let link):
                    AppTile(id: link.id.uuidString, name: link.name, appURL: link.fileURL, index: index, isPresented: model.isPresented,
                            iconSize: settings.iconSize, showName: settings.showNames, highlightRadius: highlight, onHover: hover,
                            onLaunch: { store.open(link) }, menu: AnyView(linkMenu(link)))
                case .folder(let folder):
                    FolderTile(folder: folder, index: index, isPresented: model.isPresented, iconSize: settings.iconSize,
                               showName: settings.showNames, highlightRadius: highlight, onHover: hover,
                               onOpen: { open(folder, rename: false) }, onRename: { open(folder, rename: true) },
                               onDelete: { store.deleteFolder(folder.id) })
                }
            }
        }
    }

    private func open(_ folder: ResolvedFolder, rename: Bool) {
        model.focusTitle = rename
        model.openFolder = folder.id
    }

    @ViewBuilder
    private func appMenu(_ entry: AppEntry) -> some View {
        Button("Nouveau dock avec \(entry.name)") {
            if let id = store.createFolder(with: entry) {
                model.focusTitle = true
                model.openFolder = id
            }
        }
        if !store.folders.isEmpty {
            Menu("Ajouter au dock") {
                ForEach(store.folders) { folder in
                    Button(folder.name) { store.addToFolder(folder.id, app: entry) }
                }
            }
        }
        Button("Retirer du groupe") { store.remove(entry) }
    }

    @ViewBuilder
    private func linkMenu(_ link: StackLink) -> some View {
        Button("Retirer de la barre") { store.removeLink(link.id) }
    }

    private var emptyState: some View {
        let content = Group {
            Image(systemName: "square.and.arrow.down").font(.system(size: 20))
            Text("Déposez des apps ici")
                .font(.system(size: horizontal ? 13 : 11, weight: .medium))
                .multilineTextAlignment(.center)
                .lineLimit(horizontal ? 1 : 3)
        }
        return Group {
            if horizontal { HStack(spacing: 8) { content } } else { VStack(spacing: 6) { content } }
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func separator(thickness: CGFloat) -> some View {
        let length = thickness * 0.6
        return Rectangle().fill(Color.white.opacity(0.2))
            .frame(width: horizontal ? FloatingPanel.separatorThickness : length,
                   height: horizontal ? length : FloatingPanel.separatorThickness)
    }

    private var gearButton: some View {
        Button(action: onOpenManager) {
            Image(systemName: "gearshape")
                .font(.system(size: 17))
                .frame(width: FloatingPanel.gearSize, height: FloatingPanel.gearSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .overlay(alignment: .topTrailing) {
            if model.showsStatus {
                Circle().fill(Color.orange).frame(width: 8, height: 8).offset(x: -2, y: 2).allowsHitTesting(false)
            }
        }
        .accessibilityLabel("Gérer les docks")
        .accessibilityValue(model.showsStatus ? "Attention requise" : "")
    }

    // MARK: Overlays (drawn in the transparent inset, so the panel does not grow)

    @ViewBuilder
    private func banner(_ size: CGSize) -> some View {
        if let message = store.lastError {
            Text(message)
                .font(.system(size: 11, weight: .medium))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .frame(maxWidth: size.width + 2 * FloatingPanel.padding - 16)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(GlassBackground(shape: Capsule()))
                // Above the bar: for a bottom Dock that is the side away from it, and vertical bars have no room beside.
                .alignmentGuide(.top) { $0.height + 8 }
                .transition(.opacity)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    @ViewBuilder
    private func tooltip(_ size: CGSize) -> some View {
        if let id = hoveredID, let frame = tileFrames[id], settings.showTooltips, openFolder == nil, store.lastError == nil,
           let name = store.items.first(where: { $0.id == id })?.name {
            let width = TooltipPlacement.width(for: name, maxWidth: horizontal ? nil : FloatingPanel.farSideInset - 16)
            let tipSize = CGSize(width: width, height: TooltipPlacement.height)
            let origin = TooltipPlacement.origin(tile: frame, size: tipSize, container: model.contentFrame,
                                                 visible: model.visibleFrame, position: position)
            Text(name)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: width, height: TooltipPlacement.height)
                .modifier(GlassBackground(shape: Capsule()))
                .offset(x: origin.x, y: origin.y)
                .allowsHitTesting(false)
                .accessibilityLabel(name)
        }
    }
}
