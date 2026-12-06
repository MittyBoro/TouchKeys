import Foundation

// Only the primary language selects Russian, even if Russian is a secondary preference.
private let interfaceLanguage: Locale.Language = {
    let primary = Locale.Language(identifier:Locale.preferredLanguages.first ?? "en")
    return Locale.Language(identifier:primary.languageCode?.identifier == "ru" ? "ru" : "en")
}()

func localized(_ key: String) -> String {
    Bundle.main.localizedString(forKey:key,value:nil,table:nil,localizations:[interfaceLanguage])
}
