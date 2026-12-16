import AppKit

let app = NSApplication.shared
NSUpdateDynamicServices()
let cases = [
    ("Ghbdtn!", "Привет!"), ("Руддщ!", "Hello!"),
    ("\t Ghbdtn\n🙂  ", "\t Привет\n🙂  "),
    ("Ghbdtn 01.02.2026 12:30", "Привет 01.02.2026 12:30"),
    ("Привет, Ghbdtn!", "Привет, Привет!"),
    ("Ghbdtn! user@example.com https://example.com", "Привет! user@example.com https://example.com"),
    ("12:30","12:30"), ("123.45","123.45"), ("...","..."),
    (String(repeating:"Ghbdtn! ",count:15000),String(repeating:"Привет! ",count:15000))
]
for (input, expected) in cases {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    board.setString(input, forType: .string)
    guard NSPerformService("Flip — исправить выделение", board),
          board.string(forType:.string) == expected else {
        print("Service failed on", input.prefix(32))
        exit(1)
    }
}
print(cases.count,"service checks passed")
