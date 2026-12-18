import SwiftUI
import NotchTermCore

struct NotchRootView: View {
    @ObservedObject var store: NotchStateStore
    let layout: NotchOverlayLayout

    var body: some View {
        VStack(spacing: 6) {
            CollapsedNotchBar(store: store, layout: layout)

            if store.isExpanded {
                ExpandedPanel(store: store)
                    .frame(width: layout.expandedSize.width)
                    .transition(.genie)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(.all, edges: .all)
    }
}

private struct CollapsedNotchBar: View {
    @ObservedObject var store: NotchStateStore
    let layout: NotchOverlayLayout

    private var contentBandHeight: CGFloat {
        layout.collapsedSize.height - layout.notchExclusionSize.height
    }

    private var sideWidth: CGFloat {
        (layout.collapsedSize.width - layout.notchExclusionSize.width) / 2 + (store.buddies.isEmpty ? 0 : 120)
    }

    private var barWidth: CGFloat { sideWidth * 2 + layout.notchExclusionSize.width }

    var body: some View {
        ZStack(alignment: .top) {
            NotchShellShape(
                notchWidth: layout.notchExclusionSize.width,
                notchHeight: layout.notchExclusionSize.height
            )
            .fill(.black.opacity(0.9))
            .overlay(
                NotchShellShape(
                    notchWidth: layout.notchExclusionSize.width,
                    notchHeight: layout.notchExclusionSize.height
                )
                .stroke(.white.opacity(0.12), lineWidth: 1)
            )

            VStack(spacing: 0) {
                Color.clear
                    .frame(height: layout.notchExclusionSize.height)

                HStack(spacing: 0) {
                    HStack(spacing: 6) {
                        ForEach(Array(store.buddies.prefix(3))) { buddy in CrewChip(buddy: buddy) }
                        AgentSideChip(
                            session: store.session(for: .claude),
                            selected: store.selectedBuddyName == nil && store.selectedSessionID == .claude,
                            edge: .leading
                        )
                        .frame(width: 58)
                    }
                    .frame(width: sideWidth, height: contentBandHeight, alignment: .trailing)

                    Color.clear.frame(width: layout.notchExclusionSize.width, height: contentBandHeight)

                    HStack(spacing: 6) {
                        AgentSideChip(
                            session: store.session(for: .codex),
                            selected: store.selectedBuddyName == nil && store.selectedSessionID == .codex,
                            edge: .trailing
                        )
                        .frame(width: 58)
                        ForEach(Array(store.buddies.dropFirst(3).prefix(2))) { buddy in CrewChip(buddy: buddy) }
                        if store.buddies.count > 5 {
                            Text("+\(store.buddies.count - 5)")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        }
                    }
                    .frame(width: sideWidth, height: contentBandHeight, alignment: .leading)
                }
            }
        }
        .frame(width: barWidth, height: layout.collapsedSize.height)
        .foregroundStyle(.white)
    }
}

/// Compact collapsed indicator: just the pixel agent mark hugging the notch
/// plus a small status pip. Names and details live in the expanded panel.
private struct AgentSideChip: View {
    enum Edge {
        case leading
        case trailing
    }

    let session: SessionPreviewState
    let selected: Bool
    let edge: Edge

    private var isActive: Bool {
        session.statusText == "Active"
    }

    var body: some View {
        HStack(spacing: 5) {
            if edge == .trailing {
                statusPip
            }

            PixelAgentMark(sessionID: session.id, active: isActive)
                .frame(width: 18, height: 18)

            if edge == .leading {
                statusPip
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(.white.opacity(selected ? 0.14 : 0.0), in: Capsule())
        .frame(maxWidth: .infinity, alignment: edge == .leading ? .trailing : .leading)
        .padding(edge == .leading ? .trailing : .leading, 6)
    }

    private var statusPip: some View {
        Circle()
            .fill(statusColor)
            .frame(width: 6, height: 6)
            .shadow(color: statusColor.opacity(isActive ? 0.8 : 0), radius: 3)
    }

    private var statusColor: Color {
        switch session.statusText {
        case "Active":
            return .green
        case "Idle":
            return .yellow.opacity(0.9)
        case "Cancelled":
            return .orange
        case "Offline":
            return .red.opacity(0.7)
        default:
            return .white.opacity(0.4)
        }
    }
}

private struct NotchShellShape: Shape {
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let baseOverlap: CGFloat = 7
        let baseRect = CGRect(
            x: rect.minX,
            y: rect.minY + notchHeight - baseOverlap,
            width: rect.width,
            height: rect.height - notchHeight + baseOverlap
        )
        let notchRect = CGRect(
            x: rect.midX - notchWidth / 2,
            y: rect.minY,
            width: notchWidth,
            height: notchHeight + baseOverlap
        )

        path.addRoundedRect(in: baseRect, cornerSize: CGSize(width: 19, height: 19))
        path.addRoundedRect(in: notchRect, cornerSize: CGSize(width: 0, height: 0))
        return path
    }
}

private struct ExpandedPanel: View {
    @ObservedObject var store: NotchStateStore
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Crew (\(store.activeCrewCount) active)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.65))
                Spacer()
                if store.crewCommandPending { ProgressView().controlSize(.mini) }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    agentTab("Claude", selected: store.selectedBuddyName == nil && store.selectedSessionID == .claude) { store.select(.claude) }
                    agentTab("Codex", selected: store.selectedBuddyName == nil && store.selectedSessionID == .codex) { store.select(.codex) }
                    ForEach(store.buddies) { buddy in
                        agentTab(buddy.name, selected: store.selectedBuddyName == buddy.name) { store.selectBuddy(buddy.name) }
                    }
                }
            }
            if let error = store.crewError {
                Text(error).font(.system(size: 10)).foregroundStyle(.orange).lineLimit(2)
            }
            if let buddy = store.selectedBuddy {
                CrewDetailView(store: store, buddy: buddy)
            } else {
            HStack(spacing: 12) {
                TerminalPreview(session: store.session(for: .claude), selected: store.selectedSessionID == .claude) {
                    store.select(.claude)
                }
                TerminalPreview(session: store.session(for: .codex), selected: store.selectedSessionID == .codex) {
                    store.select(.codex)
                }
            }

            HStack(spacing: 8) {
                Text(store.selectedSessionID == .claude ? "Claude" : "Codex")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.68))
                    .frame(width: 52, alignment: .leading)

                TextField("Send a message", text: $store.inputDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
                    .foregroundStyle(.white)
                    .focused($inputFocused)
                    .onSubmit {
                        store.sendDraft()
                    }

                Button("Send") {
                    store.sendDraft()
                }
                .buttonStyle(PrimaryButtonStyle())

                Button("Esc") {
                    store.sendEscape()
                }
                .buttonStyle(EStopButtonStyle())
            }
            }
        }
        .padding(12)
        .background(.black.opacity(0.86), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(.white.opacity(0.12), lineWidth: 1)
        )
        .foregroundStyle(.white)
        // Keep the overlay alive while the field holds focus so cursor drift
        // off the panel does not collapse the window mid-message.
        .onChange(of: inputFocused) { focused in
            store.isInputActive = focused
        }
        .onChange(of: store.selectedBuddyName) { _ in inputFocused = false }
    }

    private func agentTab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.white.opacity(selected ? 0.18 : 0.06), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct TerminalPreview: View {
    let session: SessionPreviewState
    let selected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    PixelAgentMark(sessionID: session.id, active: session.statusText == "Active")
                        .frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(session.displayName)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                        Text(session.command)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.48))
                    }
                    Spacer()
                    Text(session.statusText)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.62))
                }

                Text(session.output)
                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(10)
                    .background(.black.opacity(0.36), in: RoundedRectangle(cornerRadius: 8))
            }
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading)
            .background(.white.opacity(selected ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(selected ? accentColor(session.id).opacity(0.85) : .white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func accentColor(_ sessionID: CLISessionID) -> Color {
        sessionID == .claude ? .orange : .cyan
    }
}

private struct PixelAgentMark: View {
    let sessionID: CLISessionID
    let active: Bool

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.22)
                    .fill(accent.opacity(active ? 0.95 : 0.72))

                HStack(spacing: size * 0.14) {
                    eye(height: active ? size * 0.32 : size * 0.18, size: size)
                    eye(height: active ? size * 0.32 : size * 0.18, size: size)
                }
            }
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(.white.opacity(active ? 0.65 : 0.25))
                    .frame(width: size * 0.55, height: max(1, size * 0.08))
                    .offset(y: size * 0.18)
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func eye(height: CGFloat, size: CGFloat) -> some View {
        Rectangle()
            .fill(.black.opacity(0.72))
            .frame(width: size * 0.16, height: height)
    }

    private var accent: Color {
        sessionID == .claude ? .orange : .cyan
    }
}

/// macOS-inspired "genie" reveal: the panel unfurls out of the notch by scaling
/// up from the top-center while fading and sharpening into focus.
private struct GenieEffect: ViewModifier {
    let progress: Double

    func body(content: Content) -> some View {
        content
            .scaleEffect(
                x: 0.62 + 0.38 * progress,
                y: max(0.01, progress),
                anchor: .top
            )
            .opacity(progress)
            .blur(radius: (1 - progress) * 6)
    }
}

private extension AnyTransition {
    static var genie: AnyTransition {
        .modifier(
            active: GenieEffect(progress: 0),
            identity: GenieEffect(progress: 1)
        )
    }
}

private struct EStopButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Color.red.opacity(configuration.isPressed ? 0.95 : 0.76), in: Capsule())
    }
}

private struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(.black)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(Color.white.opacity(configuration.isPressed ? 0.75 : 0.95), in: RoundedRectangle(cornerRadius: 8))
    }
}
