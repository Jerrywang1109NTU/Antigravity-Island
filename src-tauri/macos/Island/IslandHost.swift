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
    var nativeEscape: (() -> Void)?

    // Focused WebViews must see the real key event first. Their own handlers
    // unwind search, menus and dialogs before dismissing the whole island.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53,
           event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
           attachedSheet == nil, NSApp.modalWindow == nil,
           firstResponder == nil || firstResponder === self || firstResponder === contentView,
           let nativeEscape {
            if !event.isARepeat { nativeEscape() }
            return
        }
        super.sendEvent(event)
    }
}

/// Only this notch-sized target intercepts clicks when the island is at rest.
/// A full transparent NSPanel with a custom hitTest would block windows below.
private final class IslandButton: IslandDropView {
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
    @Published private(set) var isPinned = false
    @Published private(set) var draggingFiles = false
    @Published private(set) var stagedFiles: [URL] = []
    @Published var summary = ""
    let sideZone: CGFloat = 48
    private(set) var enabled = false
    private let mini: ContentLease
    private var console: ContentLease?
    private let refresh: () -> Void
    private let pinned: () -> Bool
    private let setPinned: (Bool) -> Void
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
    private var exitProbe: UUID?
    private var probeStarted: TimeInterval = 0
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init?(window: NSWindow, refresh: @escaping () -> Void, pinned: @escaping () -> Bool,
          setPinned: @escaping (Bool) -> Void, docked: @escaping (Bool) -> Void,
          detach: @escaping () -> Void) {
        guard let lease = ContentLease(window) else { return nil }
        self.mini = lease
        self.refresh = refresh
        self.pinned = pinned
        self.setPinned = setPinned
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
        panel.nativeEscape = { [weak self] in
            if self?.state == .full { self?.dismiss() }
        }
        let button = IslandButton(frame: .zero)
        button.setAccessibilityElement(true)
        button.setAccessibilityRole(.button)
        button.setAccessibilityLabel("Antigravity Island")
        button.press = { [weak self] in
            guard let self, self.state != .full else { return }
            self.showMini()
        }
        button.onDragHover = { [weak self] over in self?.dragHover(over) }
        button.onDrop = { [weak self] urls in self?.stage(urls) ?? false }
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
        let measured = CGSize(width: gap > 0 && height > 0 ? gap : 210, height: height > 0 ? height : 32)
        if notchSize != measured { notchSize = measured }
        resize()
        updateTarget()
    }

    private func resize() {
        let desired = showingConsole ? CGSize(width: 1100, height: 756)
                                     : CGSize(width: max(560, notchSize.width + 336), height: 416)
        let size = CGSize(width: min(desired.width, screenFrame.width - 16),
                          height: min(desired.height + (stagedFiles.isEmpty ? 0 : 40), screenFrame.height - 24))
        if openSize != size { openSize = size }
        let frame = Self.anchored(size, on: screenFrame)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    // The rendering and the physical click/drag window must always agree.
    // In full mode leave both sides of the camera available to the header.
    var revealing: Bool { state == .expanded && (hoveredZone != .none || draggingFiles) }

    var visibleSize: CGSize {
        if state == .full { return openSize }
        return CGSize(width: notchSize.width + 2 * sideZone + (state == .expanded ? 20 : 0),
                      height: notchSize.height + (state == .expanded ? (revealing ? 36 : 12) : 2))
    }

    private var hitFrame: NSRect {
        if state == .full { return Self.anchored(notchSize, on: screenFrame) }
        return Self.anchored(visibleSize, on: screenFrame)
    }

    private var trigger: NSRect {
        Self.anchored(CGSize(width: notchSize.width + 2 * sideZone + 12,
                             height: notchSize.height + 10), on: screenFrame)
    }

    private func updateTarget() {
        panel.ignoresMouseEvents = !enabled || state != .full
        target.ignoresMouseEvents = !enabled
        if !target.ignoresMouseEvents {
            if target.frame != hitFrame { target.setFrame(hitFrame, display: true) }
            if !target.isVisible { target.orderFrontRegardless() }
        } else {
            target.orderOut(nil)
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
        if state == .collapsed {
            guard trigger.contains(point) else { waitForExit = false; return }
            guard !waitForExit else { return }
            state = .expanded
            startTimer()
            updateTarget()
        }

        let delta = point.x - screenFrame.midX
        let inSide = abs(delta) >= notchSize.width / 2 - 10 &&
            abs(delta) <= notchSize.width / 2 + sideZone + 10 &&
            point.y >= screenFrame.maxY - notchSize.height - 36 && point.y <= screenFrame.maxY
        let zone: Zone = inSide ? (delta < 0 ? .left : .right) : .none
        if zone != hoveredZone {
            hoveredZone = zone
            updateTarget()
        }
    }

    func dragHover(_ active: Bool) {
        guard enabled, active != draggingFiles else { return }
        draggingFiles = active
        if active {
            if state == .collapsed {
                state = .expanded
                startTimer()
            }
            exitProbe = nil
            lastInside = now
        } else if state == .expanded {
            holdUntil = 0
        }
        updateTarget()
    }

    // File URLs never enter the web app or the account store. A drag can be
    // picked up again from this panel until it closes, with no disk copy.
    func stage(_ urls: [URL]) -> Bool {
        guard enabled else { return false }
        let local = urls.filter(\.isFileURL)
        guard !local.isEmpty else { return false }
        draggingFiles = false
        var seen = Set(stagedFiles)
        stagedFiles.append(contentsOf: local.filter { seen.insert($0).inserted })
        if state != .full { showMini() } else { resize() }
        lastInside = now
        holdUntil = now + 3
        return true
    }

    func clearStagedFiles() {
        stagedFiles = []
        holdUntil = 0
        lastInside = now
        resize()
    }

    func togglePin() {
        guard enabled, state == .full else { return }
        let value = !pinned()
        setPinned(value)
        isPinned = value
        exitProbe = nil
        lastInside = now
    }

    private func startTimer() {
        lastInside = now
        guard timer == nil else { return }
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollExit() }
        }
        timer = t
        RunLoop.main.add(t, forMode: .common)
    }

    private var interacting: Bool {
        NSEvent.pressedMouseButtons != 0 || panel.attachedSheet != nil ||
            NSApp.modalWindow != nil || RunLoop.current.currentMode == .eventTracking
    }

    private func pollExit() {
        checkExit(at: NSEvent.mouseLocation, time: now, busy: interacting, inspectWeb: true)
    }

    func checkExit(at point: NSPoint, time: TimeInterval, busy: Bool, inspectWeb: Bool = false) {
        guard enabled, state != .collapsed else { return }
        let full = state == .full
        let area = full ? panel.frame : hitFrame
        let pin = full && pinned()
        if pin != isPinned {
            isPinned = pin
            lastInside = time
        }
        if busy || draggingFiles || pin || area.contains(point) {
            lastInside = time
            exitProbe = nil
            return
        }
        let grace: TimeInterval = stagedFiles.isEmpty ? 0.4 : 5
        guard time >= holdUntil, time - lastInside >= grace else { return }
        guard full, inspectWeb else { dismiss(); return }
        // Only ask the mounted, local WebView when an exit is actually due.
        // No text, paths, or form values cross the WebKit boundary.
        if exitProbe != nil {
            if time - probeStarted > 1 { dismiss() }
            return
        }
        let id = UUID()
        exitProbe = id
        probeStarted = time
        let web = (console ?? mini).web
        web.evaluateJavaScript(Self.interactionCheck, in: nil, in: .defaultClient) { [weak self, weak web] result in
            guard let self, self.exitProbe == id, self.state == .full,
                  web === (self.console ?? self.mini).web else { return }
            self.exitProbe = nil
            let editing = (try? result.get() as? Bool) == true
            self.checkExit(at: NSEvent.mouseLocation, time: self.now,
                           busy: self.interacting || (editing && self.panel.isKeyWindow))
        }
    }

    static let interactionCheck = """
    (() => {
      const element = document.activeElement;
      if (element && (element.isContentEditable ||
          (element.matches('input:not([readonly]), textarea:not([readonly])') &&
           !element.matches('[type=checkbox],[type=radio],[type=range],[type=button],[type=submit],[type=color]')))) return true;
      return Array.from(document.querySelectorAll(
        'dialog[open], .modal-open, [role=dialog], [role=menu], [aria-expanded=true], .fixed.inset-0'
      )).some(node => node.getClientRects().length && getComputedStyle(node).visibility !== 'hidden');
    })()
    """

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
        isPinned = pinned()
        exitProbe = nil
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
        exitProbe = nil
        if state == .full { setPinned(false) }
        isPinned = false
        stagedFiles = []
        draggingFiles = false
        holdUntil = 0
        state = .collapsed
        hoveredZone = .none
        waitForExit = trigger.contains(NSEvent.mouseLocation)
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
                   _ pinned: @escaping @convention(c) () -> Bool, _ setPinned: @escaping @convention(c) (Bool) -> Void,
                   _ docked: @escaping @convention(c) (Bool) -> Void,
                   _ detach: @escaping @convention(c) () -> Void) -> Bool {
    IslandHost.shared = IslandHost(window: Unmanaged<NSWindow>.fromOpaque(window).takeUnretainedValue(),
                                   refresh: refresh, pinned: pinned, setPinned: setPinned, docked: docked, detach: detach)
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
