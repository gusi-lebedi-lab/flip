import AppKit
import Carbon

struct Correction {
    let field: AXUIElement
    let pid: pid_t
    let start: Int
    let original, replacement, from, to: String
    var deadline = ProcessInfo.processInfo.systemUptime + 3
}

extension FlipApp {
    func armUndo(_ edit: Correction) {
        undo = edit
        let deadline = edit.deadline
        // Capture only the deadline, so later input can release the text immediately.
        DispatchQueue.main.asyncAfter(deadline:.now()+3) { [weak self] in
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
