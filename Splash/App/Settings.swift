import Foundation
import Observation

/// Preferencias del jugador. Se guardan al cambiar.
@MainActor
@Observable
final class Settings {
    var haptics: Bool { didSet { store.set(haptics, forKey: "settings_haptics") } }
    var sound: Bool { didSet { store.set(sound, forKey: "settings_sound") } }
    var reducedEffects: Bool { didSet { store.set(reducedEffects, forKey: "settings_reduced_effects") } }

    @ObservationIgnored private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        store.register(defaults: ["settings_haptics": true, "settings_sound": true])
        haptics = store.bool(forKey: "settings_haptics")
        sound = store.bool(forKey: "settings_sound")
        reducedEffects = store.bool(forKey: "settings_reduced_effects")
    }
}

/// Récord guardado con la misma clave que la versión 1.0.
enum Record {
    private static let key = "tetris_high_score"
    static var value: Int {
        get { UserDefaults.standard.integer(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

enum AppName {
    /// Sale del ajuste de compilación APP_DISPLAY_NAME.
    static let visible = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ""
}
