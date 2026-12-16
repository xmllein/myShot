import SwiftUI

extension View {
    /// Tooltip plus the name VoiceOver reads, for a control that shows only an icon.
    /// `label` replaces the tooltip as the spoken name when the tooltip is a long explanation.
    func iconHelp(_ help: String, label: String? = nil) -> some View {
        self.help(help)
            .accessibilityLabel(label ?? help)
    }

    /// `iconHelp` for an icon button that turns something on or off: VoiceOver also reads its state.
    func iconToggleHelp(_ help: String, label: String? = nil, isOn: Bool) -> some View {
        iconHelp(help, label: label)
            .accessibilityValue(isOn ? L10n.t("开", "On") : L10n.t("关", "Off"))
    }
}
