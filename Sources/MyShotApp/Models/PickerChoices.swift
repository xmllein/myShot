import Foundation

/// The choices a Settings picker lists: its presets, plus the saved value when it is none of them
/// (a settings file edited by hand or imported from elsewhere). The picker then shows the value in
/// effect instead of going blank, and picking a preset still replaces it.
enum PickerChoices {
    static func presets<Value: Comparable>(_ presets: [Value], including current: Value) -> [Value] {
        presets.contains(current) ? presets : (presets + [current]).sorted()
    }
}
