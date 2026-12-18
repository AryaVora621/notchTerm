import AppKit
import SwiftUI
import NotchTermCore

/// Deterministic UI fixtures never start pollers or issue commands to live agents.
@MainActor
enum NotchSnapshots {
    static func render(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = NotchStateStore(polling: false)
        let states = ["working", "done", "failed", "starting", "stopped", "working", "done"]
        let tints = ["#D97757", "#10A37F", "#4285F4", "#8B5CF6", "#D97757", "#10A37F", "#4285F4"]
        let names = ["Ember", "Moss", "Sky", "Violet", "Coral", "Fern", "Azure"]
        let records: [[String: Any]] = states.enumerated().map { index, status in
            ["name": names[index], "task": "Review draft", "app": "TextEdit", "window": "Release notes.txt",
             "model": "example:review-model", "tint": tints[index], "mode": "background", "status": status,
             "elapsed": 125.0, "commands_ok": 12, "commands_failed": status == "failed" ? 1 : 0]
        }
        let buddies = try CrewBuddy.decodeList(JSONSerialization.data(withJSONObject: records))
        let fixture = ImageRenderer(content: fakeFrame.frame(width: 640, height: 400))
        let frame = fixture.nsImage?.tiffRepresentation
        let actions = ["clicked #4", "typed \"Release notes\"", "pressed Return", "clicked #7", "typed \"Fixed the sidebar\"", "pressed Command+s", "asked: Confirm document changes", "task 1 done"]
        store.applyCrew(buddies.map { CrewBridge.Snapshot(buddy: $0, actions: actions, frame: frame) })
        let layout = NotchOverlayLayout(collapsedSize: CGSize(width: 440, height: 32), expandedSize: CGSize(width: 720, height: 480))
        try save(store: store, layout: layout, name: "collapsed", directory: directory)
        store.isExpanded = true
        store.selectBuddy("Ember")
        try save(store: store, layout: layout, name: "expanded-crew", directory: directory)
        store.selectBuddy("Moss")
        try save(store: store, layout: layout, name: "expanded-done", directory: directory)
        store.isExpanded = false
        store.refreshBar(now: Date().addingTimeInterval(121))
        try save(store: store, layout: layout, name: "collapsed-aged", directory: directory)
        let plain = NotchOverlayLayout(collapsedSize: CGSize(width: 240, height: 28), notchExclusionSize: .zero, activationSize: CGSize(width: 240, height: 28), topInset: 28)
        try save(store: store, layout: plain, name: "collapsed-no-notch", directory: directory)
        store.applyCrew([])
        store.isExpanded = false
        try save(store: store, layout: layout, name: "collapsed-idle", directory: directory)
    }

    private static func save(store: NotchStateStore, layout: NotchOverlayLayout, name: String, directory: URL) throws {
        let height: CGFloat = store.isExpanded ? 480 : 90
        let renderer = ImageRenderer(content: NotchRootView(store: store, layout: layout)
            .frame(width: 740, height: height)
            .background(Color(red: 0.12, green: 0.15, blue: 0.19))
            .environment(\.colorScheme, .dark))
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try png.write(to: directory.appendingPathComponent(name + ".png"))
    }

    private static var fakeFrame: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Circle().fill(.red).frame(width: 12, height: 12)
                Circle().fill(.yellow).frame(width: 12, height: 12)
                Circle().fill(.green).frame(width: 12, height: 12)
                Spacer()
                Text("Release notes.txt · DEMO").font(.system(size: 16))
                Spacer()
            }
            Divider()
            Text("Release notes").font(.system(size: 30, weight: .bold))
            Text("A shared view for every agent.").font(.system(size: 20))
            Text("✓ Terminal previews\n✓ Crew status and masked frames\n✓ Action-only transcript")
                .font(.system(size: 18, design: .monospaced)).lineSpacing(14)
            Spacer()
            Text("Synthetic snapshot fixture. No live app content.").font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .padding(24)
        .foregroundStyle(.white)
        .background(Color(white: 0.16))
    }
}
