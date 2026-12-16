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

    func correction(_ word: String, pc: Bool) -> String? {
        guard (4...40).contains(word.utf16.count),
            languages.isSuperset(of: ["ru","en"]),
            word.range(of: #"^(?:[A-Za-z]+|[А-Яа-яЁё]+)$"#, options: .regularExpression) != nil,
            word == word.lowercased() || word == word.capitalized,
            let result = context.objectForKeyedSubscript("flip")?.call(withArguments: [word,pc]),
            result.isString, let candidate = result.toString() else { return nil }
        let english = word.first!.isASCII
        let pattern = english ? #"^[А-Яа-яЁё]+$"# : #"^[A-Za-z]+$"#
        guard candidate.range(of: pattern, options: .regularExpression) != nil,
            !accepts(word, english ? "en" : "ru"),
            accepts(candidate, english ? "ru" : "en") else { return nil }
        return candidate
    }
}
