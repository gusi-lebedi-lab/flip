import AppKit
import JavaScriptCore
extension FlipApp {
    func manual(_ text:String) -> String {
        let pc = currentLayout() == "com.apple.keylayout.RussianWin" || findLayout("com.apple.keylayout.Russian") == nil && findLayout("com.apple.keylayout.RussianWin") != nil
        guard let context = JSContext(), let src = Bundle.main.url(forResource:"Flip",withExtension:"js"),
              let js = try? String(contentsOf:src,encoding:.utf8) else {return text}
        context.evaluateScript(js)
        guard let value = context.objectForKeyedSubscript("flip")?.call(withArguments:[text,pc]), value.isString else {return text}
        return value.toString() ?? text
    }
    @objc func flipSelection(_ board:NSPasteboard, userData:String?, error:AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let before = board.string(forType:.string) else {return}
        let result = manual(before)
        board.clearContents()
        board.setString(result,forType:.string)
    }
    @objc func manualClick() {
        guard AXIsProcessTrusted(), let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
            let e = focused(pid), let initial = selection(e), initial.length > 0,
            let value = attribute(e,"AXSelectedText") as? String, !value.isEmpty else {
            manualHelp(); return
        }
        let result = manual(value)
        guard result != value else { return }
        guard let active = focused(pid), CFEqual(e,active),
            let now = selection(e), now.location == initial.location, now.length == initial.length,
            attribute(e,"AXSelectedText") as? String == value,
            AXUIElementSetAttributeValue(e,"AXSelectedText" as CFString,result as CFString) == .success else {manualHelp();return}
    }
    func manualHelp() {
        let a = NSAlert()
        a.messageText = "Как исправить выделение"
        a.informativeText = "Выдели текст в редакторе и нажми ⌃⌥⌘L. Сочетание работает через службы macOS без дополнительных разрешений. Для замены из верхней панели нужен «Универсальный доступ» и редактируемое поле с поддержкой замены."
        NSApp.activate(ignoringOtherApps:true)
        a.runModal()
    }
    func drawIcon() {
        let name = monitor == nil ? "arrow.left.arrow.right" : "arrow.left.arrow.right.circle.fill"
        let image = NSImage(systemSymbolName:name,accessibilityDescription:"Flip")?.copy() as? NSImage
        image?.size = NSSize(width:16,height:16)
        image?.isTemplate = true
        item.button?.image = image
        item.button?.setAccessibilityLabel("Flip")
    }
    func menuSymbol(_ name:String) -> NSImage? {
        NSImage(systemSymbolName:name,accessibilityDescription:nil)?
            .withSymbolConfiguration(.init(pointSize:13,weight:.regular))
    }
    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.showsStateColumn = false
        func row(_ title:String,_ symbol:String,_ action:Selector,_ key:String = "") -> NSMenuItem {
            let entry = menu.addItem(withTitle:title,action:action,keyEquivalent:key)
            entry.image = menuSymbol(symbol)
            entry.target = self
            return entry
        }
        toggle.target = self
        menu.addItem(toggle)
        undoItem = row("Отменить автозамену","arrow.uturn.backward",#selector(undoWord))
        undoItem?.isHidden = true
        let command = row("Исправить выделение","text.cursor",#selector(manualClick),"l")
        command.keyEquivalentModifierMask = [.control,.option,.command]
        menu.addItem(.separator())
        _ = row("Открыть Flip","macwindow",#selector(showPanel))
        #if !FLIP_TEST
        updates.attach(to:row("Обновления","arrow.triangle.2.circlepath",#selector(showPanel)))
        #endif
        _ = row("Как работает Flip","questionmark.circle",#selector(help))
        menu.addItem(.separator())
        let quit = row("Завершить Flip","power",#selector(NSApplication.terminate(_:)),"q")
        quit.target = NSApp
        return menu
    }
}
