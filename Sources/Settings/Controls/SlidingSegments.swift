import SwiftUI

/// The website's segmented control: an orange knob that springs between options.
struct SlidingSegments<Value: Hashable>: View {
    @Binding var selection: Value
    let label: String
    let options: [(value: Value, title: String)]
    @Namespace private var knob
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let isOn = option.value == selection
                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.72)) {
                        selection = option.value
                    }
                } label: {
                    Text(option.title).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isOn ? Color.white : Color.secondary)
                        .padding(.horizontal, 12).frame(height: 26)
                        .background {
                            if isOn {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Accent.fill)
                                    .shadow(color: Accent.bright.opacity(0.4), radius: 6, y: 1)
                                    .matchedGeometryEffect(id: "knob", in: knob)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? [.isSelected] : [])
            }
        }
        .padding(3)
        .fixedSize()
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}
