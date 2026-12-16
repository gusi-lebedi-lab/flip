import AppKit
import Sparkle

// Disposable test host. It neither requests accessibility nor processes input.
final class TestHost: NSObject, NSApplicationDelegate, SPUUpdaterDelegate {
    lazy var controller = SPUStandardUpdaterController(startingUpdater:false,updaterDelegate:self,userDriverDelegate:nil)
    func applicationDidFinishLaunching(_ notification: Notification) {
        let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as! String
        print("started",version)
        if version == "1401" {exit(0)}
        controller.startUpdater()
        controller.updater.checkForUpdatesInBackground()
        DispatchQueue.main.asyncAfter(deadline:.now()+35){exit(3)}
    }
    func updater(_ updater:SPUUpdater,didFindValidUpdate item:SUAppcastItem) { print("found",item.versionString) }
    func updater(_ updater:SPUUpdater,didDownloadUpdate item:SUAppcastItem) {print("downloaded")}
    func updater(_ updater:SPUUpdater,didAbortWithError error:Error) {
        print("aborted",error as NSError)
        exit(2)
    }
    func updater(_ updater:SPUUpdater,willInstallUpdateOnQuit item:SUAppcastItem,
                 immediateInstallationBlock handler:@escaping ()->Void) -> Bool {
        print("ready on quit")
        DispatchQueue.main.asyncAfter(deadline:.now()+0.3) {NSApp.terminate(nil)}
        return false
    }
}
let app = NSApplication.shared
let delegate = TestHost()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
