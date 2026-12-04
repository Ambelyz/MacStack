import AppKit

/// A single-instance, normal window (manager or settings): reopening brings it to the front.
@MainActor
final class AuxWindow: NSObject {
    private var window: NSWindow?
    private let title: String
    private let size: NSSize
    private let minSize: NSSize
    private let autosaveName: String
    private let makeContent: @MainActor () -> NSView

    init(title: String, size: NSSize, minSize: NSSize, autosaveName: String, makeContent: @escaping @MainActor () -> NSView) {
        self.title = title
        self.size = size
        self.minSize = minSize
        self.autosaveName = autosaveName
        self.makeContent = makeContent
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = title
        window.contentMinSize = minSize
        // Closing must never quit or deallocate: the instance is reused.
        window.isReleasedWhenClosed = false
        window.contentView = makeContent()
        if !window.setFrameUsingName(autosaveName) { window.center() }
        window.setFrameAutosaveName(autosaveName)
        return window
    }
}
