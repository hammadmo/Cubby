import CoreFoundation
import CubbyKit

/// Reads and writes icon spacing in the current-host global domain, the same
/// place `defaults -currentHost write -globalDomain NSStatusItemSpacing` uses.
/// Apps read it when they open, so changed apps need a relaunch.
enum SpacingDefaults {
    private static let spacingKey = "NSStatusItemSpacing" as CFString
    private static let paddingKey = "NSStatusItemSelectionPadding" as CFString

    static var current: IconSpacing {
        IconSpacing(spacing: read(spacingKey), padding: read(paddingKey))
    }

    static func write(_ spacing: IconSpacing) {
        let values = spacing.values
        set(spacingKey, values.map { $0.spacing as CFNumber })
        set(paddingKey, values.map { $0.padding as CFNumber })
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
    }

    private static func read(_ key: CFString) -> Int? {
        CFPreferencesCopyValue(key, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) as? Int
    }

    private static func set(_ key: CFString, _ value: CFPropertyList?) {
        CFPreferencesSetValue(key, value, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
    }
}
