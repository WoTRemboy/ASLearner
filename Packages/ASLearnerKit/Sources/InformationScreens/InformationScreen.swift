import SwiftUI

/// Instruction content for a host that provides scrolling and navigation controls.
public struct InformationScreen<Illustration: View>: View {
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 34
    private let title: String
    private let text: String
    private let notes: [String]
    private let foreground: Color
    private let mutedForeground: Color
    private let noteTint: Color
    private let illustration: Illustration

    public init(
        title: String,
        text: String,
        notes: [String] = [],
        foreground: Color = .primary,
        mutedForeground: Color = .secondary,
        noteTint: Color = .accentColor,
        @ViewBuilder illustration: () -> Illustration
    ) {
        self.title = title
        self.text = text
        self.notes = notes
        self.foreground = foreground
        self.mutedForeground = mutedForeground
        self.noteTint = noteTint
        self.illustration = illustration()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            illustration

            VStack(alignment: .leading, spacing: 14) {
                Text(title)
                    .font(.system(size: titleSize, weight: .bold, design: .rounded))
                    .foregroundStyle(foreground)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .contentTransition(.numericText())

                Text(text)
                    .font(.title3)
                    .fontWeight(.medium)
                    .lineSpacing(4)
                    .foregroundStyle(mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.numericText())
            }

            if !notes.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(notes.indices, id: \.self) { index in
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.headline)
                                .foregroundStyle(noteTint)
                                .accessibilityHidden(true)

                            Text(notes[index])
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(foreground)
                                .fixedSize(horizontal: false, vertical: true)
                                .contentTransition(.numericText())
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 18)
    }
}
