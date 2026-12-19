import AppKit
import SwiftUI
import WebKit

/// A real WebView keeps its React state and its IPC channel while it changes
/// parents. Always put it back before showing or destroying its Tauri window.
@MainActor
private final class ContentLease {
    let parent: NSView
    let web: WKWebView
    let mask: NSView.AutoresizingMask

    init?(_ window: NSWindow) {
        guard let parent = window.contentView,
              let web = parent.subviews.compactMap({ $0 as? WKWebView }).first else { return nil }
        self.parent = parent
        self.web = web
        mask = web.autoresizingMask
    }

    func move(to target: NSView) {
        guard web.superview !== target else { return }
        web.removeFromSuperview()
        web.frame = target.bounds
        web.autoresizingMask = target === parent ? mask : [.width, .height]
        target.addSubview(web)
    }

    func restore() { move(to: parent) }
}

private final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Only this notch-sized target intercepts clicks when the island is at rest.
/// A full transparent NSPanel with a custom hitTest would block windows below.
private final class IslandButton: NSView {
    var press: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { _ = accessibilityPerformPress() }
    override func accessibilityPerformPress() -> Bool {
        guard window?.isVisible == true, window?.ignoresMouseEvents == false else { return false }
        press?()
        return true
    }
}

@MainActor
final class IslandHost: ObservableObject {
    enum State { case collapsed, expanded, full }
    enum Zone { case none, left, right }
    static var shared: IslandHost?
    private static let hiddenKey = "antigravity.island.hidden"
    @Published private(set) var state: State = .collapsed
    @Published private(set) var hoveredZone: Zone = .none
    @Published private(set) var notchSize = CGSize(width: 210, height: 32)
    @Published private(set) var openSize = CGSize(width: 560, height: 416)
    @Published private(set) var showingConsole = false
    @Published var summary = ""
    let sideZone: CGFloat = 48
    private(set) var enabled = false
    private let mini: ContentLease
    private var console: ContentLease?
    private let refresh: () -> Void
    private let pinned: () -> Bool
    private let docked: (Bool) -> Void
    private let detach: () -> Void
    private let panel = IslandPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
                                    backing: .buffered, defer: false)
    private let target = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
                                 backing: .buffered, defer: false)
    private var screenFrame = NSRect.zero
    private var monitors: [Any] = []
    private var timer: Timer?
    private var lastInside: TimeInterval = 0
    private var holdUntil: TimeInterval = 0
    private var waitForExit = false
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init?(window: NSWindow, refresh: @escaping () -> Void, pinned: @escaping () -> Bool,
          docked: @escaping (Bool) -> Void, detach: @escaping () -> Void) {
        guard let lease = ContentLease(window) else { return nil }
        self.mini = lease
        self.refresh = refresh
        self.pinned = pinned
        self.docked = docked
        self.detach = detach
        for p in [panel, target] {
            p.title = "Antigravity Island"
            p.backgroundColor = .clear
            p.isOpaque = false
            p.hasShadow = false
            p.isMovable = false
            p.hidesOnDeactivate = false
            p.isFloatingPanel = true
            p.animationBehavior = .none
            p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + (p === panel ? 8 : 9))
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            p.ignoresMouseEvents = true
        }
        let button = IslandButton()
        button.setAccessibilityElement(true)
        button.setAccessibilityRole(.button)
        button.setAccessibilityLabel("Antigravity Island")
        button.press = { [weak self] in self?.showMini() }
        target.contentView = button
        updateScreen()
        let content = NSHostingView(rootView: IslandView(host: self).environmentObject(self))
        content.sizingOptions = []
        panel.contentView = content
        NotificationCenter.default.addObserver(self, selector: #selector(updateScreen),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        setEnabled(!UserDefaults.standard.bool(forKey: Self.hiddenKey), persist: false)
        #if ISLAND_DEBUG
        if ProcessInfo.processInfo.environment["ANTIGRAVITY_ISLAND_PREVIEW"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.showMini()
                self?.holdUntil = .infinity
            }
        }
        #endif
    }

    static func anchored(_ size: CGSize, on screen: NSRect) -> NSRect {
        NSRect(x: screen.midX - size.width / 2, y: screen.maxY - size.height,
               width: size.width, height: size.height)
    }

    @objc private func updateScreen() {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
        screenFrame = screen.frame
        let gap = (screen.auxiliaryTopRightArea?.minX ?? 0) - (screen.auxiliaryTopLeftArea?.maxX ?? 0)
        let height = screen.safeAreaInsets.top
        notchSize = CGSize(width: gap > 0 && height > 0 ? gap : 210, height: height > 0 ? height : 32)
        resize()
        updateTarget()
    }

    private func resize() {
        let desired = showingConsole ? CGSize(width: 1100, height: 756)
                                     : CGSize(width: max(560, notchSize.width + 336), height: 416)
        let size = CGSize(width: min(desired.width, screenFrame.width - 16),
                          height: min(desired.height, screenFrame.height - 24))
        if openSize != size { openSize = size }
        let frame = Self.anchored(size, on: screenFrame)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    private var hitFrame: NSRect {
        let expanded = state == .expanded
        let size = CGSize(width: notchSize.width + 2 * sideZone + (expanded ? 24 : 0),
                          height: notchSize.height + (expanded ? (hoveredZone == .none ? 12 : 32) : 2))
        return Self.anchored(size, on: screenFrame)
    }

    private func updateTarget() {
        panel.ignoresMouseEvents = !enabled || state != .full
        target.ignoresMouseEvents = !enabled || state == .full
        if target.ignoresMouseEvents {
            target.orderOut(nil)
        } else {
            if target.frame != hitFrame { target.setFrame(hitFrame, display: true) }
            if !target.isVisible { target.orderFrontRegardless() }
        }
    }

    func setEnabled(_ value: Bool, persist: Bool = true) {
        if persist { UserDefaults.standard.set(!value, forKey: Self.hiddenKey) }
        guard enabled != value else { return }
        enabled = value
        if value {
            waitForExit = false
            updateScreen()
            panel.orderFrontRegardless()
            if let m = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] _ in
                self?.pointer(NSEvent.mouseLocation)
            }) { monitors.append(m) }
            if let m = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] event in
                self?.pointer(NSEvent.mouseLocation)
                return event
            }) { monitors.append(m) }
        } else {
            for monitor in monitors { NSEvent.removeMonitor(monitor) }
            monitors.removeAll()
            let wasDocked = showingConsole
            dismiss()
            panel.orderOut(nil)
            if wasDocked { detach() }
        }
        updateTarget()
    }

    func pointer(_ point: NSPoint) {
        guard enabled, state != .full else { return }
        let inside = hitFrame.insetBy(dx: -6, dy: -8).contains(point)
        if !inside { waitForExit = false }
        guard !waitForExit else { return }
        if state == .collapsed {
            guard inside else { return }
            state = .expanded
            startTimer()
            updateTarget()
        }
        let delta = point.x - screenFrame.midX
        let zone: Zone = inside && abs(delta) >= notchSize.width / 2 - 8 ? (delta < 0 ? .left : .right) : .none
        if zone != hoveredZone {
            hoveredZone = zone
            updateTarget()
        }
    }

    private func startTimer() {
        lastInside = now
        guard timer == nil else { return }
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.checkExit(at: NSEvent.mouseLocation, time: self.now,
                               busy: NSEvent.pressedMouseButtons != 0 || self.panel.attachedSheet != nil || NSApp.modalWindow != nil)
            }
        }
        timer = t
        RunLoop.main.add(t, forMode: .common)
    }

    func checkExit(at point: NSPoint, time: TimeInterval, busy: Bool) {
        let full = state == .full
        let area = full ? panel.frame : hitFrame.insetBy(dx: -6, dy: -8)
        if busy || (full && pinned()) || area.contains(point) {
            lastInside = time
        } else if time >= holdUntil && time - lastInside >= 0.4 {
            dismiss()
        }
    }

    func toggle() {
        if state == .full && !showingConsole { dismiss() }
        else { showMini() }
    }

    func showMini() {
        guard enabled else { return }
        releaseConsole()
        show()
    }

    func showConsole(window: NSWindow) -> Bool {
        guard enabled, !window.isVisible else { return false }
        if !showingConsole {
            guard let lease = ContentLease(window) else { return false }
            mini.restore()
            console = lease
            showingConsole = true
            docked(true)
        }
        show()
        return true
    }

    private func show() {
        waitForExit = false
        hoveredZone = .none
        resize()
        state = .full
        startTimer()
        holdUntil = now + 2
        updateTarget()
        panel.makeKey()
    }

    private func releaseConsole() {
        guard let console else { return }
        console.restore()
        self.console = nil
        showingConsole = false
        docked(false)
    }

    func detachConsole() {
        guard showingConsole else { return }
        dismiss()
        detach()
    }

    func dismiss() {
        timer?.invalidate()
        timer = nil
        holdUntil = 0
        state = .collapsed
        hoveredZone = .none
        waitForExit = hitFrame.insetBy(dx: -6, dy: -8).contains(NSEvent.mouseLocation)
        mini.restore()
        releaseConsole()
        updateTarget()
        if panel.isKeyWindow { panel.resignKey() }
    }

    func mount(_ slot: NSView) {
        guard enabled, state == .full else { return }
        let lease = console ?? mini
        guard lease.web.superview !== slot else { return }
        lease.move(to: slot)
        if !showingConsole { refresh() }
        DispatchQueue.main.async { [weak slot, weak lease] in
            guard let slot, let lease, lease.web.superview === slot else { return }
            slot.window?.makeFirstResponder(lease.web)
        }
    }

    func unmount(_ slot: NSView) {
        if mini.web.superview === slot { mini.restore() }
        if console?.web.superview === slot { console?.restore() }
    }
}

struct AntigravityContent: NSViewRepresentable {
    @EnvironmentObject var host: IslandHost
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) { host.mount(view) }
    static func dismantleNSView(_ view: NSView, coordinator: ()) { IslandHost.shared?.unmount(view) }
}

@MainActor @_cdecl("ag_install")
func installIsland(_ window: UnsafeMutableRawPointer, _ refresh: @escaping @convention(c) () -> Void,
                   _ pinned: @escaping @convention(c) () -> Bool, _ docked: @escaping @convention(c) (Bool) -> Void,
                   _ detach: @escaping @convention(c) () -> Void) -> Bool {
    IslandHost.shared = IslandHost(window: Unmanaged<NSWindow>.fromOpaque(window).takeUnretainedValue(),
                                   refresh: refresh, pinned: pinned, docked: docked, detach: detach)
    return IslandHost.shared?.enabled == true
}

@MainActor @_cdecl("ag_show_console")
func showConsole(_ window: UnsafeMutableRawPointer) -> Bool {
    IslandHost.shared?.showConsole(window: Unmanaged<NSWindow>.fromOpaque(window).takeUnretainedValue()) == true
}

@MainActor @_cdecl("ag_return_console")
func returnConsole() { if IslandHost.shared?.showingConsole == true { IslandHost.shared?.dismiss() } }

@MainActor @_cdecl("ag_preference")
func islandPreference(_ value: Int32) -> Bool {
    if value >= 0 { IslandHost.shared?.setEnabled(value != 0) }
    return IslandHost.shared?.enabled == true
}

@MainActor @_cdecl("ag_summary")
func updateIsland(_ summary: UnsafePointer<CChar>) {
    let value = String(cString: summary)
    if IslandHost.shared?.summary != value { IslandHost.shared?.summary = value }
}

@MainActor @_cdecl("ag_toggle")
func toggleIsland() { IslandHost.shared?.toggle() }

@MainActor @_cdecl("ag_dismiss")
func dismissIsland() { IslandHost.shared?.dismiss() }
