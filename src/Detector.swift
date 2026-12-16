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
        guard (early ? 3...4 : 4...40).contains(word.utf16.count),
            languages.isSuperset(of: ["ru","en"]),
            word.range(of: #"^(?:[A-Za-z]+(?:,[a-z]+)*|[А-Яа-яЁё]+)$"#, options: .regularExpression) != nil,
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
            let options = completions(candidate,target)
            if options >= (word.count == 3 ? 3 : 1) { return candidate }
            if word.count == 3 && options == 0 { return nil }
        }
        return accepts(candidate,target) ? candidate : nil
    }
}
