import AppKit
import Combine
import NotchTermCore
import SwiftUI

final class NotchOverlayWindowController: NSWindowController {
    private let store = NotchStateStore()
    private let layout: NotchOverlayLayout
    private var cancellables: Set<AnyCancellable> = []
    private var pointerPollingTimer: Timer?
    private var collapseWorkItem: DispatchWorkItem?
    private var clickMonitors: [Any] = []

    /// Grace period before collapsing once the cursor leaves the panel. Stops
    /// the overlay from flickering shut on small cursor drift between the notch
    /// and the controls below it.
    private let collapseDelay: TimeInterval = 0.3

    init() {
        let initialScreen = NotchOverlayWindowController.resolveScreen()
        layout = NotchOverlayWindowController.makeLayout(for: initialScreen)

        let panel = OverlayPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        panel.isOpaque = false
        panel.backgroundColor = .clear
        // Above the system menu bar so the bar's top merges with the physical
        // notch instead of being clipped by the menu bar drawing over it.
        // .mainMenu + 3 is the level boringNotch uses for the same purpose.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true

        super.init(window: panel)

        // The hosting view must FILL the window. NSHostingView otherwise sizes to
        // its SwiftUI content's intrinsic size and floats inside the window,
        // which made the bar render well below the screen top even though the
        // window itself was correctly anchored. Pin it to a container content
        // view on all edges so the SwiftUI top aligns with the screen top.
        let hosting = NoSafeAreaHostingView(rootView: NotchRootView(store: store, layout: layout))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        let container = NSView()
        container.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: container.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        panel.contentView = container

        // The window always occupies the full expanded footprint and stays
        // top-anchored. Collapsed vs expanded is purely a SwiftUI content
        // animation, which keeps the genie transition smooth and avoids the
        // window-resize jank that previously fought the animation.
        positionWindow(on: initialScreen)
        setInteractive(false)
        startPointerPolling()
        installClickMonitors()

        // Collapse if the user switches to another app while the panel is open.
        NotificationCenter.default
            .addObserver(
                forName: NSApplication.didResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.collapse(clearingFocus: true)
                }
            }

        // Collapse the overlay once a message is sent into Terminal.
        store.requestCollapse = { [weak self] in
            self?.collapse(clearingFocus: true)
        }

        // Take focus only when the user actually focuses the input. Hovering the
        // notch should never steal focus from whatever they are working in.
        store.$isInputActive
            .removeDuplicates()
            .sink { [weak self] active in
                if active {
                    self?.activateForInput()
                }
            }
            .store(in: &cancellables)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        // orderFrontRegardless keeps the overlay visible without yanking focus
        // away from the user's active app at launch.
        window?.orderFrontRegardless()
    }

    private func positionWindow(on screen: NSScreen) {
        guard let window else {
            return
        }

        let frame = layout.frame(
            for: .expanded,
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame
        )
        window.setFrame(frame, display: true, animate: false)
    }

    /// When collapsed the window is click-through so it never blocks the apps
    /// underneath the large transparent footprint. When expanded it accepts
    /// clicks so the chips, terminal panes, and text field are usable.
    private func setInteractive(_ interactive: Bool) {
        window?.ignoresMouseEvents = !interactive
    }

    private func activateForInput() {
        guard let window else {
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func startPointerPolling() {
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateExpansionFromPointer()
            }
        }

        RunLoop.main.add(timer, forMode: .common)
        pointerPollingTimer = timer
    }

    /// Dismiss the panel as soon as the user clicks anywhere outside it, even if
    /// the message field still holds focus. This is the reliable "click off to
    /// close" path that pointer polling alone could not guarantee.
    private func installClickMonitors() {
        let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.collapseIfClickedOutside()
            }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.collapseIfClickedOutside()
            }
            return event
        }
        clickMonitors = [global, local].compactMap { $0 }
    }

    private func collapseIfClickedOutside() {
        guard store.isExpanded else {
            return
        }
        let point = NSEvent.mouseLocation
        guard let screen = screenContaining(point) else {
            return
        }
        if !layout.isWithinExpanded(point, screenFrame: screen.frame) {
            collapse(clearingFocus: true)
        }
    }

    private func updateExpansionFromPointer() {
        let point = NSEvent.mouseLocation
        guard let screen = screenContaining(point) else {
            return
        }
        let screenFrame = screen.frame

        if store.isExpanded {
            // Stay open while the cursor is over the expanded panel, or while the
            // message field is focused. Only "cursor left the panel AND input not
            // focused" begins the collapse.
            let keepOpen = layout.isWithinExpanded(point, screenFrame: screenFrame) || store.isInputActive
            if keepOpen {
                cancelScheduledCollapse()
            } else {
                scheduleCollapseIfNeeded()
            }
        } else if layout.isActivationPoint(point, screenFrame: screenFrame) {
            cancelScheduledCollapse()
            setExpanded(true)
        }
    }

    private func scheduleCollapseIfNeeded() {
        guard collapseWorkItem == nil else {
            return
        }

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else {
                return
            }
            self.collapseWorkItem = nil

            let point = NSEvent.mouseLocation
            let screenFrame = self.screenContaining(point)?.frame ?? .zero
            let keepOpen = self.layout.isWithinExpanded(point, screenFrame: screenFrame) || self.store.isInputActive
            if !keepOpen {
                self.setExpanded(false)
            }
        }

        collapseWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + collapseDelay, execute: workItem)
    }

    private func cancelScheduledCollapse() {
        collapseWorkItem?.cancel()
        collapseWorkItem = nil
    }

    private func collapse(clearingFocus: Bool) {
        cancelScheduledCollapse()
        if clearingFocus {
            window?.makeFirstResponder(nil)
        }
        setExpanded(false)
    }

    private func setExpanded(_ expanded: Bool) {
        guard store.isExpanded != expanded else {
            return
        }

        setInteractive(expanded)
        if !expanded {
            store.isInputActive = false
        }

        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
            store.isExpanded = expanded
        }
    }

    private func screenContaining(_ point: CGPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) } ?? window?.screen ?? NSScreen.main
    }
}

private extension NotchOverlayWindowController {
    static func resolveScreen() -> NSScreen {
        let point = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(point) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
            ?? NSScreen()
    }

    /// Builds the layout from the live screen so the overlay sits on the real
    /// notch and hugs it, instead of using one hardcoded width for every Mac.
    static func makeLayout(for screen: NSScreen) -> NotchOverlayLayout {
        let frame = screen.frame
        var notchHeight: CGFloat = 32
        var notchWidth: CGFloat = 200

        if #available(macOS 12.0, *) {
            let top = screen.safeAreaInsets.top
            if top > 0 {
                notchHeight = top
            }
            if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
                let measured = frame.width - left.width - right.width
                if measured > 0 {
                    notchWidth = measured
                }
            }
        }

        // Compact chips that hug the notch rather than spanning the bar.
        let chipWidth: CGFloat = 58
        let collapsed = CGSize(
            width: notchWidth + chipWidth * 2,
            height: notchHeight + 38
        )
        let expanded = CGSize(
            width: min(frame.width - 80, 720),
            height: 320
        )
        let activation = CGSize(
            width: notchWidth + 24,
            height: notchHeight + 8
        )

        return NotchOverlayLayout(
            collapsedSize: collapsed,
            expandedSize: expanded,
            notchExclusionSize: CGSize(width: notchWidth, height: notchHeight),
            activationSize: activation
        )
    }
}

/// Hosting view that reports zero safe-area insets so SwiftUI content can draw
/// up into the notch / menu-bar region instead of being pushed below it.
private final class NoSafeAreaHostingView<Content: View>: NSHostingView<Content> {
    override var safeAreaInsets: NSEdgeInsets {
        NSEdgeInsets()
    }
}

private final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        true
    }

    /// By default AppKit clamps windows out of the menu-bar region, which pushed
    /// the overlay ~one menu-bar-height below the notch. Returning the frame
    /// unchanged lets it sit flush against the physical top of the screen.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}
