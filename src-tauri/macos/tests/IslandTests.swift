import AppKit
import WebKit

/// Run on a logged-in Mac. Feed points directly to the state machine rather
/// than changing the user's mouse position or sending global input events.
@main
@MainActor
enum IslandTests {
    static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main!
        let size = CGSize(width: 560, height: 416)
        let left = NSRect(x: -1800, y: -1200, width: 1800, height: 1160)
        precondition(IslandHost.anchored(size, on: left) == NSRect(x: -1180, y: -456, width: 560, height: 416))

        let miniWindow = makeWindow(width: 360, height: 360)
        let mainWindow = makeWindow(width: 1024, height: 700)
        let mini = miniWindow.contentView!.subviews.first as! WKWebView
        let main = mainWindow.contentView!.subviews.first as! WKWebView
        var refreshes = 0, detaches = 0
        var dockEvents: [Bool] = []
        var pinned = false
        let host = IslandHost(window: miniWindow, refresh: { refreshes += 1 }, pinned: { pinned },
                              setPinned: { pinned = $0 }, docked: { dockEvents.append($0) }, detach: { detaches += 1 })!
        IslandHost.shared = host
        host.setEnabled(true, persist: false)
        let windows = NSApp.windows.filter { $0.title == "Antigravity Island" }
        for panel in windows { panel.alphaValue = 0 }
        let target = windows.first { $0.contentView?.accessibilityRole() == .button }!
        let panel = windows.first { $0 !== target }!
        let center = NSPoint(x: screen.frame.midX, y: screen.frame.maxY - 8)
        let outside = NSPoint(x: screen.frame.minX - 256, y: screen.frame.minY)
        precondition(panel.frame.midX == screen.frame.midX && panel.frame.maxY == screen.frame.maxY)
        precondition(panel.ignoresMouseEvents && target.isVisible)
        host.pointer(center)
        precondition(host.state == .expanded && host.hoveredZone == .none)
        for side in [-1.0, 1.0] {
            let x = center.x + (host.notchSize.width / 2 + 22) * side
            host.pointer(NSPoint(x: x, y: center.y))
            precondition(host.hoveredZone == (side < 0 ? .left : .right))
            precondition(target.frame.height == host.notchSize.height + 36)
        }
        precondition(panel.ignoresMouseEvents)
        let click = NSEvent.mouseEvent(with: .leftMouseDown, location: NSPoint(x: 8, y: 8),
                                        modifierFlags: [], timestamp: 0, windowNumber: target.windowNumber,
                                        context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        target.contentView!.mouseDown(with: click)
        precondition(host.state == .full && !panel.ignoresMouseEvents && target.isVisible && target.frame.size == host.notchSize)
        tick()
        precondition(mini.window === panel && mini.frame.width >= 360 && mini.frame.height > 275)
        precondition(refreshes == 1)
        let time = ProcessInfo.processInfo.systemUptime
        host.checkExit(at: outside, time: time + 0.65, busy: false)
        precondition(host.state == .full, "Lost the click hold")
        pinned = true
        host.checkExit(at: outside, time: time + 3, busy: false)
        precondition(host.state == .full)
        pinned = false
        host.checkExit(at: outside, time: time + 4, busy: true)
        host.checkExit(at: outside, time: time + 4.25, busy: false)
        precondition(host.state == .full)
        host.checkExit(at: outside, time: time + 4.6, busy: false)
        precondition(host.state == .collapsed && mini.window === miniWindow && panel.ignoresMouseEvents)
        tick()
        print("PASS: screen placement, hover, first click, pin, interaction hold and collapse")

        verifyDrops(host, target: target, outside: outside)
        host.toggle()
        tick()
        host.togglePin()
        precondition(pinned && host.isPinned)
        verifyEditing(mini)
        let initialWidth = mini.frame.width
        precondition(host.showConsole(window: mainWindow))
        tick()
        precondition(host.showingConsole && main.window === panel && mini.window === miniWindow)
        precondition(host.isPinned && pinned && panel.firstResponder === main)
        precondition(main.frame.width > initialWidth && main.frame.height > 400)
        precondition(panel.frame.midX == screen.frame.midX && panel.frame.maxY == screen.frame.maxY)
        host.toggle()
        tick()
        precondition(main.window === mainWindow && mini.window === panel && mini.frame.width == initialWidth)
        precondition(!host.showingConsole && dockEvents == [true, false])
        precondition(pinned && host.isPinned && panel.firstResponder === mini)
        print("PASS: pin and WebView focus follow Mini → console → Mini")
        precondition(host.showConsole(window: mainWindow))
        tick()
        host.detachConsole()
        precondition(!pinned && !host.isPinned)
        precondition(main.window === mainWindow && mini.window === miniWindow && detaches == 1)
        precondition(!host.showingConsole && host.state == .collapsed)
        tick()
        host.showMini()
        tick()
        precondition(host.showConsole(window: mainWindow))
        tick()
        host.setEnabled(false, persist: false)
        precondition(!host.enabled && !target.isVisible && !panel.isVisible)
        precondition(main.window === mainWindow && main.frame == mainWindow.contentView!.bounds && detaches == 2)
        host.dragHover(true)
        precondition(!host.draggingFiles && !host.stage([URL(fileURLWithPath: "/tmp/fixture")]))
        host.pointer(center)
        target.contentView!.mouseDown(with: click)
        host.toggle()
        precondition(host.state == .collapsed && !host.showConsole(window: mainWindow))
        host.setEnabled(true, persist: false)
        host.showMini()
        tick()
        precondition(mini.window === panel && main.window === mainWindow)
        host.togglePin()
        precondition(pinned && host.isPinned)
        panel.makeFirstResponder(nil)
        let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
            context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}",
            isARepeat: false, keyCode: 53)!
        panel.sendEvent(escape)
        precondition(host.state == .collapsed && mini.window === miniWindow && !pinned && !host.isPinned)
        host.showMini()
        tick()
        precondition(!host.isPinned)
        host.togglePin()
        host.dismiss()
        precondition(host.state == .collapsed && !pinned && !host.isPinned)
        print("PASS: Escape without focus and explicit close both reset the pin")
        print("PASS: Mini → embedded console → Mini, detach, disable, re-enable and dismiss while pinned")
        host.pointer(outside)
        host.pointer(center)
        precondition(host.state == .expanded && host.hoveredZone == .none)
        precondition(abs(target.frame.midX - center.x) <= 0.5 && target.frame.size == host.visibleSize)
        precondition(target.contentView?.accessibilityPerformPress() == true)
        tick()
        precondition(host.state == .full && target.isVisible && mini.window === panel)
        host.dismiss()
        precondition(abs(target.frame.midX - center.x) <= 0.5 && target.frame.size == host.visibleSize)
        host.setEnabled(false, persist: false)
        print("PASS: centered accessibility target reopens Mini and follows the visible outline")
    }

    private static func verifyDrops(_ host: IslandHost, target: NSWindow, outside: NSPoint) {
        let drop = target.contentView as! IslandDropView
        precondition(drop.registeredDraggedTypes.contains(.fileURL))
        let initialHeight = host.openSize.height
        let remote = URL(string: "https://example.invalid/fixture")!
        precondition(!host.stage([remote]) && !host.stage([]) && host.state == .collapsed)
        drop.onDragHover?(true)
        precondition(host.draggingFiles && host.revealing && host.state == .expanded)
        precondition(target.frame.height == host.notchSize.height + 36)
        let time = ProcessInfo.processInfo.systemUptime
        host.checkExit(at: outside, time: time + 8, busy: false)
        precondition(host.state == .expanded)
        drop.onDragHover?(false)
        host.checkExit(at: outside, time: time + 8.6, busy: false)
        precondition(!host.draggingFiles && host.state == .collapsed)
        print("PASS: drag hover holds the preview, cancellation releases it, non-files rejected")

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("test file.txt")
        let content = Data("fixture".utf8)
        try! content.write(to: file)
        host.dragHover(true)
        precondition(drop.onDrop?([remote, file, file]) == true)
        drop.onDragHover?(false)
        precondition(host.stage([file]) && host.stagedFiles == [file])
        precondition(!host.draggingFiles && host.state == .full)
        precondition(host.openSize.height == min(initialHeight + 40, target.screen!.frame.height - 24))
        let committed = ProcessInfo.processInfo.systemUptime
        host.checkExit(at: outside, time: committed + 4.8, busy: false)
        precondition(host.state == .full)
        host.checkExit(at: outside, time: committed + 5.2, busy: false)
        precondition(host.state == .collapsed && host.stagedFiles.isEmpty)
        tick()
        precondition(host.stage([file]))
        tick()
        host.clearStagedFiles()
        precondition(host.stagedFiles.isEmpty && host.openSize.height == initialHeight)
        host.checkExit(at: outside, time: ProcessInfo.processInfo.systemUptime + 0.6, busy: false)
        precondition(host.state == .collapsed)
        precondition((try? Data(contentsOf: file)) == content)
        precondition((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) == [file.lastPathComponent])
        tick()
        print("PASS: original URL retained once, 5s dwell, clear restores height and leaves the source intact")
    }

    private static func verifyEditing(_ web: WKWebView) {
        web.loadHTMLString("<input id='query'><button>OK</button><dialog>Test</dialog>", baseURL: nil)
        waitUntil { !web.isLoading }
        func probe(_ setup: String, expected: Bool) {
            var result: Bool?
            web.evaluateJavaScript(setup + "; " + IslandHost.interactionCheck, in: nil, in: .defaultClient) { reply in
                result = try? reply.get() as? Bool
            }
            waitUntil { result != nil }
            precondition(result == expected, "Web interaction guard failed for " + setup)
        }
        probe("document.querySelector('input').focus()", expected: true)
        probe("document.querySelector('button').focus()", expected: false)
        probe("document.querySelector('dialog').show()", expected: true)
        probe("document.querySelector('dialog').close()", expected: false)
        print("PASS: WebKit editing and visible dialogs suspend automatic collapse")
    }

    private static func waitUntil(_ ready: () -> Bool) {
        let deadline = ProcessInfo.processInfo.systemUptime + 5
        while !ready() && ProcessInfo.processInfo.systemUptime < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        precondition(ready(), "Timed out waiting for a local WebKit callback")
    }

    private static func makeWindow(width: CGFloat, height: CGFloat) -> NSWindow {
        let rect = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        window.contentView!.addSubview(WKWebView(frame: rect, configuration: config))
        return window
    }

    private static func tick() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.55))
    }
}
