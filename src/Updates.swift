#if !FLIP_TEST
import AppKit
import Sparkle

final class FlipUpdates: NSObject, NSMenuDelegate {
    private let controller = SPUStandardUpdaterController(startingUpdater:false,
        updaterDelegate:nil, userDriverDelegate:nil)
    private let automatic = NSMenuItem(title:"",action:#selector(toggleAutomatic),keyEquivalent:"")
    private let checks = NSMenuItem(title:"",action:#selector(toggleChecks),keyEquivalent:"")
    private var updater: SPUUpdater { controller.updater }

    func attach(to parent:NSMenuItem) {
        let menu = NSMenu()
        menu.delegate = self
        let now = menu.addItem(withTitle:"Проверить обновления…",
                               action:#selector(SPUStandardUpdaterController.checkForUpdates(_:)),keyEquivalent:"")
        now.target = controller
        menu.addItem(.separator())
        for entry in [checks,automatic] {
            entry.target = self
            menu.addItem(entry)
        }
        parent.submenu = menu
        refresh()
    }

    func start() { controller.startUpdater() }
    func menuNeedsUpdate(_ menu:NSMenu) { refresh() }

    private func refresh() {
        checks.title = "Проверять раз в сутки"
        checks.state = updater.automaticallyChecksForUpdates ? .on : .off
        automatic.title = "Устанавливать автоматически"
        automatic.state = updater.automaticallyChecksForUpdates && updater.automaticallyDownloadsUpdates ? .on : .off
    }

    @objc private func toggleChecks() {
        let enable = !updater.automaticallyChecksForUpdates
        updater.automaticallyDownloadsUpdates = false
        updater.automaticallyChecksForUpdates = enable
        refresh()
    }

    @objc private func toggleAutomatic() {
        let enable = !(updater.automaticallyChecksForUpdates && updater.automaticallyDownloadsUpdates)
        updater.automaticallyDownloadsUpdates = enable
        if enable { updater.automaticallyChecksForUpdates = true }
        refresh()
    }
}
#endif
