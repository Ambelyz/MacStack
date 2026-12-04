import AppKit

/// Asserts for the pure logic; run with `--selftest`.
@MainActor
func runSelfTest() -> Bool {
    var failures = 0
    func require<T>(_ v: T?) throws -> T {
        guard let v else { throw CocoaError(.fileReadUnknown) }
        return v
    }
    func check(_ name: String, _ ok: Bool) {
        if !ok { failures += 1 }
        FileHandle.standardOutput.write(Data("\(ok ? "PASS" : "FAIL") \(name)\n".utf8))
    }
    func fakeApp(_ dir: URL, _ name: String, id: String?) throws -> URL {
        let app = dir.appendingPathComponent("\(name).app")
        let contents = app.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = id.map { ["CFBundleIdentifier": $0] } ?? [:]
        try (plist as NSDictionary).write(to: contents.appendingPathComponent("Info.plist"))
        return app
    }

    // DropValidator
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dockstack-selftest-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    do {
        let good = try fakeApp(dir, "Good", id: "test.good")
        let noID = try fakeApp(dir, "NoID", id: nil)
        let own = try fakeApp(dir, "Own", id: Bundle.main.bundleIdentifier ?? "none")
        let notApp = dir.appendingPathComponent("file.txt")
        try Data().write(to: notApp)
        let web = try require(URL(string: "https://x.com/a.app"))

        let dup = DropValidator.validate([good, good], excluding: [])
        check("drop accepts valid app, dedupes", dup.accepted == ["test.good"] && dup.rejected.map(\.reason) == [.duplicate])
        check("drop rejects existing", DropValidator.validate([good], excluding: ["test.good"]).rejected.map(\.reason) == [.duplicate])
        check("drop rejects no bundle id", DropValidator.validate([noID], excluding: []).rejected.map(\.reason) == [.noBundleID])
        check("drop rejects own bundle", DropValidator.validate([own], excluding: []).rejected.map(\.reason) == [.ownBundle])
        check("drop rejects non-app", DropValidator.validate([notApp], excluding: []).rejected.map(\.reason) == [.notApp])
        check("drop rejects non-file URL", DropValidator.validate([web], excluding: []).rejected.map(\.reason) == [.notFileURL])

        let junkFirst = Array(repeating: notApp, count: 100) + [good]
        check("junk first does not hide valid app", DropValidator.validate(junkFirst, excluding: []).accepted == ["test.good"])
        let many = try (0..<70).map { try fakeApp(dir, "Many\($0)", id: "test.many\($0)") }
        let capped = DropValidator.validate(many, excluding: [])
        check("cap applies to accepted", capped.accepted.count == 64 && capped.truncated)
        check("huge junk drop is bounded and flagged", DropValidator.validate(Array(repeating: notApp, count: 2000), excluding: []).truncated)

        // Messages
        check("message none when clean", DropValidator.validate([good], excluding: []).message(unresolved: []) == nil)
        check("message ignored+dup", DropValidator.validate([notApp, notApp, good], excluding: ["test.good"]).message(unresolved: []) == "2 éléments ignorés · Déjà dans le groupe")
        check("message singular", DropValidator.validate([notApp], excluding: []).message(unresolved: []) == "1 élément ignoré")
        check("message cap+unresolved", capped.message(unresolved: ["x.y"]) == "Limite de 64 atteinte · x.y introuvable")
    } catch {
        check("fixture creation: \(error)", false)
    }

    // DockAnchor sanity
    let screens = [CGRect(x: 0, y: 0, width: 1000, height: 800)]
    check("anchor sane", DockAnchor.isSane(CGRect(x: 10, y: 10, width: 60, height: 60), screens: screens))
    check("anchor zero size", !DockAnchor.isSane(CGRect(x: 10, y: 10, width: 0, height: 60), screens: screens))
    check("anchor off-screen", !DockAnchor.isSane(CGRect(x: 5000, y: 10, width: 60, height: 60), screens: screens))

    // Bar sizing
    let big = CGSize(width: 1440, height: 900)
    func size(_ n: Int, _ icon: CGFloat, names: Bool = false, folder: Int? = nil,
              pos: DockPosition = .bottom, visible: CGSize = big) -> CGSize {
        FloatingPanel.contentSize(count: n, iconSize: icon, showNames: names,
                                  openFolderApps: folder, position: pos, visible: visible)
    }
    check("bar 4 apps bottom", size(4, 56) == CGSize(width: 345, height: 84))
    check("bar 4 apps left is vertical", size(4, 56, pos: .left) == CGSize(width: 84, height: 345))
    check("bar 4 apps right is vertical", size(4, 56, pos: .right) == CGSize(width: 84, height: 345))
    check("bar 1 app", size(1, 56) == CGSize(width: 141, height: 84))
    check("bar 8 apps", size(8, 56).width == 617)
    check("bar empty min length", size(0, 56) == CGSize(width: 220, height: 84))
    check("bar names on", size(4, 56, names: true) == CGSize(width: 409, height: 104))
    check("bar icon 48", size(4, 48) == CGSize(width: 313, height: 76))
    check("bar icon 128", size(4, 128) == CGSize(width: 633, height: 156))
    check("bar overflow capped to width", size(30, 128, visible: CGSize(width: 1000, height: 800)) == CGSize(width: 968, height: 156))
    check("vertical bar overflow capped to height", size(30, 128, pos: .left, visible: CGSize(width: 1440, height: 700)) == CGSize(width: 156, height: 668))
    check("bar radius ~ thickness/2.6", abs(FloatingPanel.barRadius(thickness: 84) - 32.3077) < 0.01)
    let rect = CGRect(x: 100, y: 50, width: 300, height: 84)
    check("insets round trip", [DockPosition.bottom, .left, .right].allSatisfy { FloatingPanel.inset(FloatingPanel.outset(rect, position: $0), position: $0) == rect })
    check("outset bottom 64 all round", FloatingPanel.outset(rect, position: .bottom) == CGRect(x: 36, y: -14, width: 428, height: 212))
    check("outset left widens trailing side", FloatingPanel.outset(rect, position: .left) == CGRect(x: 36, y: -14, width: 520, height: 212))
    check("outset right widens leading side", FloatingPanel.outset(rect, position: .right) == CGRect(x: -56, y: -14, width: 520, height: 212))

    // Default icon size from the Dock
    check("dock tilesize 64 kept", SettingsStore.defaultSize(dockTileSize: 64.0) == (64, true))
    check("dock tilesize snaps to step 8", SettingsStore.defaultSize(dockTileSize: 70.0).size == 72)
    check("dock tilesize clamps low", SettingsStore.defaultSize(dockTileSize: 20.0).size == 48)
    check("dock tilesize clamps high", SettingsStore.defaultSize(dockTileSize: 300.0).size == 128)
    check("dock tilesize wrong type falls back", SettingsStore.defaultSize(dockTileSize: "x") == (56, false))
    check("dock tilesize missing falls back", SettingsStore.defaultSize(dockTileSize: nil) == (56, false))

    // DockHideTracker
    let scr = [CGRect(x: 0, y: 0, width: 1000, height: 800)]
    func vis(_ x: CGFloat, _ y: CGFloat) -> Bool { DockHideTracker.isVisible(CGRect(x: x, y: y, width: 60, height: 60), screens: scr) }
    check("tile visible", vis(10, 10))
    check("tile hidden below", !vis(10, -95))
    check("tile hidden left", !vis(-1139, 10))
    check("tile hidden right", !vis(1729, 10))
    check("tile half visible counts as visible", vis(10, -20))
    check("tile mostly hidden", !vis(10, -40))
    var neverSeen = DockHideTracker()
    check("never seen visible never closes", (0..<5).allSatisfy { _ in !neverSeen.tick(tileVisible: false, mouseOverPanel: false) })
    var t = DockHideTracker()
    _ = t.tick(tileVisible: true, mouseOverPanel: false)
    check("needs 2 ticks", !t.tick(tileVisible: false, mouseOverPanel: false) && t.tick(tileVisible: false, mouseOverPanel: false))
    var over = DockHideTracker()
    _ = over.tick(tileVisible: true, mouseOverPanel: false)
    check("mouse over panel keeps it", (0..<5).allSatisfy { _ in !over.tick(tileVisible: false, mouseOverPanel: true) })
    check("closes after mouse leaves (2 ticks)", !over.tick(tileVisible: false, mouseOverPanel: false) && over.tick(tileVisible: false, mouseOverPanel: false))
    var flicker = DockHideTracker()
    _ = flicker.tick(tileVisible: true, mouseOverPanel: false)
    _ = flicker.tick(tileVisible: false, mouseOverPanel: false)
    _ = flicker.tick(tileVisible: true, mouseOverPanel: false)
    check("visible tick resets debounce", !flicker.tick(tileVisible: false, mouseOverPanel: false))

    // DockPosition
    let frame = CGRect(x: 0, y: 0, width: 1000, height: 800)
    check("dock bottom", DockPosition.from(frame: frame, visible: CGRect(x: 0, y: 70, width: 1000, height: 700)) == .bottom)
    check("dock left", DockPosition.from(frame: frame, visible: CGRect(x: 80, y: 0, width: 920, height: 770)) == .left)
    check("dock right", DockPosition.from(frame: frame, visible: CGRect(x: 0, y: 0, width: 920, height: 770)) == .right)
    check("dock auto-hide -> nil", DockPosition.from(frame: frame, visible: CGRect(x: 0, y: 0, width: 1000, height: 770)) == nil)

    // PanelPlacement
    let plSize = CGSize(width: 300, height: 200)
    let vb = CGRect(x: 0, y: 70, width: 1000, height: 730)
    check("place bottom", PanelPlacement.frame(size: plSize, icon: CGRect(x: 450, y: 10, width: 60, height: 60), position: .bottom, visible: vb) == CGRect(x: 330, y: 78, width: 300, height: 200))
    check("place bottom clamps left", PanelPlacement.frame(size: plSize, icon: CGRect(x: 0, y: 10, width: 60, height: 60), position: .bottom, visible: vb).minX == 8)
    check("place bottom no icon", PanelPlacement.frame(size: plSize, icon: nil, position: .bottom, visible: vb) == CGRect(x: 350, y: 78, width: 300, height: 200))
    let vl = CGRect(x: 80, y: 0, width: 920, height: 800)
    check("place left", PanelPlacement.frame(size: plSize, icon: CGRect(x: 20, y: 300, width: 60, height: 60), position: .left, visible: vl) == CGRect(x: 88, y: 230, width: 300, height: 200))
    let vr = CGRect(x: 0, y: 0, width: 920, height: 800)
    check("place right", PanelPlacement.frame(size: plSize, icon: CGRect(x: 850, y: 300, width: 60, height: 60), position: .right, visible: vr) == CGRect(x: 542, y: 230, width: 300, height: 200))

    // Folder card sizing
    check("folder columns", FloatingPanel.folderColumns(count: 6) == 6 && FloatingPanel.folderColumns(count: 7) == 7)
    check("folder card 4 apps", size(4, 56, folder: 4) == CGSize(width: 292, height: 128))
    check("folder card 7 apps", size(7, 56, folder: 7) == CGSize(width: 496, height: 128))
    check("folder card 10 apps", size(10, 56, folder: 10) == CGSize(width: 700, height: 128))
    check("folder card 30 apps scrolls horizontally", size(30, 56, folder: 30).width == 1408)
    check("folder card capped to screen", size(30, 56, folder: 30, visible: CGSize(width: 1440, height: 300)) == CGSize(width: 1408, height: 128))

    // Dock metrics
    let screenFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let hiddenVisible = CGRect(x: 0, y: 0, width: 1440, height: 875)
    check("inset bottom", DockMetrics.inset(position: .bottom, frame: screenFrame, visible: CGRect(x: 0, y: 96, width: 1440, height: 779)) == 96)
    check("inset right", DockMetrics.inset(position: .right, frame: screenFrame, visible: CGRect(x: 0, y: 0, width: 1358, height: 875)) == 82)
    check("thickness uses real inset", DockMetrics.thickness(position: .bottom, inset: 96, tileSize: 50) == 96)
    check("thickness bottom estimate", DockMetrics.thickness(position: .bottom, inset: 0, tileSize: 70) == 96)
    check("thickness side estimate", DockMetrics.thickness(position: .left, inset: 0, tileSize: 70) == 82)
    check("thickness tilesize missing", DockMetrics.thickness(position: .bottom, inset: 0, tileSize: nil) == 96)
    check("strip bottom", DockMetrics.strip(position: .bottom, screenFrame: screenFrame, thickness: 96) == CGRect(x: 0, y: 0, width: 1440, height: 96))
    check("strip left", DockMetrics.strip(position: .left, screenFrame: screenFrame, thickness: 82) == CGRect(x: 0, y: 0, width: 82, height: 900))
    check("strip right", DockMetrics.strip(position: .right, screenFrame: screenFrame, thickness: 82) == CGRect(x: 1358, y: 0, width: 82, height: 900))
    check("hide delay default", DockMetrics.hideDelay(autohideDelay: nil, timeModifier: nil) == 0.8)
    check("hide delay adds autohide-delay", abs(DockMetrics.hideDelay(autohideDelay: 0.5, timeModifier: nil) - 1.3) < 0.0001)
    check("hide delay floor", DockMetrics.hideDelay(autohideDelay: nil, timeModifier: 0) == 0.1)
    check("hide delay ignores negative", DockMetrics.hideDelay(autohideDelay: -1, timeModifier: nil) == 0.8)

    // Placement without AX
    let barSize = CGSize(width: 300, height: 84)
    check("along bottom autohide", PanelPlacement.frame(size: barSize, along: CGPoint(x: 700, y: 40), position: .bottom, dockThickness: 96, screenFrame: screenFrame, visible: hiddenVisible) == CGRect(x: 550, y: 104, width: 300, height: 84))
    check("along bottom Dock shown", PanelPlacement.frame(size: barSize, along: CGPoint(x: 700, y: 40), position: .bottom, dockThickness: 96, screenFrame: screenFrame, visible: CGRect(x: 0, y: 96, width: 1440, height: 779)) == CGRect(x: 550, y: 104, width: 300, height: 84))
    check("along left", PanelPlacement.frame(size: barSize, along: CGPoint(x: 30, y: 400), position: .left, dockThickness: 82, screenFrame: screenFrame, visible: hiddenVisible) == CGRect(x: 90, y: 358, width: 300, height: 84))
    check("along right", PanelPlacement.frame(size: barSize, along: CGPoint(x: 1400, y: 400), position: .right, dockThickness: 82, screenFrame: screenFrame, visible: hiddenVisible) == CGRect(x: 1050, y: 358, width: 300, height: 84))
    check("along clamps at left end", PanelPlacement.frame(size: barSize, along: CGPoint(x: 10, y: 40), position: .bottom, dockThickness: 96, screenFrame: screenFrame, visible: hiddenVisible).minX == 8)
    check("along clamps at right end", PanelPlacement.frame(size: barSize, along: CGPoint(x: 1435, y: 40), position: .bottom, dockThickness: 96, screenFrame: screenFrame, visible: hiddenVisible).maxX == 1432)
    let second = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
    check("along on second screen", PanelPlacement.frame(size: barSize, along: CGPoint(x: 2000, y: 30), position: .bottom, dockThickness: 96, screenFrame: second, visible: CGRect(x: 1440, y: 0, width: 1920, height: 1055)) == CGRect(x: 1850, y: 104, width: 300, height: 84))
    check("along clamps to second screen", PanelPlacement.frame(size: barSize, along: CGPoint(x: 1445, y: 30), position: .bottom, dockThickness: 96, screenFrame: second, visible: CGRect(x: 1440, y: 0, width: 1920, height: 1055)).minX == 1448)

    // Cursor-based hide
    var cursor = CursorHideDecider(hideDelay: 1)
    check("cursor away not yet", !cursor.tick(alive: false, now: 0) && !cursor.tick(alive: false, now: 0.9))
    check("cursor away past delay closes", cursor.tick(alive: false, now: 1.0))
    var cursor2 = CursorHideDecider(hideDelay: 1)
    _ = cursor2.tick(alive: false, now: 0)
    _ = cursor2.tick(alive: true, now: 0.9)
    check("cursor back resets the timer", !cursor2.tick(alive: false, now: 5) && !cursor2.tick(alive: false, now: 5.9) && cursor2.tick(alive: false, now: 6.0))
    let barContent = CGRect(x: 100, y: 100, width: 300, height: 84)
    let band = CGRect(x: 0, y: 0, width: 1440, height: 96)
    check("alive within tolerance of panel", DockMetrics.isAlive(mouse: CGPoint(x: 95, y: 120), content: barContent, strip: band))
    check("not alive outside tolerance", !DockMetrics.isAlive(mouse: CGPoint(x: 80, y: 300), content: barContent, strip: band))
    check("alive inside Dock band", DockMetrics.isAlive(mouse: CGPoint(x: 900, y: 50), content: barContent, strip: band))

    // Tooltip placement
    let tipSize = CGSize(width: 80, height: 26)
    let visibleScreen = CGRect(x: 0, y: 0, width: 1440, height: 875)
    let tileFrame = CGRect(x: 100, y: 14, width: 56, height: 56)
    check("tooltip above tile", TooltipPlacement.origin(tile: tileFrame, size: tipSize, container: CGRect(x: 500, y: 100, width: 345, height: 84), visible: visibleScreen, position: .bottom) == CGPoint(x: 88, y: -32))
    check("tooltip clamps at left edge", TooltipPlacement.origin(tile: CGRect(x: 0, y: 14, width: 56, height: 56), size: tipSize, container: CGRect(x: 10, y: 100, width: 345, height: 84), visible: visibleScreen, position: .bottom).x == -2)
    check("tooltip clamps at right edge", TooltipPlacement.origin(tile: CGRect(x: 300, y: 14, width: 60, height: 56), size: tipSize, container: CGRect(x: 1100, y: 100, width: 345, height: 84), visible: visibleScreen, position: .bottom).x == 252)
    check("tooltip beside left bar", TooltipPlacement.origin(tile: CGRect(x: 14, y: 100, width: 56, height: 56), size: tipSize, container: CGRect(x: 90, y: 300, width: 84, height: 345), visible: visibleScreen, position: .left) == CGPoint(x: 90, y: 115))
    check("tooltip beside right bar", TooltipPlacement.origin(tile: CGRect(x: 14, y: 100, width: 56, height: 56), size: tipSize, container: CGRect(x: 1200, y: 300, width: 84, height: 345), visible: visibleScreen, position: .right) == CGPoint(x: -86, y: 115))

    // Glass mapping
    check("glass tint 0.1 is clear", GlassStyle.make(tintAmount: 0.1, reduceTransparency: false, increaseContrast: false).clear)
    check("glass tint 0.25 is regular", !GlassStyle.make(tintAmount: 0.25, reduceTransparency: false, increaseContrast: false).clear)
    check("glass tint opacity formula", abs(GlassStyle.make(tintAmount: 0.5, reduceTransparency: false, increaseContrast: false).tintOpacity - 0.12) < 0.0001)
    check("glass tint clamped", abs(GlassStyle.make(tintAmount: 2, reduceTransparency: false, increaseContrast: false).tintOpacity - 0.22) < 0.0001)
    check("glass material levels", GlassStyle.make(tintAmount: 0.1, reduceTransparency: false, increaseContrast: false).material == .ultraThin
        && GlassStyle.make(tintAmount: 0.52, reduceTransparency: false, increaseContrast: false).material == .thin
        && GlassStyle.make(tintAmount: 0.9, reduceTransparency: false, increaseContrast: false).material == .regular)
    check("glass increase contrast", GlassStyle.make(tintAmount: 0.5, reduceTransparency: false, increaseContrast: true).edgeWidth == 1.25
        && GlassStyle.make(tintAmount: 0.5, reduceTransparency: false, increaseContrast: true).denseFill > 0)
    check("glass reduce transparency is solid", GlassStyle.make(tintAmount: 0.5, reduceTransparency: true, increaseContrast: false).solid)

    // Folder model and storage (own defaults suite, never the real domain)
    do {
        func ids(_ l: StackLayout) -> [String] { l.allBundleIDs }
        let fid = try require(UUID(uuidString: "11111111-1111-1111-1111-111111111111"))
        let gid = try require(UUID(uuidString: "22222222-2222-2222-2222-222222222222"))
        var l = StackLayout(items: [.app("a"), .app("b"), .app("c")])
        check("folder from two apps", l.createFolder(with: ["a", "b"], id: fid) == fid
            && l.items == [.folder(StackFolder(id: fid, name: "Dock", bundleIDs: ["a", "b"])), .app("c")])
        l.addToFolder(fid, app: "c")
        check("add to folder", l.items == [.folder(StackFolder(id: fid, name: "Dock", bundleIDs: ["a", "b", "c"]))])
        l.takeOut("b")
        check("take out lands after the folder", l.items == [.folder(StackFolder(id: fid, name: "Dock", bundleIDs: ["a", "c"])), .app("b")])
        l.removeApp("a"); l.removeApp("c")
        check("emptied dock stays", l.items == [.folder(StackFolder(id: fid, name: "Dock", bundleIDs: [])), .app("b")])
        var r = StackLayout(items: [.app("a")])
        r.createFolder(with: ["a"], id: fid)
        r.rename(fid, to: "  Dock IA  ")
        check("rename trims", r.items == [.folder(StackFolder(id: fid, name: "Dock IA", bundleIDs: ["a"]))])
        r.rename(fid, to: String(repeating: "x", count: 50))
        check("rename clamps to 40", { if case .folder(let f) = r.items[0] { f.name.count == 40 } else { false } }())
        r.rename(fid, to: "   ")
        check("rename empty falls back to default", { if case .folder(let f) = r.items[0] { f.name == "Dock" } else { false } }())
        var d = StackLayout(items: [.app("x"), .folder(StackFolder(id: fid, name: "F", bundleIDs: ["a", "b"])), .app("y")])
        d.deleteFolder(fid)
        check("delete folder returns apps in order", d.items == [.app("x"), .app("a"), .app("b"), .app("y")])
        var g = StackLayout(items: [.folder(StackFolder(id: fid, name: "F", bundleIDs: ["a", "b"])), .app("c")])
        g.addApps(["a", "d"])
        check("global dedupe on add", ids(g) == ["a", "b", "c", "d"])
        g.createFolder(with: ["b", "c"], id: gid)
        check("moving between docks keeps one copy", g.items == [.folder(StackFolder(id: fid, name: "F", bundleIDs: ["a"])),
            .folder(StackFolder(id: gid, name: "Dock", bundleIDs: ["b", "c"])), .app("d")])
        var dup = StackLayout(items: [.app("a"), .folder(StackFolder(id: fid, name: " ", bundleIDs: ["a", "", "b"])), .folder(StackFolder(id: gid, name: "E", bundleIDs: []))])
        dup.normalize()
        check("normalize dedupes, keeps empty docks, fixes names", dup.items == [.app("a"), .folder(StackFolder(id: fid, name: "Dock", bundleIDs: ["b"])), .folder(StackFolder(id: gid, name: "E", bundleIDs: []))])
        check("excluding set covers folder apps", Set(g.allBundleIDs) == ["a", "b", "c", "d"])

        let suite = "dockstack.selftest.\(UUID().uuidString)"
        let defaults = try require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        check("empty defaults create Bureau dock", StackStorage.load(from: defaults) == StackStorage.initialLayout)
        defaults.removeObject(forKey: StackStorage.itemsKey)
        defaults.set(["a", "b", "a", ""], forKey: StackStorage.legacyKey)
        check("legacy migration dedupes", StackStorage.load(from: defaults).items == [.app("a"), .app("b")])
        check("legacy key untouched", defaults.stringArray(forKey: StackStorage.legacyKey) == ["a", "b", "a", ""])
        var stored = StackStorage.load(from: defaults)
        stored.createFolder(with: ["a"], id: fid)
        StackStorage.save(stored, to: defaults)
        check("items round trip", StackStorage.load(from: defaults) == stored)
        defaults.set(Data("garbage".utf8), forKey: StackStorage.itemsKey)
        check("corrupt JSON falls back to legacy", StackStorage.load(from: defaults).items == [.app("a"), .app("b")])
        check("corrupt JSON is backed up", defaults.data(forKey: StackStorage.corruptKey) == Data("garbage".utf8))
        defaults.set("not data", forKey: StackStorage.itemsKey)
        check("wrong type falls back", StackStorage.load(from: defaults).items == [.app("a"), .app("b")])

        // Dock prefs from a suite
        defaults.set(64.0, forKey: "tilesize"); defaults.set(true, forKey: "autohide"); defaults.set(0.2, forKey: "autohide-delay")
        check("dock prefs read", DockPrefs.read(from: defaults) == DockPrefs(tileSize: 64, autohide: true, autohideDelay: 0.2, timeModifier: nil))
        defaults.set("x", forKey: "tilesize")
        check("dock prefs wrong tilesize type", DockPrefs.read(from: defaults).tileSize == nil)

        // Docks: style, validation, ops
        check("hex validation accepts", DockStyle.isHex("#0aF39b") && !DockStyle.isHex("0AF39B") && !DockStyle.isHex("#12345") && !DockStyle.isHex("#GGGGGG"))
        check("invalid color falls back", DockStyle.validColor("red") == DockStyle.defaultColor && DockStyle.validColor("#abcdef") == "#ABCDEF")
        check("unknown symbol falls back", DockStyle.validSymbol("not.a.symbol") == DockStyle.defaultSymbol && DockStyle.validSymbol("sparkles") == "sparkles")
        check("hex round trip", DockStyle.hex(r: 1, g: 0.5, b: 0) == "#FF8000" && DockStyle.rgb(fromHex: "#FF8000")?.g == 128.0 / 255)
        check("preset colors are valid", DockStyle.presetColors.count == 12 && DockStyle.presetColors.allSatisfy(DockStyle.isHex))
        check("curated symbols have no duplicates", Set(DockStyle.symbols).count == DockStyle.symbols.count)
        var dk = StackLayout(items: [.app("a"), .app("b")])
        dk.createDock(name: "  Dock IA ", symbol: "sparkles", colorHex: "#5e5ce6", id: fid)
        check("create dock with name/symbol/color", dk.items.last == .folder(StackFolder(id: fid, name: "Dock IA", bundleIDs: [], symbol: "sparkles", colorHex: "#5E5CE6")))
        dk.updateDock(fid, name: "IA", symbol: "bogus", colorHex: "nope")
        check("update dock validates", dk.items.last == .folder(StackFolder(id: fid, name: "IA", bundleIDs: [], symbol: DockStyle.defaultSymbol, colorHex: DockStyle.defaultColor)))
        dk.moveApp("a", toDock: fid)
        check("move app main bar to dock", dk.items == [.app("b"), .folder(StackFolder(id: fid, name: "IA", bundleIDs: ["a"]))])
        dk.moveApp("a", toDock: nil)
        check("move app dock to main bar", dk.items == [.app("b"), .folder(StackFolder(id: fid, name: "IA", bundleIDs: [])), .app("a")])
        dk.moveApp("zzz", toDock: fid)
        check("moving an unknown app is a no-op", !dk.contains("zzz"))
        var order = StackLayout(items: [.folder(StackFolder(id: fid, name: "A", bundleIDs: [])), .app("x"),
                                        .folder(StackFolder(id: gid, name: "B", bundleIDs: [])),
                                        .folder(StackFolder(id: UUID(), name: "C", bundleIDs: []))])
        func names(_ l: StackLayout) -> [String] { l.items.map { if case .folder(let f) = $0 { f.name } else { "-" } } }
        order.moveDock(from: 0, to: 3)
        check("reorder dock to the end", names(order) == ["B", "-", "C", "A"])
        order.moveDock(from: 2, to: 0)
        check("reorder dock to the front", names(order) == ["A", "-", "B", "C"])
        order.moveDock(from: 9, to: 0)
        check("reorder out of range is a no-op", names(order) == ["A", "-", "B", "C"])
        var gone = StackLayout(items: [.app("x"), .folder(StackFolder(id: fid, name: "F", bundleIDs: ["a", "b"])), .app("y")])
        gone.deleteFolder(fid)
        check("delete dock returns apps in order", gone.items == [.app("x"), .app("a"), .app("b"), .app("y")])
        let oldJSON = Data(#"[{"folder":{"_0":{"id":"11111111-1111-1111-1111-111111111111","name":"Old","bundleIDs":["a"]}}},{"app":{"_0":"b"}}]"#.utf8)
        let old = try JSONDecoder().decode([StackItem].self, from: oldJSON)
        check("old JSON without symbol/color decodes with defaults", old == [.folder(StackFolder(id: fid, name: "Old", bundleIDs: ["a"])), .app("b")])
        var bad = StackLayout(items: [.folder(StackFolder(id: fid, name: "X", bundleIDs: [], symbol: "nope", colorHex: "blue"))])
        bad.normalize()
        check("normalize repairs symbol and color", bad.items == [.folder(StackFolder(id: fid, name: "X", bundleIDs: []))])
        defaults.set(try JSONEncoder().encode(old), forKey: StackStorage.itemsKey)
        check("old stored JSON still loads", StackStorage.load(from: defaults).items == old)

        // Settings store on injected suites
        let dockSuite = "dockstack.selftest.dock.\(UUID().uuidString)"
        let dockDefaults = try require(UserDefaults(suiteName: dockSuite))
        defer { dockDefaults.removePersistentDomain(forName: dockSuite) }
        let sSuite = "dockstack.selftest.settings.\(UUID().uuidString)"
        let sDefaults = try require(UserDefaults(suiteName: sSuite))
        defer { sDefaults.removePersistentDomain(forName: sSuite) }
        let fresh = SettingsStore(defaults: sDefaults, dockDefaults: dockDefaults)
        check("settings defaults", fresh.iconSize == 56 && !fresh.showNames && fresh.showTooltips && fresh.glassMode == .auto
            && fresh.glassTint == 0.5 && fresh.reduceMotion == .system && fresh.increaseContrast == .system
            && fresh.reduceTransparency == .system && fresh.closeWithDock && fresh.hideDelayOverride == nil && fresh.openOnLaunch)
        dockDefaults.set(70.0, forKey: "tilesize")
        check("icon size defaults to the Dock tile size", SettingsStore(defaults: sDefaults, dockDefaults: dockDefaults).iconSize == 72)
        fresh.iconSize = 96; fresh.showNames = true; fresh.glassMode = .custom; fresh.glassTint = 0.2; fresh.hideDelayOverride = 1.5
        fresh.reduceMotion = .always; fresh.openOnLaunch = false; fresh.showTooltips = false
        let again = SettingsStore(defaults: sDefaults, dockDefaults: dockDefaults)
        check("settings persist", again.iconSize == 96 && again.showNames && again.glassMode == .custom && again.glassTint == 0.2
            && again.hideDelayOverride == 1.5 && again.reduceMotion == .always && !again.openOnLaunch && !again.showTooltips)
        fresh.iconSize = 500
        check("icon size clamps high", fresh.iconSize == 128)
        fresh.iconSize = 3
        check("icon size clamps low", fresh.iconSize == 48)
        fresh.glassTint = 9
        check("glass tint clamps", fresh.glassTint == 1)
        fresh.hideDelayOverride = 0.1
        check("hide delay clamps low", fresh.hideDelayOverride == 0.1)
        fresh.hideDelayOverride = 99
        check("hide delay clamps high", fresh.hideDelayOverride == 3.0)
        fresh.hideDelayOverride = nil
        check("hide delay override can be cleared", sDefaults.object(forKey: SettingsStore.Key.hideDelay) == nil)
        sDefaults.set("x", forKey: SettingsStore.Key.iconSize)
        sDefaults.set("garbage", forKey: SettingsStore.Key.glassMode)
        sDefaults.set(5, forKey: SettingsStore.Key.reduceMotion)
        sDefaults.set("yes", forKey: SettingsStore.Key.closeWithDock)
        sDefaults.set(99.0, forKey: SettingsStore.Key.hideDelay)
        let wrong = SettingsStore(defaults: sDefaults, dockDefaults: dockDefaults)
        check("wrong types fall back to defaults", wrong.iconSize == 72 && wrong.glassMode == .auto && wrong.reduceMotion == .system
            && wrong.closeWithDock && wrong.hideDelayOverride == 3.0)
        wrong.resetIconSize()
        check("reset icon size follows the Dock and clears the key", wrong.iconSize == 72 && sDefaults.object(forKey: SettingsStore.Key.iconSize) == nil)

        // Glass with overrides
        let auto = GlassStyle.resolve(systemTint: 0.9, customTint: nil, systemReduceTransparency: false, forceReduceTransparency: false, systemIncreaseContrast: false, forceIncreaseContrast: false)
        let custom = GlassStyle.resolve(systemTint: 0.9, customTint: 0.1, systemReduceTransparency: false, forceReduceTransparency: false, systemIncreaseContrast: false, forceIncreaseContrast: false)
        check("custom tint overrides the system value", !auto.clear && custom.clear)
        check("forced reduce transparency is solid", GlassStyle.resolve(systemTint: 0.5, customTint: nil, systemReduceTransparency: false, forceReduceTransparency: true, systemIncreaseContrast: false, forceIncreaseContrast: false).solid)
        check("system flags still apply when not forced", GlassStyle.resolve(systemTint: 0.5, customTint: nil, systemReduceTransparency: true, forceReduceTransparency: false, systemIncreaseContrast: true, forceIncreaseContrast: false).solid)
        check("forced contrast thickens the edge", GlassStyle.resolve(systemTint: 0.5, customTint: nil, systemReduceTransparency: false, forceReduceTransparency: false, systemIncreaseContrast: false, forceIncreaseContrast: true).edgeWidth == 1.25)
    } catch {
        check("folder fixtures: \(error)", false)
    }

    return failures == 0
}

if CommandLine.arguments.contains("--selftest") {
    exit(runSelfTest() ? 0 : 1)
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
