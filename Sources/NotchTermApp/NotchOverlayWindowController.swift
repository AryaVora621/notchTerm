import AppKit
import Combine
import NotchTermCore
import SwiftUI

final class NotchOverlayWindowController: NSWindowController {
    private let store = NotchStateStore()
    private var layout: NotchOverlayLayout
    private var anchorScreen: NSScreen
    private var hosting: NoSafeAreaHostingView<NotchRootView>?
    private var cancellables: Set<AnyCancellable> = []
    private var pointerPollingTimer: Timer?
    private var collapseWorkItem: DispatchWorkItem?
    private var clickMonitors: [Any] = []
    private var hoverStarted: Date?
    private var waitForPointerExit = false

    /// Grace period before collapsing once the cursor leaves the panel. Stops
    /// the overlay from flickering shut on small cursor drift between the notch
    /// and the controls below it.
    private let collapseDelay: TimeInterval = 0.3

    init() {
        let screen = Self.resolveScreen()
        anchorScreen = screen
        layout = Self.makeLayout(for: screen)
        let panel = OverlayPanel(contentRect: .zero,
                                 styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                                 backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // Above the system menu bar so chips can hug the physical notch.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.acceptsMouseMovedEvents = true
        super.init(window: panel)

        // Pin the hosting view on every edge. Intrinsic sizing must not float the
        // rendered bar below the frame used by pointer hit testing.
        let hosting = NoSafeAreaHostingView(rootView: NotchRootView(store: store, layout: layout))
        self.hosting = hosting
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
        store.requestToggle = { [weak self] in
            guard let self else { return }
            if self.store.isExpanded { self.collapse(clearingFocus: true) }
            else { self.setExpanded(true) }
        }
        store.requestOpenBuddy = { [weak self] name in
            self?.store.selectBuddy(name)
            self?.setExpanded(true)
        }
        // Collapse after sending a message into Terminal.
        store.requestCollapse = { [weak self] in self?.collapse(clearingFocus: true) }
        store.$isInputActive.removeDuplicates().sink { [weak self] active in
            if active { self?.activateForInput() }
        }.store(in: &cancellables)
        store.$barBuddies.combineLatest(store.$showTerminalSessions).sink { [weak self] _, _ in
            // Published values arrive before assignment, so reconcile on the next turn.
            DispatchQueue.main.async { self?.refreshWindow() }
        }.store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
            .sink { [weak self] _ in self?.collapse(clearingFocus: true) }.store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.refreshScreen() }.store(in: &cancellables)
        refreshWindow()
        startPointerPolling()
        installClickMonitors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func showWindow(_ sender: Any?) { refreshWindow() }

    /// The menu item also gives access to finished buddies after their chips expire.
    func showCrew() {
        guard !store.buddies.isEmpty || store.showTerminalSessions else { return }
        setExpanded(true)
    }

    private var barFrame: CGRect {
        guard let window, window.isVisible else { return .zero }
        // Derive hit coordinates from the actual window after AppKit positioning,
        // not a second screen-centred activation rectangle.
        return CGRect(x: window.frame.midX - layout.collapsedSize.width / 2,
                      y: window.frame.maxY - layout.collapsedSize.height,
                      width: layout.collapsedSize.width, height: layout.collapsedSize.height)
    }

    private func refreshScreen() {
        anchorScreen = NSScreen.screens.first { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber == anchorScreen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber } ?? Self.resolveScreen()
        layout = Self.makeLayout(for: anchorScreen)
        hosting?.rootView = NotchRootView(store: store, layout: layout)
        refreshWindow()
    }

    private func refreshWindow() {
        guard let window else { return }
        let visible = store.hasBarContent || (store.isExpanded && !store.buddies.isEmpty)
        guard visible else {
            store.isExpanded = false
            store.isInputActive = false
            hoverStarted = nil
            window.ignoresMouseEvents = true
            window.orderOut(nil)
            window.setFrame(.zero, display: false)
            return
        }
        // A collapsed window occupies only its painted bar, not a transparent
        // expanded footprint. It accepts chip clicks without blocking apps below.
        let frame = layout.frame(for: store.isExpanded ? .expanded : .collapsed,
                                 screenFrame: anchorScreen.frame, visibleFrame: anchorScreen.visibleFrame)
        window.setFrame(frame, display: true, animate: false)
        window.ignoresMouseEvents = false
        window.orderFrontRegardless()
    }

    private func activateForInput() {
        guard let window else { return }
        // Only the text field takes focus; hover never activates the app.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func startPointerPolling() {
        let timer = Timer(timeInterval: 0.025, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.updateExpansionFromPointer() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pointerPollingTimer = timer
    }

    /// Dismiss on outside clicks even when a text field is holding focus.
    private func installClickMonitors() {
        let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in self?.collapseIfClickedOutside() }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            self?.collapseIfClickedOutside()
            return event
        }
        clickMonitors = [global, local].compactMap { $0 }
    }

    private func collapseIfClickedOutside() {
        guard store.isExpanded, let window, !window.frame.contains(NSEvent.mouseLocation) else { return }
        collapse(clearingFocus: true)
    }

    private func updateExpansionFromPointer() {
        let point = NSEvent.mouseLocation
        let onBar = store.hasBarContent && barFrame.contains(point)
        if !onBar { waitForPointerExit = false; hoverStarted = nil }
        if store.isExpanded {
            let keepOpen = (window?.frame.insetBy(dx: -12, dy: -12).contains(point) ?? false) || store.isInputActive
            if keepOpen { cancelScheduledCollapse() }
            else { scheduleCollapseIfNeeded() }
        } else if onBar && !waitForPointerExit {
            if let start = hoverStarted {
                if Date().timeIntervalSince(start) >= 0.15 { setExpanded(true) }
            } else { hoverStarted = Date() }
        }
    }

    private func scheduleCollapseIfNeeded() {
        guard collapseWorkItem == nil else { return }
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.collapseWorkItem = nil
            let keepOpen = (self.window?.frame.insetBy(dx: -12, dy: -12).contains(NSEvent.mouseLocation) ?? false) || self.store.isInputActive
            if !keepOpen { self.setExpanded(false) }
        }
        collapseWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + collapseDelay, execute: item)
    }

    private func cancelScheduledCollapse() {
        collapseWorkItem?.cancel()
        collapseWorkItem = nil
    }

    private func collapse(clearingFocus: Bool) {
        cancelScheduledCollapse()
        if clearingFocus { window?.makeFirstResponder(nil) }
        // A deliberate toggle must not immediately reopen under a stationary cursor.
        waitForPointerExit = barFrame.contains(NSEvent.mouseLocation)
        setExpanded(false)
    }

    private func setExpanded(_ expanded: Bool) {
        guard !expanded || store.hasBarContent || !store.buddies.isEmpty else { return }
        cancelScheduledCollapse()
        hoverStarted = nil
        if !expanded { store.isInputActive = false }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { store.isExpanded = expanded }
        refreshWindow()
    }
}

private extension NotchOverlayWindowController {
    static func resolveScreen() -> NSScreen {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 }
            ?? NSScreen.main ?? NSScreen.screens.first ?? NSScreen()
    }

    static func makeLayout(for screen: NSScreen) -> NotchOverlayLayout {
        let frame = screen.frame
        let top = screen.safeAreaInsets.top
        let left = screen.auxiliaryTopLeftArea
        let right = screen.auxiliaryTopRightArea
        let hasNotch = top > 0 && left != nil && right != nil
        let notchWidth = hasNotch ? max(0, right!.minX - left!.maxX) : 0
        let height: CGFloat = hasNotch ? top : 28
        let size = CGSize(width: notchWidth + 240, height: height)
        return NotchOverlayLayout(
            collapsedSize: size,
            expandedSize: CGSize(width: min(frame.width - 80, 720), height: 480),
            notchExclusionSize: CGSize(width: notchWidth, height: hasNotch ? top : 0),
            activationSize: size,
            topInset: hasNotch ? 0 : max(0, frame.maxY - screen.visibleFrame.maxY) + 4
        )
    }
}

/// Hosting view reports zero safe-area insets so the menu-bar band stays drawable.
private final class NoSafeAreaHostingView<Content: View>: NSHostingView<Content> {
    override var safeAreaInsets: NSEdgeInsets { NSEdgeInsets() }
}

private final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// AppKit otherwise clamps the panel below the menu bar, outside the hover zone.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
