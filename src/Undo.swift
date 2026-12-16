import AppKit
import Carbon

struct Correction {
    let field: AXUIElement
    let pid: pid_t
    let start: Int
    let original, replacement, from, to: String
    let quickDeadline = ProcessInfo.processInfo.systemUptime + 3
    var deadline = ProcessInfo.processInfo.systemUptime + 15
}

extension FlipApp {
    func armUndo(_ edit: Correction) {
        undo = edit
        immediateUndo = true
        let deadline = edit.deadline
        // Capture only the deadline, so later input can release the text immediately.
        DispatchQueue.main.asyncAfter(deadline:.now()+max(0,deadline-ProcessInfo.processInfo.systemUptime)) { [weak self] in
            if self?.undo?.deadline == deadline { self?.undo = nil }
        }
    }

    // Backspace is handled by the editor. Restore only after observing the
    // exact one-character deletion at the end of the same field.
    func revertCorrection(_ edit: Correction, _ pid: pid_t, _ layout: String,
                          idle: () -> Bool, current: () -> String, switchTo: (TISInputSource) -> Void) {
        guard edit.pid == pid, layout == edit.to, ProcessInfo.processInfo.systemUptime < edit.deadline,
              idle(), let field = focused(pid), CFEqual(field,edit.field),
              let target = findLayout(edit.from), let caret = selection(field),
              caret.length == 0 else { return }
        let remainder = String(edit.replacement.dropLast())
        let range = CFRange(location:edit.start,length:remainder.utf16.count)
        guard caret.location == edit.start + range.length,
              (attribute(field,"AXNumberOfCharacters") as? Int ?? caret.location) == caret.location,
              readRange(field,range) == remainder,
              current() == layout, let active = focused(pid), CFEqual(active,field),
              let now = selection(field), now.location == caret.location, now.length == 0 else { return }
        replace(field,pid,caret,range,remainder,edit.original,layout,target,undoing:true,
                idle:idle,current:current,switchTo:switchTo)
    }
}

extension FlipApp {
    // Limit repairs to the word Flip actually started, in the same editor.
    // Read the suffix from the field, never reconstruct it from key events.
    func follow(_ edit: Correction, _ pid: pid_t, _ layout: String, restore: Bool,
                idle: () -> Bool, current: () -> String, switchTo: (TISInputSource) -> Void) -> Bool {
        guard pid == edit.pid, layout == edit.to || layout == edit.from,
              ProcessInfo.processInfo.systemUptime < edit.deadline, idle(),
              let field = focused(pid), CFEqual(field,edit.field), let caret = selection(field),
              caret.length == 0, caret.location >= edit.start,
              caret.location - edit.start <= 41,
              (attribute(field,"AXNumberOfCharacters") as? Int ?? caret.location) == caret.location,
              let target = findLayout(restore ? edit.from : edit.to) else { return false }
        let range = CFRange(location:edit.start,length:caret.location-edit.start)
        guard let text = readRange(field,range) else {return false}
        let ended = edit.replacement.last?.isWhitespace == true
        let prefix = String(edit.replacement.dropLast(ended ? 1 : 0))
        let original = String(edit.original.dropLast(ended ? 1 : 0))
        let space = text.last == " " || text.last == "\u{00a0}" ? String(text.suffix(1)) : ""
        let word = String(text.dropLast(space.count))
        guard word.hasPrefix(prefix), word.count <= 40,
              edit.replacement == prefix || (word == prefix && !space.isEmpty) else {return false}
        let suffix = String(word.dropFirst(prefix.count))
        guard suffix.isEmpty || suffix.range(of:"^[A-Za-zА-Яа-яЁё]+$",options:.regularExpression) != nil else { return false }
        let english = layoutID(target) == "com.apple.keylayout.ABC"
        let pc = [edit.from,edit.to].contains("com.apple.keylayout.RussianWin")
        var output = restore ? original : prefix
        for c in suffix {
            if c.isASCII == english {output.append(c)}
            else if let letter = detector.convertLetter(c,pc:pc) {output.append(letter)}
            else {return false}
        }
        output += space
        guard current() == layout, let active = focused(pid), CFEqual(active,field),
              let now = selection(field), now.location == caret.location, now.length == 0,
              readRange(field,range) == text, idle() else { return false }
        if output != text {
            replace(field,pid,caret,range,text,output,layout,target,undoing:restore,
                    continuation:restore ? nil : edit,idle:idle,current:current,switchTo:switchTo)
        } else if layout != layoutID(target) {
            switchTo(target)
        }
        return true
    }
}
