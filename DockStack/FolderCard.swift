import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Inline folder view (same container as the bar): a horizontal row of apps; apps are added by dropping them on the card or from Settings.
struct FolderCard: View {
    let folder: ResolvedFolder
    let model: PresentationModel
    let store: AppStore
    let settings: SettingsStore
    let onLaunch: (AppEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: FloatingPanel.folderSpacing) {
            if folder.apps.isEmpty {
                Text("Glissez des apps ici").foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 56)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: FloatingPanel.folderSpacing) {
                    ForEach(Array(folder.apps.enumerated()), id: \.element.id) { index, entry in
                        AppTile(entry: entry, index: index, isPresented: model.isPresented, iconSize: settings.iconSize,
                                showName: settings.showNames,
                                highlightRadius: max(FloatingPanel.cardRadius - FloatingPanel.folderPadding, 8),
                                onHover: { _ in }, onLaunch: { onLaunch(entry) },
                                menu: AnyView(Group {
                                    Button("Sortir du dock") { store.takeOut(entry) }
                                    Button("Retirer du groupe") { store.remove(entry) }
                                }))
                    }
                }
            }
        }
        .padding(FloatingPanel.folderPadding)
    }
}
