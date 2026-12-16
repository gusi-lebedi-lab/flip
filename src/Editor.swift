import AppKit

let flipEventTag: Int64 = 0x464C49503132

// Restrict the AXValue fallback to short fields with a known length.
func readRange(_ e: AXUIElement, _ range: CFRange) -> String? {
    guard range.location >= 0, range.length > 0, range.length <= 44 else { return nil }
    if let text = slice(e, range), text.utf16.count == range.length { return text }
    var value: CFTypeRef?
    if AXUIElementCopyParameterizedAttributeValue(e,"AXAttributedStringForRange" as CFString,
            rangeValue(range),&value) == .success, let s = value as? NSAttributedString,
            s.length == range.length { return s.string }
    guard let count = attribute(e,"AXNumberOfCharacters") as? Int, count <= 44,
          NSMaxRange(NSRange(location:range.location,length:range.length)) <= count,
          let s = attribute(e,"AXValue") as? NSString, s.length == count else { return nil }
    return s.substring(with:NSRange(location:range.location,length:range.length))
}

func matchesSelection(_ e: AXUIElement, _ range: CFRange, _ original: String) -> Bool {
    guard let now = selection(e), now.location == range.location, now.length == range.length else {return false}
    guard let contents = readRange(e,range), sameWord(contents,original) else {return false}
    // Web editors can expose an empty AXSelectedText even with an exact range.
    if let selected = attribute(e,"AXSelectedText") as? String, !selected.isEmpty {
        return sameWord(selected,original)
    }
    return true
}

func sameWord(_ lhs:String, _ rhs:String) -> Bool {
    if lhs == rhs {return true}
    let spaces: Set<Character> = [" ", "\u{00a0}"]
    guard let a = lhs.last, let b = rhs.last, spaces.contains(a), spaces.contains(b) else {return false}
    return lhs.dropLast() == rhs.dropLast()
}

// Some editors expose a selectable range but no AXSelectedText setter.
// Send a single text insertion to that process only, never delete characters.
func insertReplacement(_ text: String, pid: pid_t, verified: () -> Bool) -> Bool {
    let units = Array(text.utf16)
    guard units.count <= 41,
          let down = CGEvent(keyboardEventSource:nil,virtualKey:0,keyDown:true),
          let up = CGEvent(keyboardEventSource:nil,virtualKey:0,keyDown:false) else {return false}
    for event in [down,up] {
        event.flags = []
        event.setIntegerValueField(.eventSourceUserData,value:flipEventTag)
        event.keyboardSetUnicodeString(stringLength:units.count,unicodeString:units)
    }
    guard verified() else { return false }
    down.postToPid(pid)
    up.postToPid(pid)
    return true
}
