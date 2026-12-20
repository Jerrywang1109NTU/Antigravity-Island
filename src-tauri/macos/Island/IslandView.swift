import AppKit
import SwiftUI

/// Keep the camera area clear, including while the silhouette is animating.
@MainActor
struct IslandView: View {
    @ObservedObject var host: IslandHost
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var chinese: Bool { Locale.preferredLanguages.first?.hasPrefix("zh") == true }
    private var open: Bool { host.state == .full }
    private var width: CGFloat { host.notchSize.width + host.sideZone * 2 }

    var body: some View {
        let size = host.visibleSize
        let outline = IslandOutline(flare: open ? 10 : 5, radius: open ? 26 : 13)
        ZStack(alignment: .top) {
            if open {
                VStack(spacing: 0) {
                    header
                    if !host.stagedFiles.isEmpty {
                        IslandFileStrip(urls: host.stagedFiles, chinese: chinese, clear: host.clearStagedFiles)
                    }
                    AntigravityContent()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .padding(.horizontal, 16)
                        .padding(.bottom, 14)
                }
                .frame(width: host.openSize.width, height: host.openSize.height)
                .transition(.opacity)
            } else {
                compact
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Antigravity Island"))
                    .accessibilityValue(Text(host.summary))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { host.showMini() }
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .foregroundStyle(.white)
        .background(Color.black)
        .clipShape(outline)
        .overlay(outline.stroke(.white.opacity(open ? 0.10 : 0), lineWidth: 1).allowsHitTesting(false))
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.87), value: host.state)
        .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.9), value: host.revealing)
        .frame(width: host.openSize.width, height: host.openSize.height, alignment: .top)
    }

    private var compact: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                appIcon
                    .frame(width: host.sideZone)
                    .offset(x: 2)
                Spacer().frame(width: host.notchSize.width)
                quotaStrip(labels: false)
                    .frame(width: host.sideZone)
                    .offset(x: -2)
            }
            .frame(width: width, height: host.notchSize.height)
            if host.revealing {
                detail
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .font(.system(size: 12, weight: .medium))
                    .frame(height: 24)
                    .transition(.opacity)
            }
        }
    }

    private var header: some View {
        let flank = max(0, (host.openSize.width - host.notchSize.width) / 2 - 30)
        return HStack(spacing: 0) {
            HStack(spacing: 6) {
                appIcon
                if flank >= 108 {
                    Text("Antigravity").font(.system(size: 13, weight: .semibold))
                }
            }
            .frame(width: flank, alignment: .leading)
            Spacer().frame(width: host.notchSize.width)
            HStack(spacing: 6) {
                if host.draggingFiles {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .foregroundStyle(blue)
                } else if !host.showingConsole || flank >= 170 {
                    quotaStrip(labels: flank >= (host.showingConsole ? 260 : 120))
                }
                // Mini already has its own pin and close buttons.
                if host.showingConsole {
                    HStack(spacing: 1) {
                        action("arrow.down.right.and.arrow.up.left", chinese ? "缩回 Mini" : "Back to Mini") {
                            host.showMini()
                        }
                        action("arrow.up.right.square", chinese ? "在独立窗口打开" : "Open in a separate window") {
                            host.detachConsole()
                        }
                        action(host.isPinned ? "pin.fill" : "pin",
                               host.isPinned ? (chinese ? "取消固定" : "Unpin") : (chinese ? "固定面板" : "Pin panel"),
                               selected: host.isPinned, perform: host.togglePin)
                        action("chevron.up", chinese ? "收起  Esc" : "Collapse  Esc", perform: host.dismiss)
                    }
                }
            }
            .frame(width: flank, alignment: .trailing)
        }
        .lineLimit(1)
        .frame(height: max(36, host.notchSize.height) + 6)
        .padding(.horizontal, 30)
    }

    private func action(_ symbol: String, _ title: String, selected: Bool = false, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .rotationEffect(.degrees(symbol == "pin" ? 30 : 0))
                .frame(width: 27, height: 27)
                .background(Capsule().fill(blue.opacity(selected ? 0.22 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(IslandActionStyle())
        .help(title)
        .accessibilityLabel(Text(title))
    }

    private var appIcon: some View {
        let icon: NSImage? = NSApp.applicationIconImage
        return Group {
            if let icon {
                Image(nsImage: icon).resizable().interpolation(.high).scaledToFit()
            } else {
                Image(systemName: "sparkles")
            }
        }
        .frame(width: 23, height: 23)
        .accessibilityLabel("Antigravity")
    }

    // Read the current Tauri tray summary. Missing quota and 0% are distinct.
    private func quota(_ prefix: String) -> Int? {
        guard let token = host.summary.split(whereSeparator: { $0.isWhitespace })
                .first(where: { $0.hasPrefix(prefix) && $0.hasSuffix("%") }),
              let n = Int(token.dropFirst(prefix.count).dropLast()), (0...100).contains(n)
        else { return nil }
        return n
    }

    private let amber = Color(red: 1, green: 0.64, blue: 0.44)
    private let blue = Color(red: 0.43, green: 0.76, blue: 1)
    private var restricted: Bool { host.summary.contains("🚫") }
    private var restriction: String { chinese ? "账号受限" : "Account restricted" }

    @ViewBuilder private var detail: some View {
        let left = host.hoveredZone == .left
        if host.draggingFiles {
            Label(chinese ? "松开以暂存文件" : "Release to hold files temporarily",
                  systemImage: "tray.and.arrow.down.fill").foregroundStyle(blue)
        } else if restricted {
            Text(restriction).foregroundStyle(amber)
        } else if let n = quota(left ? "C:" : "G:") {
            HStack(spacing: 7) {
                Text(left ? "Claude" : "Gemini").foregroundStyle(left ? amber : blue)
                Text("\(n)%").monospacedDigit()
            }
        } else {
            HStack(spacing: 8) {
                Text("Antigravity")
                Text(chinese ? "点击展开" : "Click to open").foregroundStyle(.white.opacity(0.65))
            }
        }
    }

    @ViewBuilder private func quotaStrip(labels: Bool) -> some View {
        let claude = quota("C:")
        let gemini = quota("G:")
        if restricted {
            Image(systemName: "nosign").foregroundStyle(amber).accessibilityLabel(Text(restriction))
        } else if claude != nil || gemini != nil {
            HStack(spacing: labels ? 10 : 4) {
                if let n = claude { meter("Claude", n, amber, labels) }
                if let n = gemini { meter("Gemini", n, blue, labels) }
            }
        } else if open {
            Text(host.showingConsole ? (chinese ? "控制台" : "Console") : "Mini")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.65))
        } else {
            Image(systemName: "chevron.down")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
        }
    }

    private func meter(_ name: String, _ value: Int, _ tint: Color, _ labels: Bool) -> some View {
        HStack(spacing: 4) {
            ZStack {
                Circle().stroke(tint.opacity(0.27), lineWidth: 2)
                Circle().trim(from: 0, to: CGFloat(value) / 100)
                    .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 10, height: 10)
            if labels {
                Text("\(name.prefix(1)) \(value)%")
                    .font(.system(size: 11, weight: .medium)).monospacedDigit()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(name) \(value)%"))
        .help("\(name) \(value)%")
    }
}

private struct IslandActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ActionLabel(configuration: configuration)
    }

    private struct ActionLabel: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovered = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .foregroundStyle(.white.opacity(hovered ? 1 : 0.75))
                .background(.white.opacity(configuration.isPressed ? 0.22 : hovered ? 0.13 : 0),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .onHover { hovered = $0 }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
        }
    }
}

private struct IslandOutline: Shape {
    var flare: CGFloat
    var radius: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(flare, radius) }
        set { flare = newValue.first; radius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let x = rect.minX + flare, right = rect.maxX - flare
        let y = rect.minY, bottom = rect.maxY
        let r = min(radius, rect.height - flare)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: y))
        p.addLine(to: CGPoint(x: rect.maxX, y: y))
        p.addQuadCurve(to: CGPoint(x: right, y: y + flare), control: CGPoint(x: right, y: y))
        p.addLine(to: CGPoint(x: right, y: bottom - r))
        p.addQuadCurve(to: CGPoint(x: right - r, y: bottom), control: CGPoint(x: right, y: bottom))
        p.addLine(to: CGPoint(x: x + r, y: bottom))
        p.addQuadCurve(to: CGPoint(x: x, y: bottom - r), control: CGPoint(x: x, y: bottom))
        p.addLine(to: CGPoint(x: x, y: y + flare))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: y), control: CGPoint(x: x, y: y))
        p.closeSubpath()
        return p
    }
}
