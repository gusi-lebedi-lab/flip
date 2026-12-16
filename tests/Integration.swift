import AppKit
import Carbon

// This test uses an isolated AppKit editor owned by the test process.
// It never monitors the keyboard or changes the system input source.
func runIntegration() -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let flip = FlipApp()
    let w = NSWindow(contentRect:NSRect(x:-5000,y:-5000,width:400,height:120),
                     styleMask:[.titled],backing:.buffered,defer:false)
    let view = NSTextView(frame:w.contentView!.bounds)
    w.contentView = view
    view.isRichText = false
    app.activate(ignoringOtherApps:true)
    w.makeKeyAndOrderFront(nil)
    w.makeFirstResponder(view)
    DispatchQueue.main.asyncAfter(deadline:.now()+0.5) {
        let abc = "com.apple.keylayout.ABC"
        let ru = "com.apple.keylayout.Russian"
        let win = "com.apple.keylayout.RussianWin"
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid(),
              findLayout(abc) != nil, findLayout(ru) != nil || findLayout(win) != nil else {
            print("Test needs focus and enabled ABC + Russian layouts")
            exit(2)
        }
        let target = findLayout(ru) != nil ? ru : win
        var count = 0
        func check(_ input:String, _ expected:String, _ layout:String, _ next:String? = nil,
                   early:Bool = false, range:NSRange? = nil, cancelAt:Int = 0, changed:Bool = false) {
            view.string = input
            let cursor = range ?? NSRange(location:input.utf16.count,length:0)
            view.setSelectedRange(cursor)
            var switched:String?
            var checks = 0
            flip.correctLastWord(getpid(),layout,early:early,idle:{
                checks += 1
                return checks != cancelAt
            },current:{ changed ? "other" : layout },switchTo:{switched = layoutID($0)})
            count += 1
            if view.string != expected || switched != next || view.selectedRange() != cursor {
                print("Failure",count,view.string,switched ?? "none",view.selectedRange(),checks)
                exit(1)
            }
        }
        for id in ["com.openai.codex","ru.keepcoder.Telegram","com.apple.systempreferences","com.apple.TextEdit","com.google.Chrome"] {
            precondition(!flip.excludes(id))
        }
        for id in ["com.microsoft.VSCode","com.apple.dt.Xcode","com.apple.Terminal","com.1password.1password"] {
            precondition(flip.excludes(id))
        }
        check("ghb","при",abc,target,early:true)
        check("Ghbd","Прив",abc,target,early:true)
        check("руд","руд",target,early:true)
        check("рудд","hell",target,abc,early:true)
        check("Привет ghb","Привет при",abc,target,early:true)
        check("Привет ghbd","Привет прив",abc,target,early:true)
        check("ghbxx","ghbxx",abc,early:true)
        check("ghbdtn","ghbdtn",abc,early:true)
        check("ghb","ghb",abc,early:true,cancelAt:2)
        check("ghbd","ghbd",abc,early:true,changed:true)
        check("ghbd","ghbd",abc,early:true,range:NSRange(location:3,length:0))
        for input in ["gh","GHBD","hel","hell","app","git","http","test","1234","a@ghb","y-ghb","foo_ghb"] {
            check(input,input,abc,early:true)
        }
        for input in ["при","прив","как","тест","мир","что"] {
            check(input,input,target,early:true)
        }
        check("hf,jnftn ", "работает ", abc, target)
        check("hello,world ", "hello,world ", abc)
        check("fdnjvfnbxtcrjt ", "автоматическое ", abc, target)
        check("Ghbdtn ", "Привет ", abc, target)
        check("Руддщ ", "Hello ", target, abc)
        check("руддщ ", "hello ", target, abc)
        check("ghbdtn ", "привет ", abc, target)
        check("ghbdtn\u{00a0}", "привет\u{00a0}", abc, target)
        check("руддщ\u{00a0}", "hello\u{00a0}", target, abc)
        check("ghbdtn\n", "ghbdtn\n", abc)
        check("ghbdtn\t", "ghbdtn\t", abc)
        check("😊 Ghbdtn ", "😊 Привет ", abc, target)
        check("Ghbdtn ","Ghbdtn ", abc, cancelAt:1)
        check("Ghbdtn ","Ghbdtn ", abc, cancelAt:2)
        check("Ghbdtn ","Ghbdtn ", abc, cancelAt:3)
        check("Ghbdtn ","Ghbdtn ", abc, cancelAt:4)
        check("Ghbdtn ","Ghbdtn ", abc, changed:true)
        let prefix = String(repeating:"длинная строка ",count:10)
        check(prefix+"Ghbdtn ",prefix+"Привет ",abc,target)
        check("проверка\nРуддщ ","проверка\nHello ",target,abc)
        check("Ghbdtn ","Ghbdtn ", abc, range:NSRange(location:0,length:7))
        check("Ghbdtn abc","Ghbdtn abc", abc, range:NSRange(location:7,length:0))
        check("Ghbdtn ","Ghbdtn ", target)
        check("Ghbdtn ","Ghbdtn ", "unknown")
        for s in ["hello ", "Привет ", "GHBDTN ", "Ghbdtn  ", "Ghbdtn", "Ghbdtn! ", "ghbdtn@abc.com ", "12:30 ", "GitHub ", "rfr "] {
            check(s,s,abc)
        }
        view.string = "Ghbdtn Ghbdtn "
        view.setSelectedRange(NSRange(location:14,length:0))
        var phase = 0
        flip.correctLastWord(getpid(),abc,idle:{
            phase += 1
            if phase == 3 { view.setSelectedRange(NSRange(location:0,length:7)); return false }
            return true
        },current:{abc},switchTo:{_ in fatalError("Unexpected switch")})
        precondition(phase == 3 && view.selectedRange().location == 0 && view.string == "Ghbdtn Ghbdtn ")
        count += 1
        view.string = "hello ghbdtn "
        view.setSelectedRange(NSRange(location:6,length:7))
        let field = focused(getpid())!
        let span = CFRange(location:6,length:7)
        precondition(matchesSelection(field,span,"ghbdtn "))
        precondition(!matchesSelection(field,span,"ghbdty "))
        precondition(readRange(field,CFRange(location:0,length:45)) == nil)
        view.setSelectedRange(NSRange(location:0,length:0))
        precondition(!matchesSelection(field,span,"ghbdtn "))
        count += 4
        let secret = NSSecureTextField(frame:view.bounds)
        w.contentView = secret
        w.makeFirstResponder(secret)
        secret.stringValue = "Ghbdtn "
        guard focused(getpid()) == nil else {print("Secure field not excluded");exit(1)}
        print(count,"editor checks and secure field passed")
        exit(0)
    }
    app.run()
    exit(1)
}
