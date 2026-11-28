import Foundation

struct Localizer {
    var bundle: Bundle = .main
    static let choices = ["system", "en", "zh-Hans"]

    func language(_ selection: String?, preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        if let selection, selection == "en" || selection == "zh-Hans" { return selection }
        return Bundle.preferredLocalizations(from: ["en", "zh-Hans"], forPreferences: preferredLanguages).first ?? "en"
    }

    func text(_ key: String, selection: String?, arguments: [CVarArg] = []) -> String {
        let code = language(selection)
        let english = bundle.path(forResource: "en", ofType: "lproj").flatMap(Bundle.init(path:))
        let localized = bundle.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:))
        let fallback = english?.localizedString(forKey: key, value: key, table: nil) ?? key
        let format = localized?.localizedString(forKey: key, value: fallback, table: nil) ?? fallback
        return arguments.isEmpty ? format : String(format: format, locale: Locale(identifier: code), arguments: arguments)
    }
}
