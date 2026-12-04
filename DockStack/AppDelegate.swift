import AppKit
import SwiftUI
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "lifecycle")

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store: AppStore
    private let settings: SettingsStore
    private let glass: GlassPreferences
    private lazy var controller = PanelController(store: store, settings: settings, glass: glass,
                                                   openManager: { [weak self] in self?.showManager() },
                                                   openSettings: { [weak self] in self?.showSettings() })
    private lazy var managerWindow = AuxWindow(
        title: "DockStack", size: NSSize(width: 780, height: 520), minSize: NSSize(width: 640, height: 420),
        autosaveName: "dockstack.manager") { [store, glass, settings] in
            NSHostingView(rootView: ManagerView(store: store).environment(glass).environment(settings))
        }
    private lazy var settingsWindow = AuxWindow(
        title: "Réglages", size: NSSize(width: 540, height: 460), minSize: NSSize(width: 540, height: 460),
        autosaveName: "dockstack.settings") { [glass, settings] in
            NSHostingView(rootView: SettingsView(settings: settings, glass: glass).environment(glass))
        }

    private var dockTiles: DockTileSync?
    private var statusItem: NSStatusItem?
    private var storeObserver: NSObjectProtocol?
    private var instanceDockID: UUID? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "DockStackDockID") as? String else { return nil }
        return UUID(uuidString: raw)
    }
    private var isPrimaryInstance: Bool { Bundle.main.bundleIdentifier == "com.example.DockStack" }

    override init() {
        let settings = SettingsStore()
        self.settings = settings
        glass = GlassPreferences(settings: settings)
        store = AppStore()
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Background app: no Dock icon of its own (docks are pinned files), a menu bar item instead.
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = makeMenu()
        storeObserver = DistributedNotificationCenter.default().addObserver(
            forName: AppPreferences.storeChanged, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.store.refreshFromPersistence() } }
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(dockOpeningNotification(_:)),
            name: AppPreferences.dockOpening,
            object: nil,
            suspensionBehavior: .deliverImmediately
        )

        if isPrimaryInstance {
            makeStatusItem()
            DockAutohide.restoreIfNeeded()
            dockTiles = DockTileSync(store: store)
            // A Dock click that launches the app sends no reopen event, so show the panel now.
            if settings.openOnLaunch { controller.present() }
            if !AccessibilityPrompt.isTrusted { AccessibilityPrompt.requestOnce() }
        } else if let instanceDockID {
            store.reload()
            announceDockOpening(instanceDockID)
            controller.present(dock: instanceDockID)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        store.refreshFromPersistence()
        settings.refreshFromPersistence()
        glass.refresh(force: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        log.notice("Reopen: state \(String(describing: self.controller.state), privacy: .public), visibleWindows \(flag)")
        if let instanceDockID {
            announceDockOpening(instanceDockID)
            controller.present(dock: instanceDockID)
        }
        else { controller.toggle() }
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        // dockstack://dock/<uuid>: a dock tile on the macOS Dock was clicked.
        if let url = urls.first(where: { $0.scheme == "dockstack" }) {
            if url.host == "dock", let id = UUID(uuidString: url.lastPathComponent) {
                announceDockOpening(id)
                controller.present(dock: id)
            }
            return
        }
        // A pinned "<name>.dockstack" file (its content is the dock id): opens the card with no app launch.
        if let file = urls.first(where: { $0.pathExtension == "dockstack" }) {
            let raw = (try? String(contentsOf: file, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let id = UUID(uuidString: raw) { controller.present(dock: id) }
            return
        }
        // Nothing accepted and nothing to report: don't pop the panel open for nothing.
        if store.handleDrop(DropValidator.validate(urls, excluding: store.bundleIDs)) { controller.present() }
    }

    private func makeStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "square.stack.3d.up", accessibilityDescription: "DockStack")
        image?.isTemplate = true
        item.button?.image = image
        let menu = NSMenu()
        menu.addItem(withTitle: "Gérer les docks…", action: #selector(showManager), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Réglages…", action: #selector(showSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quitter DockStack", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    private func announceDockOpening(_ dockID: UUID) {
        guard let bundleID = Bundle.main.bundleIdentifier else { return }
        log.notice("Opening dock \(dockID.uuidString, privacy: .public)")
        DistributedNotificationCenter.default().postNotificationName(
            AppPreferences.dockOpening,
            object: nil,
            userInfo: ["bundleID": bundleID, "dockID": dockID.uuidString],
            deliverImmediately: true
        )
    }

    @objc private func dockOpeningNotification(_ notification: Notification) {
        guard instanceDockID != nil,
              let openedBy = notification.userInfo?["bundleID"] as? String,
              openedBy != Bundle.main.bundleIdentifier else { return }
        log.notice("Closing this dock because instance \(openedBy, privacy: .public) opened another")
        controller.dismiss(reason: "another dock opened")
    }

    // Opening a window makes the panel resign key; dismissing first keeps that clean.
    @objc private func showSettings() {
        controller.dismiss(reason: "settings window")
        settingsWindow.show()
    }

    @objc private func showManager() {
        controller.dismiss(reason: "manager window")
        managerWindow.show()
    }

    private func makeMenu() -> NSMenu {
        let name = ProcessInfo.processInfo.processName
        let main = NSMenu()

        let app = NSMenu()
        app.addItem(withTitle: "À propos de \(name)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Gérer les docks…", action: #selector(showManager), keyEquivalent: "d").target = self
        app.addItem(withTitle: "Réglages…", action: #selector(showSettings), keyEquivalent: ",").target = self
        app.addItem(.separator())
        app.addItem(withTitle: "Quitter \(name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        addSubmenu(app, to: main, title: name)

        // Text fields in the windows need the standard editing shortcuts.
        let edit = NSMenu(title: "Édition")
        edit.addItem(withTitle: "Annuler", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Couper", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copier", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Coller", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Tout sélectionner", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        addSubmenu(edit, to: main, title: "Édition")

        let window = NSMenu(title: "Fenêtre")
        window.addItem(withTitle: "Fermer", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Placer dans le Dock", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        addSubmenu(window, to: main, title: "Fenêtre")
        NSApp.windowsMenu = window
        return main
    }

    private func addSubmenu(_ menu: NSMenu, to main: NSMenu, title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        main.addItem(item)
    }
}
