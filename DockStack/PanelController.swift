import AppKit
import SwiftUI
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "panel")

enum PanelState { case hidden, opening, shown, closing }

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    private(set) var state = PanelState.hidden
    private var generation = 0

    private let store: AppStore
    private let settings: SettingsStore
    private let glass: GlassPreferences
    private let model = PresentationModel()
    private var panel: FloatingPanel!
    private var observers: [NSObjectProtocol] = []
    // Anchor fixed at open time so later relayouts don't jump with the mouse.
    private var anchorIcon: CGRect?
    private var anchorMouse = CGPoint.zero
    // The clicked dock's Dock tile; nil when opened from the menu.
    private var anchorTarget: (url: URL, title: String)?
    private var anchorScreen: NSScreen?
    private var screenFrames: [CGRect] = []
    private var dockThickness: CGFloat = DockMetrics.fallbackTileSize + DockMetrics.bottomExtra
    private var dockStrip = CGRect.zero
    private var dockAutohides = false
    private var glideTarget: NSRect?
    private var clickMonitor: Any?
    private var cursorExitDelay = DockMetrics.minHideDelay
    private var monitorTask: Task<Void, Never>?
    private var relayoutTask: Task<Void, Never>?

    init(store: AppStore, settings: SettingsStore, glass: GlassPreferences,
         openManager: @escaping () -> Void, openSettings: @escaping () -> Void) {
        self.store = store
        self.settings = settings
        self.glass = glass
        super.init()
        panel = FloatingPanel(rootView: StackView(
            model: model, store: store, settings: settings,
            onLaunch: { [weak self] in self?.launch($0) },
            onResize: { [weak self] in self?.relayout() },
            onOpenManager: openManager, onOpenSettings: openSettings).environment(glass))
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.dismiss(reason: "escape") }

        let screens = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.screenParametersChanged() } }
        let spaces = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.dismiss(reason: "space change") } }
        // Clicking into another app (e.g. a chat input at the bottom of the screen) must not leave the card up.
        let activation = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                if app?.processIdentifier != ProcessInfo.processInfo.processIdentifier { self?.dismiss(reason: "app switch") }
            }
        }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.state == .shown else { return }
                let content = FloatingPanel.inset(self.panel.frame, position: self.model.position)
                if !content.contains(NSEvent.mouseLocation), !self.dockStrip.contains(NSEvent.mouseLocation) { self.dismiss(reason: "click outside") }
            }
        }
        observers = [screens, spaces, activation]
    }

    private var animation: Animation {
        glass.reduceMotion
            ? .easeInOut(duration: 0.15)
            : .timingCurve(0.2, 0.9, 0.25, 1.15, duration: 0.42) // same curve as the website demo
    }

    func toggle() {
        log.notice("Toggle in state \(String(describing: self.state), privacy: .public)")
        switch state {
        case .hidden, .closing:
            anchorTarget = nil
            present()
        case .opening, .shown: dismiss(reason: "toggle")
        }
    }

    /// Opens one dock's card; a Dock tile click lands here.
    func present(dock id: UUID) {
        guard let folder = store.folder(id: id) else { return }
        model.focusTitle = false
        anchorTarget = (DockTileSync.fileURL(id: id, name: folder.name), folder.name)
        switch state {
        case .hidden:
            model.openFolder = id
            present()
        case .closing:
            _ = resolveAnchor()
            model.openFolder = id
            relayout()
            present()
        case .opening, .shown:
            // Another dock was clicked: find its tile first, then swap content and position together,
            // so the new card never shows at the old dock's place.
            _ = resolveAnchor()
            model.openFolder = id
            relayout()
        }
    }

    func present() {
        switch state {
        case .opening, .shown:
            return
        case .closing:
            generation += 1
            if dockAutohides { DockAutohide.suspend() }
            animateIn()
        case .hidden:
            store.reload() // a reinstalled app reappears
            glass.refresh(force: true)
            guard resolveAnchor(), let frame = targetFrame() else { return }
            cursorExitDelay = settings.hideDelayOverride ?? DockMetrics.minHideDelay
            glideTarget = nil
            if dockAutohides { DockAutohide.suspend() }
            generation += 1
            let gen = generation
            state = .opening
            model.isPresented = false
            NSApp.activate()
            panel.setFrame(frame, display: true)
            panel.makeKeyAndOrderFront(nil)
            // Let the hidden state render once so the first animation has a start value;
            // a dismiss landing in the hop must not be overridden.
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, gen == self.generation, self.state == .opening else { return }
                    self.animateIn()
                }
            }
        }
    }

    private func animateIn() {
        guard state != .hidden else { return }
        let gen = generation
        state = .opening
        startFollowingCursor()
        withAnimation(animation, completionCriteria: .logicallyComplete) {
            model.isPresented = true
        } completion: { [weak self] in
            MainActor.assumeIsolated { self?.finishOpening(gen) }
        }
        scheduleWatchdog(gen, expecting: .opening) { $0.finishOpening(gen) }
    }

    private func finishOpening(_ gen: Int) {
        guard gen == generation, state == .opening else { return }
        state = .shown
        if !panel.isKeyWindow, NSApp.isActive { panel.makeKey() }
        if !panel.isKeyWindow, NSApp.activationPolicy() == .regular {
            // A non-key floating panel would never get a resign event and could stay forever.
            log.error("Panel is not key after opening; dismissing")
            dismiss(reason: "not key")
        } else if !panel.isKeyWindow {
            // Accessory apps cannot always own key status. Their nonactivating panel remains
            // visible and receives pointer interaction without placing the app in the Dock.
            log.notice("Accessory panel remains visible without key status")
        }
    }

    func dismiss(reason: String) {
        guard state == .opening || state == .shown else { return }
        log.notice("Dismiss: \(reason, privacy: .public)")
        generation += 1
        let gen = generation
        state = .closing
        stopFollowingCursor()
        DockAutohide.restore()
        withAnimation(animation, completionCriteria: .logicallyComplete) {
            model.isPresented = false
        } completion: { [weak self] in
            MainActor.assumeIsolated { self?.finalizeClose(gen) }
        }
        // Completion is not guaranteed under reduce motion or interruption.
        scheduleWatchdog(gen, expecting: .closing) { $0.finalizeClose(gen) }
    }

    /// Hides the panel after the cursor leaves it; no Accessibility permission is needed.
    private func startFollowingCursor() {
        stopFollowingCursor()
        let hideDelay = cursorExitDelay
        let gen = generation
        monitorTask = Task { [weak self] in
            var decider = CursorHideDecider(hideDelay: hideDelay)
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(120))
                guard let self, !Task.isCancelled, gen == self.generation,
                      self.state == .opening || self.state == .shown else { return }
                let mouse = NSEvent.mouseLocation
                let content = FloatingPanel.inset(self.panel.frame, position: self.model.position)
                // Keep the panel through its entrance and while its app picker is attached.
                let alive = self.state == .opening || self.panel.attachedSheet != nil
                    || DockMetrics.isAlive(mouse: mouse, content: content, strip: self.dockStrip)
                if decider.tick(alive: alive, now: ProcessInfo.processInfo.systemUptime) {
                    self.dismiss(reason: "cursor left MacStack")
                    return
                }
            }
        }
    }

    private func stopFollowingCursor() {
        monitorTask?.cancel()
        monitorTask = nil
    }

    private func finalizeClose(_ gen: Int) {
        guard gen == generation, state == .closing else { return }
        stopFollowingCursor()
        panel.orderOut(nil)
        model.openFolder = nil
        state = .hidden
    }

    // Spring settles in roughly twice its response; slack covers scheduling delays.
    private var watchdogDelay: Double {
        max(0.6, (glass.reduceMotion ? 0.15 : 0.42) + 0.3)
    }

    private func scheduleWatchdog(_ gen: Int, expecting: PanelState, _ body: @escaping @MainActor (PanelController) -> Void) {
        let delay = watchdogDelay
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, gen == self.generation, self.state == expecting else { return }
            log.error("Animation completion did not fire (gen \(gen), state \(String(describing: self.state), privacy: .public)); finalizing from watchdog")
            body(self)
        }
    }

    private func launch(_ entry: AppEntry) {
        dismiss(reason: "launch")
        Task { [store, weak self] in
            // Re-show the panel so the inline failure message is visible.
            if await !store.launch(entry) { self?.present() }
        }
    }

    private func relayout() {
        guard state != .hidden, let target = targetFrame() else { return }
        relayoutTask?.cancel()
        let current = panel.frame
        if state == .shown, !glass.reduceMotion, target != current {
            // Like the website demo: the card glides to the new tile over 0.5 s.
            guard target != glideTarget else { return }
            glideTarget = target
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.5
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
                panel.animator().setFrame(target, display: true)
            }
            return
        }
        guard target.width < current.width - 0.5 || target.height < current.height - 0.5 else {
            panel.setFrame(target, display: true)
            return
        }
        // Shrinking: keep the larger frame while the content animates down so it is not clipped, then trim.
        panel.setFrame(current.union(target), display: true)
        let gen = generation
        relayoutTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard let self, !Task.isCancelled, gen == self.generation, self.state != .hidden,
                  let final = self.targetFrame() else { return }
            self.panel.setFrame(final, display: true)
        }
    }

    /// Picks icon/mouse anchor and screen once per opening.
    private func resolveAnchor() -> Bool {
        model.axTrusted = AccessibilityPrompt.isTrusted
        model.anchorDegraded = false
        anchorMouse = NSEvent.mouseLocation
        anchorIcon = nil
        switch DockAnchor.ownIconFrame(target: anchorTarget) {
        case .ok(let frame): anchorIcon = frame
        // Hidden Dock: the tile's position along the Dock is still right, the other axis comes from the Dock thickness.
        case .offscreen(let frame): anchorMouse = CGPoint(x: frame.midX, y: frame.midY)
        case .untrusted: break
        case .degraded: model.anchorDegraded = true
        }
        let point = anchorIcon.map { CGPoint(x: $0.midX, y: $0.midY) } ?? anchorMouse
        anchorScreen = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
        guard let screen = anchorScreen else {
            log.error("No screen available; panel not shown")
            return false
        }
        model.position = DockPosition.detect(on: screen)
        model.visibleFrame = screen.visibleFrame
        let prefs = DockPrefs.read()
        dockAutohides = prefs.autohide
        let inset = DockMetrics.inset(position: model.position, frame: screen.frame, visible: screen.visibleFrame)
        dockThickness = DockMetrics.thickness(position: model.position, inset: inset, tileSize: prefs.tileSize)
        dockStrip = DockMetrics.strip(position: model.position, screenFrame: screen.frame, thickness: dockThickness)
        log.notice("Dock thickness \(self.dockThickness, privacy: .public) from \(inset > 0.5 ? "visibleFrame inset" : (prefs.tileSize != nil ? "tilesize estimate" : "fallback tile size"), privacy: .public)")
        screenFrames = NSScreen.screens.map(\.frame)
        return true
    }

    /// The Dock resizing or our own icon appearing in it also posts this notification (visible area only);
    /// closing then would kill a panel opened by the very Dock click that launched us.
    private func screenParametersChanged() {
        guard state != .hidden else { return }
        guard NSScreen.screens.map(\.frame) != screenFrames else {
            log.notice("Screen parameters changed (visible area only); keeping panel")
            return
        }
        dismiss(reason: "screen change")
    }

    private func targetFrame() -> NSRect? {
        guard let screen = anchorScreen else { return nil }
        let size = FloatingPanel.contentSize(count: store.barItems.count, iconSize: settings.iconSize,
                                             showNames: settings.showNames,
                                             openFolderApps: store.folder(id: model.openFolder)?.apps.count,
                                             position: model.position, visible: model.visibleSize)
        let content = anchorIcon.map { PanelPlacement.frame(size: size, icon: $0, position: model.position, screen: screen) }
            ?? PanelPlacement.frame(size: size, along: anchorMouse, position: model.position, dockThickness: dockThickness,
                                    screenFrame: screen.frame, visible: screen.visibleFrame)
        model.contentFrame = content
        return FloatingPanel.outset(content, position: model.position)
    }

    func windowDidResignKey(_ notification: Notification) {
        log.notice("Resign key in state \(String(describing: self.state), privacy: .public)")
        // Showing an accessory app's panel can briefly move key status while the app activates.
        // Let the opening animation finish; dismiss only after the panel has been presented.
        guard state == .shown else { return }
        let content = FloatingPanel.inset(panel.frame, position: model.position)
        guard !DockMetrics.isAlive(mouse: NSEvent.mouseLocation, content: content, strip: dockStrip) else { return }
        dismiss(reason: "resign key")
    }
}
