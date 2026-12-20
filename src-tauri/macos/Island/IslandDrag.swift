import AppKit
import SwiftUI

/// The small native hit target stays alive while SwiftUI animates the preview.
/// Accept references only. A promised file would require materializing its contents.
@MainActor
class IslandDropView: NSView {
    var onDragHover: ((Bool) -> Void)?
    var onDrop: (([URL]) -> Bool)?

    private var accepting = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.fileURL])
    }

    private func setAccepting(_ value: Bool) {
        guard accepting != value else { return }
        accepting = value
        onDragHover?(value)
    }

    private func canAccept(_ sender: NSDraggingInfo) -> Bool {
        onDrop != nil && sender.draggingSourceOperationMask.contains(.copy) &&
            sender.draggingPasteboard.canReadObject(
                forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        setAccepting(canAccept(sender))
        return accepting ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { setAccepting(false) }
    override func draggingEnded(_ sender: NSDraggingInfo) { setAccepting(false) }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        setAccepting(canAccept(sender))
        return accepting
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        defer { setAccepting(false) }
        guard canAccept(sender),
              let items = sender.draggingPasteboard.readObjects(
                forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        else { return false }
        let urls = items.filter { $0.isFileURL && $0.path.hasPrefix("/") }
        guard !urls.isEmpty else { return false }
        return onDrop?(urls) == true
    }
}

/// Transient references belong to the host. Dragging exports only the original URL.
@MainActor
struct IslandFileStrip: View {
    let urls: [URL]
    let chinese: Bool
    let clear: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveringClear = false

    var body: some View {
        if !urls.isEmpty {
            HStack(spacing: 10) {
                Label("\(urls.count)", systemImage: "tray.full")
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.8))
                    .accessibilityLabel(Text(chinese ? "暂存 \(urls.count) 项" : "Items on shelf: \(urls.count)"))
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 6) {
                        ForEach(Array(urls.enumerated()), id: \.offset) { _, url in
                            chip(url)
                        }
                    }
                }
                Button(action: clear) {
                    Image(systemName: "xmark")
                        .frame(width: 28, height: 28)
                        .background(.white.opacity(hoveringClear ? 0.16 : 0.07), in: Circle())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hoveringClear = $0 }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hoveringClear)
                .accessibilityLabel(Text(chinese ? "清空暂存" : "Clear shelf"))
                .help(chinese ? "清空暂存，原文件会保留" : "Clear the shelf and keep the original files")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(height: 40)
        }
    }

    private func chip(_ url: URL) -> some View {
        HStack(spacing: 5) {
            Image(systemName: url.hasDirectoryPath ? "folder" : "doc")
                .foregroundStyle(.white.opacity(0.7))
            Text(verbatim: url.lastPathComponent)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 160)
        }
        .padding(.horizontal, 9)
        .frame(height: 27)
        .background(.white.opacity(0.11), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
        .onDrag { NSItemProvider(object: url as NSURL) }
        .help(url.path)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: url.lastPathComponent))
        .accessibilityHint(Text(chinese ? "拖到其他应用" : "Drag to another app"))
    }
}
