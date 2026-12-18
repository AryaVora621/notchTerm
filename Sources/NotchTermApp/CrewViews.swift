import SwiftUI
import NotchTermCore

func crewTint(_ tint: String) -> Color {
    let value = tint.hasPrefix("#") && tint.count == 7 ? UInt32(tint.dropFirst(), radix: 16) : nil
    let rgb = value ?? 0xD97757
    return Color(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
}

struct PixelClawd: View {
    let tint: String
    private let pixels = [
        "000000000000", "001111111100", "111111111111", "101101101101",
        "101101101101", "001111111100", "001111111100", "001010010100",
        "011010010110"
    ]

    var body: some View {
        Canvas { context, size in
            let unit = min(size.width / 12, size.height / 9)
            for (y, row) in pixels.enumerated() {
                for (x, pixel) in row.enumerated() where pixel == "1" {
                    context.fill(Path(CGRect(x: CGFloat(x) * unit, y: CGFloat(y) * unit, width: unit, height: unit)), with: .color(color))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var color: Color { crewTint(tint) }

}

struct CrewChip: View {
    let buddy: CrewBuddy
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 2) {
            PixelClawd(tint: buddy.tint).frame(width: 22, height: 18)
            Group {
                switch buddy.status {
                case .done: Image(systemName: "checkmark").foregroundStyle(.green)
                case .failed: Image(systemName: "xmark").foregroundStyle(.red)
                case .stopped: Image(systemName: "stop.fill").foregroundStyle(.gray)
                case .starting, .working:
                    Circle().fill(buddy.status == .working ? Color.green : Color.yellow)
                        .frame(width: 4, height: 4)
                        .opacity(pulse ? 1 : 0.35)
                        .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: pulse)
                        .onAppear { pulse = true }
                }
            }
            .font(.system(size: 7, weight: .bold))
            .frame(width: 6)
        }
        .opacity(buddy.status.isFinished ? 0.4 : 1)
        .help("\(buddy.name): \(buddy.status.rawValue)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(buddy.name), \(buddy.status.rawValue)")
    }
}

struct CrewDetailView: View {
    @ObservedObject var store: NotchStateStore
    let buddy: CrewBuddy
    @State private var confirmPrune = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                PixelClawd(tint: buddy.tint).frame(width: 32, height: 24)
                VStack(alignment: .leading, spacing: 3) {
                    Text(buddy.name).foregroundStyle(crewTint(buddy.tint)).font(.system(size: 14, weight: .semibold)).lineLimit(1).help(buddy.name)
                    Text(buddy.model).font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1).help(buddy.model)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text(buddy.status.rawValue.capitalized).foregroundStyle(statusColor)
                    Text(buddy.elapsedText).monospacedDigit().foregroundStyle(.secondary)
                }.font(.system(size: 11, weight: .medium))
            }
            Text(buddy.app + (buddy.window.map { " · " + $0 } ?? ""))
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                .help(buddy.app + (buddy.window.map { " · " + $0 } ?? ""))
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.05))
                    if let frame = store.crewFrames[buddy.name] {
                        Image(nsImage: frame).resizable().aspectRatio(contentMode: .fit)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "rectangle.dashed").font(.system(size: 24))
                            Text("Waiting for masked frame").font(.system(size: 10))
                        }.foregroundStyle(.white.opacity(0.4))
                    }
                }
                .frame(width: 320, height: 200)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .accessibilityLabel("Latest masked frame for \(buddy.name)")

                VStack(alignment: .leading, spacing: 6) {
                    Text("ACTIONS").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                    if store.snapshotMode { actionFeed }
                    else { ScrollView { actionFeed.textSelection(.enabled) } }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 200)
            }
            HStack {
                Text("\(buddy.commandsOK) ok · \(buddy.commandsFailed) failed")
                    .font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                Spacer()
                if store.snapshotMode {
                    Text("Stop").foregroundStyle(.red).padding(5).background(.white.opacity(0.08), in: Capsule())
                    if buddy.status.isFinished { Text("Remove").padding(5).background(.white.opacity(0.08), in: Capsule()) }
                } else {
                    Button("Stop") { store.stopSelectedBuddy() }
                        .tint(.red)
                        .disabled(store.crewCommandPending || buddy.status == .stopped)
                    if buddy.status.isFinished {
                        Button("Remove") { confirmPrune = true }
                            .disabled(store.crewCommandPending)
                            .help("Remove all finished buddies using crew.py prune")
                    }
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .confirmationDialog("Remove all finished buddies?", isPresented: $confirmPrune) {
            Button("Remove all finished", role: .destructive) { store.removeFinishedBuddies() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Freefall prune removes every done, failed or stopped buddy, including their logs and frames. Active buddies stay.")
        }
    }

    private var actionFeed: some View {
        VStack(alignment: .leading, spacing: 6) {
            let actions = store.crewActions[buddy.name] ?? []
            if actions.isEmpty { Text("No actions yet").foregroundStyle(.white.opacity(0.4)) }
            ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
                Text(action).foregroundStyle(action.hasPrefix("error:") || action.hasPrefix("failed:") ? .orange : .white.opacity(0.82))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }.font(.system(size: 10, design: .monospaced))
    }

    private var statusColor: Color {
        switch buddy.status {
        case .working, .done: return .green
        case .failed: return .red
        case .starting: return .yellow
        case .stopped: return .gray
        }
    }
}
