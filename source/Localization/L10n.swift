import Foundation

enum L10n {
    static var bundle: Bundle = .main

    // En español la clave ya es el texto, así que no se busca en ningún bundle
    // (el idioma fuente vive en Base.lproj, no en es.lproj). - JloorDev
    static var usesKeyDirectly: Bool = false

    static func t(_ key: String) -> String {
        if usesKeyDirectly { return key }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }

    static func refresh(for language: AppLanguage) {
        switch language {
        case .spanish:
            usesKeyDirectly = true
            bundle = .main
        case .english:
            usesKeyDirectly = false
            if let path = Bundle.main.path(forResource: language.localeIdentifier, ofType: "lproj"),
               let languageBundle = Bundle(path: path) {
                bundle = languageBundle
            } else {
                bundle = .main
            }
        }
    }
}
