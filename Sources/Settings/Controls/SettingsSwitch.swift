import SwiftUI

/// A switch that lights up orange, with a soft glow, when on.
struct SettingsSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { SwitchView(configuration: configuration) }

    private struct SwitchView: View {
        let configuration: Configuration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let on = configuration.isOn
            Capsule()
                .fill(on ? AnyShapeStyle(Accent.fill) : AnyShapeStyle(Color.primary.opacity(0.13)))
                .overlay(Capsule().strokeBorder(Color.black.opacity(0.05)))
                .frame(width: 40, height: 24)
                .overlay(alignment: on ? .trailing : .leading) {
                    Circle().fill(.white)
                        .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
                        .frame(width: 19, height: 19).padding(2.5)
                }
                .shadow(color: on ? Accent.bright.opacity(0.4) : .clear, radius: 7, y: 1)
                .contentShape(Capsule())
                .onTapGesture {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7)) {
                        configuration.isOn.toggle()
                    }
                }
                .accessibilityRepresentation {
                    Toggle(isOn: configuration.$isOn) { configuration.label }
                }
        }
    }
}
