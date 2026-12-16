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
                   early:Bool = false, newline:Bool = false, range:NSRange? = nil, cancelAt:Int = 0, changed:Bool = false) {
            view.string = input
            let cursor = range ?? NSRange(location:input.utf16.count,length:0)
            view.setSelectedRange(cursor)
            var switched:String?
            var checks = 0
            flip.correctLastWord(getpid(),layout,early:early,newline:newline,idle:{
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
        for (input,expected) in [("ghbdtn","привет"),("ye xnj","ну что"),("rfr ltkf","как дела"),("z [jxe","я хочу"),("ye что","ну что")] {
            check(input,expected,abc,target,early:true)
            check(input+" ",expected+" ",abc,target)
            check(input+"\n",expected+"\n",abc,target,newline:true)
            check("текст\n"+input+"\n","текст\n"+expected+"\n",abc,target,newline:true)
            check(input,input,abc,newline:true)
        }
        check("ye что","ну что",target,target,early:true)
        check("z [jx","я хоч",abc,target,early:true)
        check("rfr ","как ",abc,target)
        check("ye ","ye ",abc)
        check("z ","z ",abc)
        check("ye olde ","ye olde ",abc)
        check("test [abc] ","test [abc] ",abc)
        check("rfr\nltkf ","rfr\nдела ",abc,target)
        check("ghbdtn \n","привет \n",abc,target,newline:true)
        check("ghbdtn\n","ghbdtn\n",abc,newline:true,cancelAt:2)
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
        for s in ["hello ", "Привет ", "GHBDTN ", "Ghbdtn  ", "Ghbdtn", "Ghbdtn! ", "ghbdtn@abc.com ", "12:30 ", "GitHub "] {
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
        func roundTrip(_ before:String, _ after:String, _ source:String, _ dest:String, early:Bool) {
            flip.clearEditState()
            check(before,after,source,dest,early:early)
            guard let edit = flip.undo else { fatalError("Missing undo") }
            flip.undo = nil
            var switched:String?
            _ = flip.follow(edit,getpid(),dest,restore:true,idle:{true},current:{dest},switchTo:{switched = layoutID($0)})
            precondition(view.string == before && switched == source && flip.undo == nil)
            precondition(view.selectedRange() == NSRange(location:before.utf16.count,length:0))
            count += 1
        }
        precondition(ShortPairs.entries.count == 100)
        for (keys, phrase) in ShortPairs.entries.sorted(by:{$0.key < $1.key}) {
            roundTrip(keys+" ",phrase+" ",abc,target,early:false)
            check("тест "+keys,"тест "+keys,abc,early:true)
            check("тест "+keys+"\n","тест "+phrase+"\n",abc,target,newline:true)
            precondition(flip.detector.shortPhrase(keys+" ",truncated:false,early:false,pc:true)?.1 == phrase)
        }
        check("Z yt ","Я не ",abc,target)
        check("z\u{00a0}yt\u{00a0}","я\u{00a0}не\u{00a0}",abc,target)
        roundTrip("’nj yt ","это не ",abc,target,early:false)
        for sample in ["Z YT ","z  yt ","z\nyt ","z\tyt ","az yt ","z yt! ","z yt.com ","z yt/ ","z ","yt ","as is ","vs yt "] {
            check(sample,sample,abc)
        }
        check("z yt ","z yt ",target)
        check("z yt ","z yt ",abc,cancelAt:2)
        check("z yt ","z yt ",abc,changed:true)
        check("z yt x","z yt x",abc,range:NSRange(location:5,length:0))
        precondition(ShortPairs.match("z yt"[...],truncated:true) == nil)
        roundTrip("jq f ","ой а ",abc,target,early:false)
        check("Jq f ","Ой а ",abc,target)
        check("тест jq f ","тест ой а ",abc,target)
        check("jq f\u{00a0}","ой а\u{00a0}",abc,target)
        for sample in ["jq ", "f ", "jq -r ", "xjq f ", "jq\nf ", "jq  f ", "JQ f ", "go a ", "do it ", "we are "] {
            check(sample,sample,abc)
        }
        flip.clearEditState()
        check("jq f ","ой а ",abc,target)
        let pair = flip.undo!
        flip.undo = nil
        precondition(flip.follow(pair,getpid(),target,restore:true,idle:{true},current:{target},switchTo:{_ in}))
        precondition(view.string == "jq f ")
        roundTrip("ghb","при",abc,target,early:true)
        check("ghbd","ghbd",abc,early:true)
        check("ghbdtn ","ghbdtn ",abc)
        check("ghbdtn ","привет ",abc,target)
        roundTrip("🙂 Ghbd","🙂 Прив",abc,target,early:true)
        roundTrip("рудд","hell",target,abc,early:true)
        roundTrip("ghbdtn ","привет ",abc,target,early:false)
        roundTrip("руддщ\u{00a0}","hello\u{00a0}",target,abc,early:false)
        func continued(_ input:String, _ expected:String, reverse:Bool = false, restore:Bool = false,
                       stale:Bool = false, interrupted:Bool = false) {
            flip.clearEditState()
            let source = reverse ? target : abc
            let dest = reverse ? abc : target
            check(reverse ? "рудд" : "ghb",reverse ? "hell" : "при",source,dest,early:true)
            let edit = flip.undo!
            view.string = input
            view.setSelectedRange(NSRange(location:input.utf16.count,length:0))
            let layout = stale ? source : dest
            var selected:String?
            _ = flip.follow(edit,getpid(),layout,restore:restore,idle:{!interrupted},current:{layout},
                            switchTo:{selected = layoutID($0)})
            precondition(view.string == expected && view.selectedRange().location == expected.utf16.count)
            if input != expected {precondition(selected == (restore ? source : dest))}
            count += 1
        }
        for suffix in ["dtn","dеn","веn","вtn","dtт","вtт","dет","вет"] {
            continued("при"+suffix,"привет")
            continued("при"+suffix+" ","привет ",stale:true)
            continued("при"+suffix,"ghbdtn",restore:true)
        }
        continued("hellщ","hello",reverse:true)
        continued("hello ","руддщ ",reverse:true,restore:true)
        continued("приdtn","приdtn",interrupted:true)
        for text in ["при мир","при hello","другdtn","при@abc","при12","при🙂","приdtn ещё","приdtn!"] {
            continued(text,text)
        }
        flip.clearEditState()
        for scenario in 0..<8 {
            flip.clearEditState()
            check("ghb","при",abc,target,early:true)
            var edit = flip.undo!
            flip.undo = nil
            switch scenario {
            case 0: edit.deadline = 0
            case 1: view.string = "на"
            case 2: view.setSelectedRange(NSRange(location:1,length:0))
            case 3: view.setSelectedRange(NSRange(location:0,length:2))
            case 4: view.deleteBackward(nil)
            default: break
            }
            let prior = view.string
            _ = flip.follow(edit,scenario == 5 ? -1 : getpid(),target,restore:true,
                idle:{scenario != 6},current:{scenario == 7 ? abc : target},
                switchTo:{_ in fatalError("Unsafe undo")})
            precondition(view.string == prior)
            count += 1
        }
        flip.clearEditState()
        // Backspace belongs to the editor, including immediately after a correction.
        for early in [true,false] {
            check(early ? "ghb" : "ghbdtn ",early ? "при" : "привет ",abc,target,early:early)
            precondition(flip.undo != nil)
            let key = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],
                timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:w.windowNumber,
                context:nil,characters:"\u{7f}",charactersIgnoringModifiers:"\u{7f}",
                isARepeat:false,keyCode:51)!
            flip.onEvent(key)
            view.deleteBackward(nil)
            precondition(flip.pending == nil && flip.undo == nil)
            precondition(view.string == (early ? "пр" : "привет"))
            count += 1
        }
        // Model the next keystroke arriving at each checkpoint before a write.
        for i in 0..<400 {
            let input = i % 2 == 0 ? "ghb" : "ghbdtn "
            check(input,input,abc,early:i % 2 == 0,cancelAt:(i / 2) % 4 + 1)
        }
        // Verify that a burst of key events invalidates older deferred work.
        for i in 0..<500 {
            let previous = flip.pending
            flip.invalidatePending()
            flip.schedule(getpid(),abc,ProcessInfo.processInfo.systemUptime,i % 2 == 0)
            precondition(flip.pending != nil && (i == 0 || previous?.isCancelled == true))
            count += 1
        }
        flip.clearEditState()
        precondition(flip.pending == nil && flip.undo == nil)
        let samples = [
            (abc,"hello world good morning test today tomorrow thanks please project software apple computer keyboard meeting message design team work home music search screen photo video happy weekend open close file read write friend coffee family people network window weather example another really just your about there would should could make time love great first useful simple version build system settings access service change word text language switch automatic download update application stable"),
            (target,"привет здравствуйте спасибо пожалуйста работа сегодня завтра утро вечер хорошо пока время человек текст язык клавиатура окно сообщение программа пример конечно будет нужно можно почему когда здесь очень люблю хочу ещё тоже проект встреча поиск экран друзья семья музыка кофе погода открыть закрыть новая версия проверка этого слово просто сейчас русский английский служба настройки доступ замена система быстро писать буквы приложение скачать обновление")
        ]
        for (layout,words) in samples {
            for word in words.split(separator:" ").map(String.init) {
                for n in 3...4 where word.count >= n {
                    let part = String(word.prefix(n))
                    check(part,part,layout,early:true)
                }
                check(word+" ",word+" ",layout)
            }
        }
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
