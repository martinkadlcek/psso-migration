//
//  LocalizationUtils.swift
//  pSSO Migration
//
import Foundation

enum AppLanguage {
    static let supported = ["en", "cs"]

    /// Language picked in the header, otherwise the system one if supported.
    static var current: String = {
        let system = Locale.current.language.languageCode?.identifier ?? "en"
        return supported.contains(system) ? system : "en"
    }()
}

/// Localized string with {org}, {mdm} and {email} filled from the configuration.
func localizedString(_ key: String, language: String = AppLanguage.current) -> String {
    let bundle = Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    return AppConfig.current.expand(bundle.localizedString(forKey: key, value: nil, table: nil),
                                    userEmail: CurrentUser.email)
}
