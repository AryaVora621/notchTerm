import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlayController: NotchOverlayWindowController?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let controller = NotchOverlayWindowController()
        overlayController = controller
        controller.showWindow(nil)

        configureStatusItem()
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "nT"

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Show notchTerm", action: #selector(showNotch), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q"))

        item.menu = menu
        statusItem = item
    }

    @objc private func showNotch() {
        overlayController?.showWindow(nil)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
