import AppKit
import JavaScriptCore

final class Detector {
    private let context = JSContext()!
    private let checker = NSSpellChecker.shared
    private let document = NSSpellChecker.uniqueSpellDocumentTag()
    private let languages: Set<String>
    init(source: String) {
        languages = Set(checker.availableLanguages)
        context.evaluateScript(source)
    }
    deinit { checker.closeSpellDocument(withTag: document) }
    private func accepts(_ word: String, _ language: String) -> Bool {
        guard languages.contains(language) else { return false }
        let range = checker.checkSpelling(of: word.lowercased(), startingAt: 0,
            language: language, wrap: false, inSpellDocumentWithTag: document, wordCount: nil)
        return range.location == NSNotFound
    }

    private func completions(_ prefix: String, _ language: String) -> Int {
        let lower = prefix.lowercased()
        let range = NSRange(location:0,length:lower.utf16.count)
        let words = checker.completions(forPartialWordRange:range,in:lower,language:language,
                                        inSpellDocumentWithTag:document) ?? []
        return words.filter { $0.lowercased().hasPrefix(lower) && $0.count > lower.count }.count
    }

    func correction(_ word: String, pc: Bool, early: Bool = false) -> String? {
        guard (early ? 3...12 : 4...40).contains(word.utf16.count),
            languages.isSuperset(of: ["ru","en"]),
            word.range(of: #"^(?:[A-Za-z\[]+(?:,[a-z]+)*|[А-Яа-яЁё]+)$"#, options: .regularExpression) != nil,
            word == word.lowercased() || word == word.capitalized,
            let result = context.objectForKeyedSubscript("flip")?.call(withArguments: [word,pc]),
            result.isString, let candidate = result.toString() else { return nil }
        let english = word.first!.isASCII
        let pattern = english ? #"^[А-Яа-яЁё]+$"# : #"^[A-Za-z]+$"#
        let source = english ? "en" : "ru"
        let target = english ? "ru" : "en"
        guard candidate.range(of: pattern, options: .regularExpression) != nil,
              !accepts(word, source) else { return nil }
        if early {
            guard completions(word,source) == 0 else { return nil }
            if word.count > 4 { return accepts(candidate,target) ? candidate : nil }
            let options = completions(candidate,target)
            if options >= (word.count == 3 ? 3 : 1) { return candidate }
            if word.count == 3 && options == 0 { return nil }
        }
        return accepts(candidate,target) ? candidate : nil
    }
}

extension Detector {
    func convertLetter(_ letter:Character, pc:Bool) -> Character? {
        guard let value = context.objectForKeyedSubscript("flip")?.call(withArguments:[String(letter),pc]),
              value.isString, let string = value.toString(), string.count == 1 else {return nil}
        return string.first
    }
}

extension Detector {
    // Use the previous short token only with strong evidence from its neighbour.
    func shortPhrase(_ text:String, truncated:Bool, early:Bool, pc:Bool) -> (String,String)? {
        let body = text.dropLast(early ? 0 : 1)
        if !early, let pair = ShortPairs.match(body,truncated:truncated) {return pair}
        let words = body.split(omittingEmptySubsequences:false,whereSeparator:{$0.isWhitespace})
        guard words.count >= 2, !truncated || words.count > 2 else {return nil}
        let left = String(words[words.count-2]), right = String(words.last!)
        guard (1...3).contains(left.count), (early ? 3...8 : 1...8).contains(right.count),
              left.range(of:"^[A-Za-z]+$",options:.regularExpression) != nil,
              left == left.lowercased() || left == left.capitalized,
              right == right.lowercased(),
              let a = context.objectForKeyedSubscript("flip")?.call(withArguments:[left,pc])?.toString(),
              ["я","ой","ах","ну","да","нет","где","как","что","вот","это","ты","он","мы"].contains(a.lowercased())
              else {return nil}
        let b:String
        if right.range(of:"^[а-яё]+$",options:.regularExpression) != nil {
            guard ["ну что","ну как","как дела","я хочу","я могу","я буду","я знаю","да что","ты как"].contains(a.lowercased()+" "+right) else {return nil}
            b = right
        } else if let fixed = correction(right,pc:pc,early:early) {
            guard !accepts(left,"en") || ["ну","я"].contains(a.lowercased()) else {return nil}
            b = fixed
        } else {
            guard right.range(of:"^[a-z]+$",options:.regularExpression) != nil,
                  let fixed = context.objectForKeyedSubscript("flip")?.call(withArguments:[right,pc])?.toString(),
                  ["а","и","я","у","в","к","с","о","не","же","ты","он","мы","вы","да","ну","как","что","так","это"].contains(fixed),
                  !accepts(left,"en") || a.lowercased() == "ну" && ["что","как","да"].contains(fixed)
                  else {return nil}
            b = fixed
        }
        let pair = String(body.suffix(left.count+right.count+1))
        let gap = String(pair.dropFirst(left.count).prefix(1))
        guard gap == " " || gap == "\u{00a0}" else {return nil}
        return (pair,a+gap+b)
    }
}
