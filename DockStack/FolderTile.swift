import AppKit
import SwiftUI

/// A dock in the bar: its logo in its color on a rounded glass square.
struct FolderTile: View {
    let folder: ResolvedFolder
    let index: Int
    let isPresented: Bool
    let iconSize: CGFloat
    let showName: Bool
    let highlightRadius: CGFloat
    let onHover: (Bool) -> Void
    let onOpen: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    @State private var hovering = false

    var body: some View {
        let tile = FloatingPanel.tileSize(iconSize: iconSize, showNames: showName)
        Button(action: onOpen) {
            VStack(spacing: 4) {
                DockLogo(folder: folder, size: iconSize)
                if showName {
                    Text(folder.name)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(width: tile.width, height: tile.height)
        }
        .buttonStyle(TileButtonStyle(hovering: hovering, radius: highlightRadius))
        .background(GeometryReader { geo in
            Color.clear.preference(key: TileFrameKey.self, value: [folder.id.uuidString: geo.frame(in: .named("bar"))])
        })
        .onHover { hovering = $0; onHover($0) }
        .onChange(of: isPresented) { if !isPresented { hovering = false } }
        .modifier(TileMaterialize(index: index, isPresented: isPresented))
        .contextMenu {
            Button("Renommer…", action: onRename)
            Button("Supprimer le dock", role: .destructive, action: onDelete)
        }
        .accessibilityLabel("Dock \(folder.name), \(folder.apps.count) apps")
        .accessibilityHint("Ouvre le dock")
        .help(folder.name)
    }
}
