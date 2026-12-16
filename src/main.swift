import AppKit
import Carbon
import JavaScriptCore

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
}
func selection(_ element: AXUIElement) -> CFRange? {
    guard let val = attribute(element, "AXSelectedTextRange"), CFGetTypeID(val) == AXValueGetTypeID() else { return nil }
    var r = CFRange()
    guard AXValueGetValue(val as! AXValue, .cfRange, &r) else { return nil }
    return r
}
func rangeValue(_ range: CFRange) -> AXValue {
    var r = range
    return AXValueCreate(.cfRange, &r)!
}
func slice(_ e: AXUIElement, _ range: CFRange) -> String? {
    var value: CFTypeRef?
    guard AXUIElementCopyParameterizedAttributeValue(e,"AXStringForRange" as CFString,rangeValue(range),&value) == .success else {return nil}
    return value as? String
}
func writable(_ e: AXUIElement, _ name: String) -> Bool {
    var flag = DarwinBoolean(false)
    return AXUIElementIsAttributeSettable(e,name as CFString,&flag) == .success && flag.boolValue
}
func layoutID(_ source: TISInputSource) -> String {
    guard let raw = TISGetInputSourceProperty(source,kTISPropertyInputSourceID) else {return ""}
    return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
}
func currentLayout() -> String {
    guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else {return ""}
    return layoutID(source)
}
func findLayout(_ id: String) -> TISInputSource? {
    let list = TISCreateInputSourceList(nil,false).takeRetainedValue() as NSArray
    return (list as? [TISInputSource])?.first {layoutID($0) == id}
}
func focused(_ pid: pid_t) -> AXUIElement? {
    guard !IsSecureEventInputEnabled(), NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {return nil}
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app,0.12)
    guard let item = attribute(app,"AXFocusedUIElement"), CFGetTypeID(item) == AXUIElementGetTypeID() else {return nil}
    let element = item as! AXUIElement
    AXUIElementSetMessagingTimeout(element,0.12)
    let role = attribute(element,"AXRole") as? String
    guard role == "AXTextArea" || role == "AXTextField",
        (attribute(element,"AXProtectedContent") as? Bool) != true,
        (attribute(element,"AXSubrole") as? String ?? "").lowercased().contains("secure") == false,
        writable(element,"AXSelectedText"), writable(element,"AXSelectedTextRange") else {return nil}
    return element
}
func tailWord(_ text: String, truncated: Bool) -> String? {
    guard text.last == " " else {return nil}
    let body = text.dropLast()
    let word = body.suffix(from: body.lastIndex(where: { $0.isWhitespace }).map {body.index(after:$0)} ?? body.startIndex)
    guard !(truncated && word.count == body.count), !word.isEmpty else {return nil}
    return String(word)
}
final class FlipApp: NSObject, NSApplicationDelegate {
    let detector = Detector(source:try! String(contentsOf:Bundle.main.url(forResource:"Flip",withExtension:"js")!,encoding:.utf8))
    var item: NSStatusItem!
    var monitor: Any?
    var pending: DispatchWorkItem?
    let toggle = NSMenuItem(title:"Автоисправление",action:#selector(change),keyEquivalent:"")
    private var notice: String?
    let excluded = ["terminal","iterm","warp","xcode","code","jetbrains","1password","bitwarden","keepass","dashlane","passwords","keychain","alacritty","ghostty","wezterm","sublime","lastpass","protonpass","remoteDesktop".lowercased()]
    private var window: NSWindow!
    private let control = NSSwitch()
    private var status: NSTextField!
    private func render() {
        let active = monitor != nil
        control.state = active ? .on : .off
        toggle.title = active ? "Выключить автоисправление" : "Включить автоисправление"
        toggle.image = menuSymbol(active ? "switch.2" : "wand.and.stars")
        status.stringValue = notice ?? (active
            ? "Включено. После пробела Flip проверяет последнее слово и при замене переключает раскладку."
            : "После пробела Flip проверяет последнее слово и при замене переключает раскладку.")
        drawIcon()
        item.button?.toolTip = active ? "Flip · включено" : "Flip · выключено"
    }
    private func makePanel() {
        window = NSWindow(contentRect: NSRect(x:0,y:0,width:440,height:270), styleMask:[.titled,.closable,.miniaturizable], backing:.buffered,defer:false)
        window.title = "Flip  ·  1.2 β"
        window.isReleasedWhenClosed = false
        let view = window.contentView!
        func label(_ text:String, _ y:CGFloat, heading:Bool = false) -> NSTextField {
            let field = NSTextField(wrappingLabelWithString:text)
            field.frame = NSRect(x:22,y:y,width:396,height:heading ? 24 : 42)
            field.font = .systemFont(ofSize:heading ? 16 : 13,weight:heading ? .semibold : .regular)
            if !heading { field.textColor = .secondaryLabelColor }
            view.addSubview(field)
            return field
        }
        let title = label("Автоисправление",224,heading:true)
        title.frame.size.width = 300
        control.sizeToFit()
        control.setFrameOrigin(NSPoint(x:416-control.frame.width,y:236-control.frame.height/2))
        control.target = self
        control.action = #selector(change)
        control.setAccessibilityLabel("Автоисправление")
        view.addSubview(control)
        status = label("",177)
        let line = NSBox(frame:NSRect(x:24,y:165,width:392,height:1))
        line.boxType = .separator
        view.addSubview(line)
        let manualTitle = label("Исправление вручную",122,heading:true)
        manualTitle.frame.size.width = 265
        let shortcut = label("⌃⌥⌘L",122,heading:true)
        shortcut.frame.origin.x = 302
        shortcut.frame.size.width = 116
        shortcut.alignment = .right
        _ = label("Выдели текст и нажми сочетание клавиш.\nНапример, «Ghbdtn!» превратится в «Привет!».",75)
        let close = NSButton(title:"Готово",target:window,action:#selector(NSWindow.performClose(_:)))
        close.frame = NSRect(x:318,y:16,width:98,height:34)
        close.keyEquivalent = "\r"
        view.addSubview(close)
        let helpButton = NSButton(title:"Как работает Flip",target:self,action:#selector(help))
        helpButton.bezelStyle = .accessoryBarAction
        helpButton.isBordered = false
        helpButton.contentTintColor = .controlAccentColor
        helpButton.alignment = .left
        helpButton.frame = NSRect(x:24,y:19,width:174,height:28)
        view.addSubview(helpButton)
        window.center()
        render()
    }
    @objc func showPanel() {
        guard window != nil else { return }
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }
    func applicationDidFinishLaunching(_ n: Notification) {
        UserDefaults.standard.register(defaults: ["NSStatusItem Preferred Position FlipToggle": 213])
        item = NSStatusBar.system.statusItem(withLength:16)
        item.autosaveName = "FlipToggle"
        item.isVisible = true
        item.button?.imageScaling = .scaleProportionallyDown
        item.menu = makeMenu()
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        makePanel()
        if CommandLine.arguments.contains("--check-menu") {
            DispatchQueue.main.asyncAfter(deadline:.now()+1.0) { [weak self] in
                guard let self, let w = self.item.button?.window else {return}
                let entries = self.item.menu!.items.filter { !$0.isSeparatorItem }
                let visual = entries.map { "\($0.title) icon=\($0.image != nil) key=\($0.keyEquivalent)" }.joined(separator:"\n")
                FileHandle.standardOutput.write(Data((visual+"\n").utf8))
                let details = "Flip: \(w.frame), visible=\(w.occlusionState.contains(.visible)), commands=\(entries.count)\n"
                FileHandle.standardOutput.write(Data(details.utf8))
            }
        }
    }
    @objc func help(){
        let a = NSAlert()
        a.messageText = "Flip 1.2 β"
        a.informativeText = "После пробела Flip проверяет последнее слово в конце поля и переключает раскладку при уверенной замене. Проверка работает в совместимых текстовых полях macOS. Нужен доступ «Универсальный доступ». При выключении наблюдение за клавишами прекращается. История не сохраняется. Вручную — выдели текст и нажми ⌃⌥⌘L. Автоисправление можно оставить выключенным."
        NSApp.activate(ignoringOtherApps:true)
        a.runModal()
    }
    @objc func change(){
        defer { render() }
        if let m = monitor {
            NSEvent.removeMonitor(m)
            monitor = nil
            pending?.cancel()
            notice = nil
            return
        }
        guard AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) else {
            notice = "Разреши Flip «Универсальный доступ» в настройках macOS и включи автоисправление снова."
            showPanel()
            return
        }
        monitor = NSEvent.addGlobalMonitorForEvents(matching:[.keyDown,.leftMouseDown,.rightMouseDown]) { [weak self] event in
            self?.onEvent(event)
        }
        guard monitor != nil else {notice = "Нет доступа к событиям клавиатуры."; showPanel(); return}
        notice = nil
    }
    func onEvent(_ e: NSEvent) {
        pending?.cancel()
        guard e.type == .keyDown, e.keyCode == 49, !e.isARepeat,
              e.modifierFlags.intersection([.command,.option,.control,.shift]).isEmpty,
              !IsSecureEventInputEnabled(),
              let app = NSWorkspace.shared.frontmostApplication,
              let id = app.bundleIdentifier?.lowercased(),
              !excluded.contains(where:{id.contains($0)}) else {return}
        let pid = app.processIdentifier
        let layout = currentLayout()
        let stamp = e.timestamp
        let job = DispatchWorkItem { [weak self] in self?.check(pid,layout,stamp) }
        pending = job
        DispatchQueue.main.asyncAfter(deadline:.now()+0.065,execute:job)
    }
    func check(_ pid: pid_t, _ layout: String, _ stamp: TimeInterval) {
        func stillIdle() -> Bool {
            let age = ProcessInfo.processInfo.systemUptime - stamp
            let last = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType:.keyDown)
            let click = min(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType:.leftMouseDown),
                            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType:.rightMouseDown))
            return age >= 0 && age < 0.6 && last + 0.01 >= age && click >= age
        }
        guard monitor != nil, stillIdle(), AXIsProcessTrusted() else { return }
        correctLastWord(pid, layout, idle: stillIdle, current: currentLayout) { target in
            _ = TISSelectInputSource(target)
        }
    }

    // Recheck the field, caret and input source after spell checking.
    func correctLastWord(_ pid: pid_t, _ layout: String, idle: () -> Bool,
                         current: () -> String, switchTo: (TISInputSource) -> Void) {
        let abc = "com.apple.keylayout.ABC", ru = "com.apple.keylayout.Russian", win = "com.apple.keylayout.RussianWin"
        guard idle(), [abc,ru,win].contains(layout), let e = focused(pid),
              let pos = selection(e), pos.length == 0, pos.location >= 5,
              attribute(e,"AXNumberOfCharacters") as? Int == pos.location else {return}
        let n = min(pos.location,44)
        let tail = CFRange(location:pos.location-n,length:n)
        guard let text = slice(e,tail), text.utf16.count == n, let word = tailWord(text,truncated:pos.location>n),
              (word.first?.isASCII == true) == (layout == abc),
              let target = layout == abc ? (findLayout(ru) ?? findLayout(win)) : findLayout(abc),
              let result = detector.correction(word,pc:layout == win || layoutID(target) == win),
              current() == layout, let active = focused(pid),CFEqual(active,e),
              selection(e)?.location == pos.location, selection(e)?.length == 0,
              slice(e,tail) == text, attribute(e,"AXNumberOfCharacters") as? Int == pos.location else {return}
        let r = CFRange(location:pos.location-word.utf16.count-1,length:word.utf16.count+1)
        guard idle(), AXUIElementSetAttributeValue(e,"AXSelectedTextRange" as CFString,rangeValue(r)) == .success else {return}
        guard let selected = selection(e), selected.location == r.location, selected.length == r.length else {return}
        guard idle(), current() == layout, let finalFocus = focused(pid), CFEqual(e,finalFocus),
              attribute(e,"AXSelectedText") as? String == word+" ", idle(),
              AXUIElementSetAttributeValue(e,"AXSelectedText" as CFString,(result+" ") as CFString) == .success else {
            // Only undo the selection Flip made if it still belongs to this edit.
            if let range = selection(e), range.location == r.location, range.length == r.length,
               attribute(e,"AXSelectedText") as? String == word+" " {
                _ = AXUIElementSetAttributeValue(e,"AXSelectedTextRange" as CFString,rangeValue(pos))
            }
            return
        }
        if slice(e,r) == result+" ", let endFocus = focused(pid), CFEqual(endFocus,e), current() == layout, idle() {
            switchTo(target)
        }
    }
}

if CommandLine.arguments.contains("--self-test") {
    let source = try! String(contentsOf: Bundle.main.url(forResource:"Flip",withExtension:"js")!,encoding:.utf8)
    let detector = Detector(source:source)
    for (input,expected) in [("Ghbdtn","Привет"),("Руддщ","Hello"),("ctujlyz","сегодня"),("ghbdtn","привет")] {
        precondition(detector.correction(input,pc:false) == expected)
    }
    for input in ["Hello","Привет","GitHub","github.com","12:30","hello@abc.com","RU","ghbdtn123","Приветик","Slack","GHBDTN"] {
        precondition(detector.correction(input,pc:false) == nil)
    }
    precondition(tailWord("hello Ghbdtn ",truncated:false) == "Ghbdtn")
    precondition(tailWord("Ghbdtn",truncated:false) == nil)
    precondition(tailWord("Ghbdtn  ",truncated:false) == nil)
    precondition(tailWord("Ghbdtn ",truncated:true) == nil)
    precondition(findLayout("com.apple.keylayout.ABC") != nil)
    precondition(findLayout("com.apple.keylayout.Russian") != nil || findLayout("com.apple.keylayout.RussianWin") != nil)
    print("21 checks passed")
    exit(0)
}
#if FLIP_TEST
runIntegration()
#else
let app = NSApplication.shared
let delegate = FlipApp()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()

#endif
