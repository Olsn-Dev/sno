import Foundation

/// The language the app runs in. It is the one the system picked from the app's translations, which the
/// student can override in Settings. A change takes effect at the next start.
enum AppLanguage: String, CaseIterable, Identifiable {
    case swedish = "sv", english = "en"

    var id: String { rawValue }

    static let current: AppLanguage = Bundle.main.preferredLocalizations.first?.hasPrefix("en") == true ? .english : .swedish

    /// Each language is named in itself, so that it can be found by someone who reads only that one.
    var name: String { self == .swedish ? "Svenska" : "English" }

    /// The name used in instructions to the models.
    var promptName: String { self == .swedish ? "Swedish" : "English" }

    private static let key = "AppleLanguages"

    /// The language chosen for this app only. Nil when it follows the system.
    static func chosen(in defaults: UserDefaults = .standard, domain: String? = Bundle.main.bundleIdentifier) -> AppLanguage? {
        guard let domain, let list = defaults.persistentDomain(forName: domain)?[key] as? [String],
              let first = list.first else { return nil }
        return first.hasPrefix("en") ? .english : .swedish
    }

    static func choose(_ language: AppLanguage?, in defaults: UserDefaults = .standard) {
        if let language {
            defaults.set([language.rawValue], forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    /// Someone who used the app while it was only in Swedish keeps Swedish, also on a Mac set to English.
    static func keepSwedishForEarlierUsers(_ defaults: UserDefaults = .standard) {
        let marker = "languageSettled"
        guard !defaults.bool(forKey: marker) else { return }
        defaults.set(true, forKey: marker)
        if defaults.bool(forKey: "tutorialSeen"), chosen(in: defaults) == nil { choose(.swedish, in: defaults) }
    }
}
