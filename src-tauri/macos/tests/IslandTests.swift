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
                              docked: { dockEvents.append($0) }, detach: { detaches += 1 })!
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
            precondition(target.frame.height == host.notchSize.height + 32)
        }
        precondition(panel.ignoresMouseEvents)
        let click = NSEvent.mouseEvent(with: .leftMouseDown, location: NSPoint(x: 8, y: 8),
                                        modifierFlags: [], timestamp: 0, windowNumber: target.windowNumber,
                                        context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        target.contentView!.mouseDown(with: click)
        precondition(host.state == .full && !panel.ignoresMouseEvents && !target.isVisible)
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

        host.toggle()
        tick()
        let initialWidth = mini.frame.width
        precondition(host.showConsole(window: mainWindow))
        tick()
        precondition(host.showingConsole && main.window === panel && mini.window === miniWindow)
        precondition(main.frame.width > initialWidth && main.frame.height > 400)
        precondition(panel.frame.midX == screen.frame.midX && panel.frame.maxY == screen.frame.maxY)
        host.toggle()
        tick()
        precondition(main.window === mainWindow && mini.window === panel && mini.frame.width == initialWidth)
        precondition(!host.showingConsole && dockEvents == [true, false])
        precondition(host.showConsole(window: mainWindow))
        tick()
        host.detachConsole()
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
        host.pointer(center)
        target.contentView!.mouseDown(with: click)
        host.toggle()
        precondition(host.state == .collapsed && !host.showConsole(window: mainWindow))
        host.setEnabled(true, persist: false)
        host.showMini()
        tick()
        precondition(mini.window === panel && main.window === mainWindow)
        pinned = true
        host.dismiss()
        precondition(host.state == .collapsed && mini.window === miniWindow)
        host.setEnabled(false, persist: false)
        print("PASS: Mini → embedded console → Mini, detach, disable, re-enable and dismiss while pinned")
    }

    private static func makeWindow(width: CGFloat, height: CGFloat) -> NSWindow {
        let rect = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView!.addSubview(WKWebView(frame: rect))
        return window
    }

    private static func tick() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.55))
    }
}
