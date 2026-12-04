import AppKit
import SwiftUI

struct AppTile: View {
    let entry: AppEntry
    let index: Int
    let isPresented: Bool
    let iconSize: CGFloat
    let showName: Bool
    let highlightRadius: CGFloat
    let onHover: (Bool) -> Void
    let onLaunch: () -> Void
    let menu: AnyView

    @State private var icon = NSImage()
    @State private var hovering = false

    var body: some View {
        let tile = FloatingPanel.tileSize(iconSize: iconSize, showNames: showName)
        Button(action: onLaunch) {
            VStack(spacing: 4) {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: iconSize, height: iconSize)
                if showName {
                    Text(entry.name)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(width: tile.width, height: tile.height)
        }
        .buttonStyle(TileButtonStyle(hovering: hovering, radius: highlightRadius))
        .background(GeometryReader { geo in
            Color.clear.preference(key: TileFrameKey.self, value: [entry.id: geo.frame(in: .named("bar"))])
        })
        .onHover { hovering = $0; onHover($0) }
        // orderOut sends no mouse-exit, so hover would otherwise stick across openings.
        .onChange(of: isPresented) { if !isPresented { hovering = false } }
        .modifier(TileMaterialize(index: index, isPresented: isPresented))
        .onAppear { loadIcon() }
        .onChange(of: iconSize) { loadIcon() }
        .contextMenu { menu }
        .accessibilityLabel(entry.name)
        .accessibilityHint("Ouvre l'app")
    }

    private func loadIcon() {
        let image = NSWorkspace.shared.icon(forFile: entry.url.path)
        // Target point size lets AppKit pick the sharpest representation instead of upscaling a small one.
        image.size = NSSize(width: iconSize, height: iconSize)
        icon = image
    }
}
