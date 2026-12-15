import Foundation

/// Übersetzter Text. Schlüssel ist der deutsche Text; Übersetzungen liegen in
/// Resources/<sprache>.lproj/Localizable.strings (en = Fallback für alle anderen Sprachen).
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// Übersetzter Text mit Platzhaltern (%@ für Text, %ld für Zahlen).
func L(_ key: String, _ args: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), locale: .current, arguments: args)
}
