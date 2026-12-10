import SwiftUI

/// Buttons in the website's shape: soft wash by default, orange for the one action that matters.
struct SettingsButtonStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration, prominent: prominent)
    }

    private struct StyledButton: View {
        let configuration: Configuration
        let prominent: Bool
        @State private var hovering = false
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(prominent ? Color.white : Color.primary)
                .padding(.horizontal, 12).frame(height: 28)
                .background {
                    shape.fill(prominent ? AnyShapeStyle(Accent.fill) : AnyShapeStyle(Color.primary.opacity(hovering ? 0.085 : 0.055)))
                        .shadow(color: prominent ? Accent.bright.opacity(hovering ? 0.5 : 0.32) : .clear,
                                radius: hovering ? 10 : 7, y: 2)
                }
                .overlay(shape.strokeBorder(prominent ? Color.white.opacity(0.12) : Color.primary.opacity(0.06)))
                .contentShape(shape)
                .scaleEffect(configuration.isPressed ? 0.96 : hovering ? 1.02 : 1)
                .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.6), value: hovering)
                .animation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
                .onHover { hovering = $0 }
        }
    }
}
