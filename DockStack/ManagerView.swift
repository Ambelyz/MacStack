import AppKit
import SwiftUI

/// The "MacStack" window: sidebar with the docks, detail editor on the right.
struct ManagerView: View {
    let store: AppStore

    private enum Selection: Hashable { case dock(UUID) }

    @State private var selection: Selection? = nil
    @State private var confirmDelete = false
    @State private var focusName = false

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("Docks") {
                    ForEach(store.folders) { dock in
                        Label {
                            Text(dock.name)
                        } icon: {
                            DockLogo(folder: dock, size: 20, glassSquare: false)
                        }
                        .tag(Selection.dock(dock.id))
                    }
                    .onMove { source, destination in
                        if let from = source.first { store.moveDock(from: from, to: destination) }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 300)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 4) {
                    Button(action: addDock) { Image(systemName: "plus").frame(width: 28, height: 28).contentShape(Rectangle()) }
                        .accessibilityLabel("Nouveau dock")
                    Button(action: removeSelected) { Image(systemName: "minus").frame(width: 28, height: 28).contentShape(Rectangle()) }
                        .disabled(selectedDock == nil)
                        .accessibilityLabel("Supprimer le dock")
                    Spacer()
                }
                .buttonStyle(.borderless)
                .padding(8)
            }
        } detail: {
            detail
        }
        .onAppear {
            if selection == nil, let first = store.folders.first { selection = .dock(first.id) }
        }
        .frame(minWidth: 640, minHeight: 420)
        .confirmationDialog("Supprimer le dock « \(selectedDock?.name ?? "") » ?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) { deleteSelected() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Ses apps retournent dans la barre principale. Ses raccourcis seront retirés. Rien n'est désinstallé.")
        }
    }

    private var selectedDock: ResolvedFolder? {
        if case .dock(let id) = selection { store.folder(id: id) } else { nil }
    }

    @ViewBuilder
    private var detail: some View {
        if let dock = selectedDock {
            DockEditor(store: store, dock: dock, focusName: $focusName).id(dock.id)
        } else { ContentUnavailableView("Aucun dock", systemImage: "square.dashed") }
    }

    private func addDock() {
        let id = store.createDock(name: "Nouveau dock")
        focusName = true
        selection = .dock(id)
    }

    private func removeSelected() {
        guard let dock = selectedDock else { return }
        if store.storedAppCount(of: dock.id) + store.storedShortcutCount(of: dock.id) > 0 {
            confirmDelete = true
        } else {
            deleteSelected()
        }
    }

    private func deleteSelected() {
        guard let dock = selectedDock else { return }
        selection = store.folders.first { $0.id != dock.id }.map { .dock($0.id) }
        store.deleteFolder(dock.id)
    }
}
