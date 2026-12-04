import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Inline dock view (same container as the bar): apps and web shortcuts.
struct FolderCard: View {
    let folder: ResolvedFolder
    let model: PresentationModel
    let store: AppStore
    let settings: SettingsStore
    let onLaunch: (AppEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: FloatingPanel.folderSpacing) {
            if folder.apps.isEmpty && folder.shortcuts.isEmpty {
                Text("Glissez des apps ici ou ajoutez des raccourcis dans les réglages.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 56)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: FloatingPanel.folderSpacing) {
                    ForEach(Array(folder.apps.enumerated()), id: \.element.id) { index, entry in
                        AppTile(id: entry.id, name: entry.name, appURL: entry.url, index: index, isPresented: true, iconSize: settings.iconSize,
                                showName: settings.showNames,
                                highlightRadius: max(FloatingPanel.cardRadius - FloatingPanel.folderPadding, 8),
                                onHover: { _ in }, onLaunch: { onLaunch(entry) },
                                menu: AnyView(Group {
                                    Button("Sortir du dock") { store.takeOut(entry) }
                                    Button("Retirer du groupe") { store.remove(entry) }
                                }))
                    }
                    ForEach(Array(folder.shortcuts.enumerated()), id: \.element.id) { index, link in
                        AppTile(id: link.id.uuidString, name: link.name, appURL: link.fileURL,
                                index: folder.apps.count + index, isPresented: true, iconSize: settings.iconSize,
                                showName: settings.showNames,
                                highlightRadius: max(FloatingPanel.cardRadius - FloatingPanel.folderPadding, 8),
                                onHover: { _ in }, onLaunch: { store.open(link) },
                                menu: AnyView(Button("Retirer du dock") { store.removeLink(link.id) }))
                    }
                }
            }
        }
        .padding(FloatingPanel.folderPadding)
    }
}
