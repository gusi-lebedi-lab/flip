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
    guard role == "AXTextArea" || role == "AXTextField" || role == "AXComboBox",
        (attribute(element,"AXProtectedContent") as? Bool) != true,
        (attribute(element,"AXSubrole") as? String ?? "").lowercased().contains("secure") == false,
        (role != "AXComboBox" || writable(element,"AXSelectedTextRange")) else {return nil}
    return element
}
func tailWord(_ text: String, truncated: Bool, early: Bool = false) -> String? {
    guard early || text.last == " " || text.last == "\u{00a0}" else {return nil}
    let body = text.dropLast(early ? 0 : 1)
    let word = body.suffix(from: body.lastIndex(where: { $0.isWhitespace }).map {body.index(after:$0)} ?? body.startIndex)
    guard !(truncated && word.count == body.count), !word.isEmpty else {return nil}
    return String(word)
}
final class FlipApp: NSObject, NSApplicationDelegate {
    let detector = Detector(source:try! String(contentsOf:Bundle.main.url(forResource:"Flip",withExtension:"js")!,encoding:.utf8))
    #if !FLIP_TEST
    lazy var updates = FlipUpdates()
    #endif
    var item: NSStatusItem!
    private let diagnosticDeadline = CommandLine.arguments.contains("--diagnose") ? Date().addingTimeInterval(900) : Date.distantPast
    private func report(_ message:String) {
        if Date() < diagnosticDeadline { FileHandle.standardOutput.write(Data((message+"\n").utf8)) }
    }
    var monitor: Any?
    var pending: DispatchWorkItem?
    private var shortcut: UndoShortcut?
    var undoItem: NSMenuItem?
    var undo: Correction? {
        didSet {
            shortcut?.update(undo != nil && monitor != nil)
            undoItem?.isHidden = undo == nil
        }
    }
    var skippedWord: (field: AXUIElement, start: Int)?
    var revision = 0

    func clearEditState() {
        invalidatePending()
        undo = nil
        skippedWord = nil
    }
    @objc func changedApp(_ note: Notification) { clearEditState() }
    let toggle = NSMenuItem(title:"Автоисправление",action:#selector(change),keyEquivalent:"")
    private var notice: String?
    private var permissionCheck: Timer?
    private func waitForPermission() {
        permissionCheck?.invalidate()
        let deadline = Date().addingTimeInterval(180)
        permissionCheck = Timer.scheduledTimer(withTimeInterval: 1.5, repeats:true) { [weak self] timer in
            guard let self, self.monitor == nil, Date() < deadline else {
                timer.invalidate()
                return
            }
            if AXIsProcessTrusted() {
                timer.invalidate()
                self.notice = "Доступ получен. Включи автоисправление переключателем выше."
                self.render()
            }
        }
    }
    let excluded = ["terminal","iterm","warp","xcode","vscode","jetbrains","1password","bitwarden","keepass","dashlane","passwords","keychain","alacritty","ghostty","wezterm","sublime","lastpass","protonpass","remoteDesktop".lowercased()]
    func excludes(_ id: String) -> Bool {
        let bundle = id.lowercased()
        return excluded.contains(where: { bundle.contains($0) })
    }
    private var window: NSWindow!
    private let control = NSSwitch()
    private var status: NSTextField!
    private func render() {
        let active = monitor != nil
        control.state = active ? .on : .off
        toggle.title = active ? "Выключить автоисправление" : "Включить автоисправление"
        toggle.image = menuSymbol(active ? "switch.2" : "wand.and.stars")
        status.stringValue = notice ?? (active
            ? "Включено. Для отмены автозамены нажми ⇧⌘Z (Shift + Command + Z) в течение 15 секунд."
            : "Для отмены автозамены нажми ⇧⌘Z (Shift + Command + Z) в течение 15 секунд.")
        drawIcon()
        item.button?.toolTip = active ? "Flip · включено" : "Flip · выключено"
    }
    private func makePanel() {
        window = NSWindow(contentRect: NSRect(x:0,y:0,width:440,height:270), styleMask:[.titled,.closable,.miniaturizable], backing:.buffered,defer:false)
        window.title = "Flip  ·  1.4"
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
        shortcut = UndoShortcut()
        shortcut?.owner = self
        NSWorkspace.shared.notificationCenter.addObserver(self, selector:#selector(changedApp(_:)),
            name:NSWorkspace.didActivateApplicationNotification, object:nil)
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        makePanel()
        #if !FLIP_TEST
        let defaults = UserDefaults.standard
        let build = Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? ""
        let previous = defaults.string(forKey:"FlipLastBuild")
        defaults.set(build,forKey:"FlipLastBuild")
        if previous != nil, previous != build, defaults.bool(forKey:"FlipAutoWasOn") {
            if AXIsProcessTrusted() {
                change()
            } else {
                notice = "После обновления нужно снова разрешить доступ. Включи переключатель, чтобы открыть настройки."
                render()
                showPanel()
            }
        }
        defaults.set(monitor != nil,forKey:"FlipAutoWasOn")
        updates.start()
        #endif
        if CommandLine.arguments.contains("--show-access") {
            if AXIsProcessTrusted() {
                notice = "Доступ получен. Включи автоисправление переключателем выше."
            } else {
                notice = "Нет доступа. Добавь Flip в «Универсальный доступ» и включи режим снова."
                waitForPermission()
            }
            render()
            showPanel()
        }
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
        a.messageText = "Flip 1.4"
        a.informativeText = "Flip проверяет слово в конце поля начиная с третьей буквы и переключает раскладку при уверенной замене. После пробела Flip также проверяет 100 коротких пар. Например, «z yt» превращается в «я не». Проверка работает в совместимых текстовых полях macOS. Нужен доступ «Универсальный доступ». При выключении наблюдение за клавишами прекращается. Нажми ⇧⌘Z или выбери «Отменить автозамену» в меню Flip, чтобы вернуть текст и раскладку. Последняя замена хранится в памяти до 15 секунд. Вручную — выдели текст и нажми ⌃⌥⌘L. Автоисправление можно оставить выключенным."
        NSApp.activate(ignoringOtherApps:true)
        a.runModal()
    }
    @objc func change(){
        permissionCheck?.invalidate()
        defer {
            UserDefaults.standard.set(monitor != nil,forKey:"FlipAutoWasOn")
            render()
        }
        if let m = monitor {
            NSEvent.removeMonitor(m)
            monitor = nil
            clearEditState()
            notice = nil
            return
        }
        guard AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) else {
            notice = "Нет доступа. Разреши Flip «Универсальный доступ» в настройках macOS и включи режим снова."
            waitForPermission()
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
        if e.cgEvent?.getIntegerValueField(.eventSourceUserData) == flipEventTag { return }
        let flags = e.modifierFlags.intersection([.command,.option,.control,.shift])
        if e.type == .keyDown && e.keyCode == 6 && flags == [.command,.shift] {return}
        let last = undo
        invalidatePending()
        // Filter by physical key only. Never accumulate keystrokes or text.
        let newline = e.keyCode == 36 || e.keyCode == 76
        let early = e.keyCode != 49 && !newline
        guard e.type == .keyDown, !e.isARepeat,
              !early || (0...9).contains(e.keyCode) || (11...17).contains(e.keyCode) ||
              (30...35).contains(e.keyCode) || (37...47).contains(e.keyCode) || e.keyCode == 50,
              flags.isEmpty || (newline && flags == [.shift]),
              !IsSecureEventInputEnabled(),
              let app = NSWorkspace.shared.frontmostApplication,
              let id = app.bundleIdentifier?.lowercased(),
              !excludes(id) else { undo = nil; skippedWord = nil; return }
        let pid = app.processIdentifier
        let layout = currentLayout()
        let stamp = e.timestamp
        if newline || last?.pid != pid || last?.replacement.last?.isWhitespace == true { undo = nil }
        schedule(pid,layout,stamp,early,newline:newline)
    }
    func invalidatePending() {
        revision &+= 1
        pending?.cancel()
        pending = nil
    }
    func schedule(_ pid: pid_t, _ layout: String, _ stamp: TimeInterval, _ early: Bool, newline: Bool = false) {
        let generation = revision
        let job = DispatchWorkItem { [weak self] in
            guard let self, self.revision == generation else {return}
            self.pending = nil
            self.check(pid,layout,stamp,early,newline:newline)
        }
        pending = job
        DispatchQueue.main.asyncAfter(deadline:.now() + (early ? 0.030 : 0.065),execute:job)
    }
    func check(_ pid: pid_t, _ layout: String, _ stamp: TimeInterval, _ early: Bool, newline: Bool = false) {
        func stillIdle() -> Bool {
            let age = ProcessInfo.processInfo.systemUptime - stamp
            let last = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType:.keyDown)
            let click = min(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType:.leftMouseDown),
                            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType:.rightMouseDown))
            return age >= 0 && age < 0.6 && last + 0.01 >= age && click >= age
        }
        guard monitor != nil, stillIdle(), AXIsProcessTrusted() else { report("cancelled or permission missing"); return }
        if let edit = undo {
            if follow(edit,pid,layout,restore:false,idle:stillIdle,current:currentLayout,
                      switchTo:{ _ = TISSelectInputSource($0) }) {return}
            undo = nil
        }
        correctLastWord(pid, layout, early:early, newline:newline, idle: stillIdle, current: currentLayout) { target in
            _ = TISSelectInputSource(target)
        }
    }

    // Recheck the field, caret and input source after spell checking.
    func correctLastWord(_ pid: pid_t, _ layout: String, early: Bool = false, newline: Bool = false, idle: () -> Bool,
                         current: () -> String, switchTo: (TISInputSource) -> Void) {
        let abc = "com.apple.keylayout.ABC", ru = "com.apple.keylayout.Russian", win = "com.apple.keylayout.RussianWin"
        guard idle(), [abc,ru,win].contains(layout) else { report("layout or timing"); return }
        guard let e = focused(pid) else { report("no editable focus"); return }
        guard let pos = selection(e), pos.length == 0, pos.location >= (early ? 3 : 4),
              pos.location < Int.max - 44 else { report("caret unavailable or too short"); return }
        func sameEnd() -> Bool {
            guard let count = attribute(e,"AXNumberOfCharacters") as? Int else {
                // In editors without a count only proceed if the next character is absent.
                return (slice(e,CFRange(location:pos.location,length:1)) ?? "").isEmpty
            }
            return count == pos.location
        }
        guard sameEnd() else { report("not at end"); return }
        let n = min(pos.location,early ? 13 : 44)
        let tail = CFRange(location:pos.location-n,length:n)
        guard let text = readRange(e,tail) else { report("range unavailable"); return }
        let lineBreak = newline && text.last == "\n"
        guard !newline || lineBreak else {return}
        let body = String(text.dropLast(lineBreak ? 1 : 0))
        let typing = early || (lineBreak && body.last?.isWhitespace == false)
        guard typing || body.last == " " || body.last == "\u{00a0}" else {return}
        let pc = layout == win || (layout == abc && findLayout(ru) == nil)
        // An early single-word correction could leave the first word in ABC.
        let exact = typing && layout == abc ? ShortPairs.match(body[...],truncated:pos.location>n) : nil
        if early && exact != nil {return}
        let pair = exact ?? detector.shortPhrase(body,truncated:pos.location>n,early:typing,pc:pc)
        guard let word = pair?.0 ?? tailWord(body,truncated:pos.location>n,early:typing) else {return}
        let start = pos.location - word.utf16.count - (typing ? 0 : 1) - (lineBreak ? 1 : 0)
        if let skip = skippedWord {
            let same = CFEqual(e,skip.field) && skip.start == start
            if !same || !early { skippedWord = nil }
            if same { return }
        }
        let mixed = pair != nil && word.last?.isASCII == false
        guard mixed || (pair != nil || word.first?.isASCII == true) == (layout == abc) else {return}
        let destination = mixed && layout != abc ? findLayout(layout) :
            (layout == abc ? (findLayout(ru) ?? findLayout(win)) : findLayout(abc))
        guard let target = destination,
              let result = pair?.1 ?? detector.correction(word,pc:pc,early:typing || word.count == 3)
              else { report("dictionary skipped"); return }
        guard current() == layout, let active = focused(pid),CFEqual(active,e),
              let caret = selection(e), caret.location == pos.location, caret.length == 0,
              readRange(e,tail) == text, sameEnd() else { report("field changed"); return }
        let separator = typing ? "" : String(body.suffix(1))
        let original = word + separator
        let replacement = result + separator
        let r = CFRange(location:start,length:original.utf16.count)
        replace(e,pid,pos,r,original,replacement,layout,target,undoing:false,
                idle:idle,current:current,switchTo:switchTo)
    }

    func replace(_ e: AXUIElement, _ pid: pid_t, _ pos: CFRange, _ r: CFRange,
                 _ original: String, _ replacement: String, _ layout: String, _ target: TISInputSource,
                 undoing: Bool, continuation: Correction? = nil, idle: () -> Bool, current: () -> String, switchTo: (TISInputSource) -> Void) {
        let early = replacement.last?.isWhitespace == false
        let finalEnd = r.location + replacement.utf16.count
        let resultRange = CFRange(location:r.location,length:replacement.utf16.count)
        let generation = revision
        // Never send Return or include a line break in synthetic input.
        let beforeBreak = r.location + r.length + 1 == pos.location
        func restoreLineCaret() {
            guard beforeBreak, let active = focused(pid), CFEqual(active,e),
                  let now = selection(e), now.length == 0, now.location == finalEnd,
                  readRange(e,resultRange) == replacement,
                  readRange(e,CFRange(location:finalEnd,length:1)) == "\n" else {return}
            _ = AXUIElementSetAttributeValue(e,"AXSelectedTextRange" as CFString,rangeValue(pos))
        }
        func verified() -> Bool {
            guard let caret = selection(e), caret.length == 0, caret.location == finalEnd,
                  let value = readRange(e,resultRange) else { return false }
            return sameWord(value,replacement)
        }
        func remember() {
            if beforeBreak {return}
            if undoing {
                if early { self.skippedWord = (e,r.location) }
            } else if let continued = continuation {
                self.armUndo(continued)
            } else {
                self.armUndo(Correction(field:e,pid:pid,start:r.location,original:original,
                                        replacement:replacement,from:layout,to:layoutID(target)))
            }
        }
        guard idle(), AXUIElementSetAttributeValue(e,"AXSelectedTextRange" as CFString,rangeValue(r)) == .success
              else { report("cannot select"); return }
        func unchanged() -> Bool {
            guard let active = focused(pid), CFEqual(e,active) else {return false}
            return matchesSelection(e,r,original)
        }
        func restore() {
            if unchanged() { _ = AXUIElementSetAttributeValue(e,"AXSelectedTextRange" as CFString,rangeValue(pos)) }
        }
        // A remote editor may acknowledge the request before publishing the new
        // range. Never repeat the write and never retry over further input.
        func waitForSelection() -> Bool {
            for attempt in 0...6 {
                if unchanged() { return true }
                guard attempt < 6, idle(), current() == layout,
                      let active = focused(pid), CFEqual(e,active),
                      let now = selection(e),
                      (now.location == pos.location && now.length == 0) ||
                      (now.location == r.location && now.length == r.length)
                      else {break}
                Thread.sleep(forTimeInterval:0.008)
            }
            return false
        }
        guard idle(), current() == layout, waitForSelection(), idle() else {
            if current() != layout { report("source changed") }
            else if let now = selection(e) {
                if now.length == 0 {report("selection ignored")}
                else if now.location != r.location || now.length != r.length {report("range differs")}
                else {report("selection text differs")}
            } else { report("selection missing") }
            restore()
            return
        }
        // Electron may acknowledge an AX write without applying it to the editor.
        let bundle = NSRunningApplication(processIdentifier:pid)?.bundleIdentifier?.lowercased()
        let useInput = bundle == "com.openai.codex" || bundle == "mattermost.desktop"
        if !useInput && writable(e,"AXSelectedText") {
            let status = AXUIElementSetAttributeValue(e,"AXSelectedText" as CFString,replacement as CFString)
            for attempt in 0...5 {
                if verified() {
                    restoreLineCaret()
                    report("replaced")
                    if let endFocus = focused(pid), CFEqual(endFocus,e), current() == layout {remember(); switchTo(target)}
                    return
                }
                guard status == .success, attempt < 5, idle() else { break }
                Thread.sleep(forTimeInterval:0.008)
            }
            guard status != .cannotComplete, status != .success else {
                restore(); report("direct unconfirmed"); return
            }
        }
        guard insertReplacement(replacement,pid:pid,verified:{
                  current() == layout && unchanged() && idle()
              }) else {restore(); report("replacement unconfirmed"); return}
        if beforeBreak {
            for _ in 0..<8 {
                if verified() {restoreLineCaret(); break}
                Thread.sleep(forTimeInterval:0.004)
            }
        }
        // A new keystroke must not cancel the layout change after insertion.
        // Set the source in the same event turn, then verify the replaced span.
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid, current() == layout else {return}
        remember()
        switchTo(target)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.09) { [weak self] in
            guard let self, self.monitor != nil, self.revision == generation,
                  let active = focused(pid), CFEqual(active,e),
                  let value = readRange(e,resultRange), !sameWord(value,replacement),
                  matchesSelection(e,r,original) else {return}
            self.clearEditState()
            restore()
            if currentLayout() == layoutID(target), let prior = findLayout(layout) {
                _ = TISSelectInputSource(prior)
            }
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
