import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlayController: NotchOverlayWindowController?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if CommandLine.arguments.contains("--render-snapshots") {
            do {
                let args = CommandLine.arguments
                let index = args.firstIndex(of: "--snapshot-directory")
                let directory = index.flatMap { $0 + 1 < args.count ? URL(fileURLWithPath: args[$0 + 1]) : nil }
                    ?? FileManager.default.temporaryDirectory.appendingPathComponent("notch-shots")
                try NotchSnapshots.render(to: directory)
                print("Snapshots: \(directory.path)")
            } catch {
                fputs("Snapshot rendering failed: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
            NSApp.terminate(nil)
            return
        }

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
        let terminals = NSMenuItem(title: "Show Terminal Sessions", action: #selector(toggleTerminals(_:)), keyEquivalent: "")
        terminals.state = UserDefaults.standard.bool(forKey: "showTerminalSessions") ? .on : .off
        menu.addItem(terminals)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q"))

        item.menu = menu
        statusItem = item
    }

    @objc private func showNotch() {
        overlayController?.showCrew()
    }

    @objc private func toggleTerminals(_ item: NSMenuItem) {
        let enabled = !UserDefaults.standard.bool(forKey: "showTerminalSessions")
        UserDefaults.standard.set(enabled, forKey: "showTerminalSessions")
        item.state = enabled ? .on : .off
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
