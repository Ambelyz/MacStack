import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Apps of the main bar (`dock == nil`) or of one dock, with add, remove, move and Finder drops.
struct DockAppsList: View {
    let store: AppStore
    let apps: [AppEntry]
    let dock: UUID?
    var links: [StackLink] = []

    @State private var message: String?
    @State private var messageTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if apps.isEmpty && links.isEmpty {
                Text("Aucune app. Ajoutez-en ou déposez des fichiers .app ici.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 56)
            } else {
                ForEach(apps) { app in row(app) }
                ForEach(links) { link in shortcutRow(link) }
            }
            HStack {
                Button("Ajouter une app…", action: pick)
                if dock != nil {
                    Button("Ajouter un raccourci…", action: pickShortcuts)
                }
                if let message {
                    Text(message).font(.caption).foregroundStyle(.secondary).accessibilityAddTraits(.updatesFrequently)
                }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in add(urls); return true }
    }

    private func row(_ app: AppEntry) -> some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 28, height: 28)
            Text(app.name)
            Spacer()
            Button { store.remove(app) } label: { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless)
                .accessibilityLabel("Retirer \(app.name)")
        }
        .contextMenu {
            Menu("Déplacer vers") {
                if dock != nil { Button("Barre principale") { store.moveApp(app, toDock: nil) } }
                ForEach(store.folders.filter { $0.id != dock }) { d in
                    Button(d.name) { store.moveApp(app, toDock: d.id) }
                }
            }
            Button("Retirer du groupe") { store.remove(app) }
        }
    }

    private func shortcutRow(_ link: StackLink) -> some View {
        HStack(spacing: 10) {
            if let fileURL = link.fileURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: fileURL.path))
                    .resizable().frame(width: 28, height: 28)
            }
            Text(link.name)
            Spacer()
            Button { store.removeLink(link.id) } label: { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless)
                .accessibilityLabel("Retirer \(link.name)")
        }
    }

    private func pick() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Ajouter"
        guard panel.runModal() == .OK else { return }
        add(panel.urls)
    }

    private func pickShortcuts() {
        guard let dock else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "crwebloc") ?? .data,
                                     UTType(filenameExtension: "webloc") ?? .data]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Desktop")
        panel.prompt = "Ajouter"
        guard panel.runModal() == .OK else { return }
        store.addShortcuts(from: panel.urls, intoDock: dock)
    }

    // Same validator as the panel's drops; feedback shows inline because the panel banner is not visible here.
    private func add(_ urls: [URL]) {
        let result = DropValidator.validate(urls, excluding: store.bundleIDs)
        let unresolved = store.add(bundleIDs: result.accepted, intoFolder: dock)
        guard let text = result.message(unresolved: unresolved) else { return }
        message = text
        messageTask?.cancel()
        messageTask = Task {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { message = nil }
        }
    }
}
