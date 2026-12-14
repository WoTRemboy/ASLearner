import SwiftUI

struct PracticeHelpSheet: View {
    private enum Focus: Hashable { case camera, heading }

    let reference: LearningTaskReferencePage
    @ObservedObject var cameraProvider: CameraFrameProvider
    let onStop: () -> Void
    let onReturn: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @AccessibilityFocusState private var focus: Focus?
    @State private var isStopping = false

    var body: some View {
        VStack(spacing: 0) {
            if cameraProvider.isRunning {
                cameraControls
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
            }

            ScrollView {
                // The illustration is decorative. The first readable
                // element in this group is the shared instruction heading.
                reference
                    .accessibilityElement(children: .contain)
                    .accessibilityFocused($focus, equals: .heading)
                    .padding(20)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .vertical)

            returnButton
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
        }
        .accessibilityDefaultFocus($focus, cameraProvider.isRunning ? .camera : .heading)
        .accessibilityAction(.escape, onReturn)
        .onChange(of: cameraProvider.isRunning) { _, running in
            isStopping = false
            focus = running ? .camera : .heading
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCompactAdaptation(.sheet)
    }

    @ViewBuilder
    private var returnButton: some View {
        if textSize.isAccessibilitySize {
            Button(action: onReturn) {
                Text(Texts.LearningFlowPage.returnToPractice)
                    .foregroundStyle(.white)
                    .modifier(HelpActionLabel(lines: 2, fill: Color.SupportColors.blue))
            }
            .buttonStyle(.plain)
        } else {
            Button(action: onReturn) {
                Text(Texts.LearningFlowPage.returnToPractice)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.roundedRectangle(radius: 22))
            .tint(Color.SupportColors.blue)
        }
    }

    @ViewBuilder
    private var cameraControls: some View {
        if textSize.isAccessibilitySize {
            VStack(spacing: 10) {
                Text(Texts.CameraPage.cameraRunning)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityFocused($focus, equals: .camera)
                Button(action: stop) {
                    Text(Texts.CameraPage.stopRecognition)
                        .modifier(HelpActionLabel(lines: 1, fill: .secondary.opacity(0.15)))
                }
                .buttonStyle(.plain)
                .disabled(isStopping)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    cameraStatus
                    Spacer()
                    stopButton
                }
                VStack(alignment: .leading, spacing: 8) {
                    cameraStatus
                    stopButton
                }
            }
        }
    }

    private var cameraStatus: some View {
        Label(Texts.CameraPage.cameraRunning, systemImage: "video.fill")
            .font(.headline)
            .accessibilityFocused($focus, equals: .camera)
    }

    private var stopButton: some View {
        Button(action: stop) {
            Text(Texts.CameraPage.stopRecognition)
                .frame(minHeight: 44)
        }
        .buttonStyle(.bordered)
        .disabled(isStopping)
    }

    private func stop() {
        guard !isStopping, cameraProvider.isRunning else { return }
        isStopping = true
        onStop()
    }
}

// Let the text size the tap target. System button chrome can be shorter than
// the label when Dynamic Type reaches the accessibility sizes.
private struct HelpActionLabel: ViewModifier {
    let lines: Int
    let fill: Color

    func body(content: Content) -> some View {
        content
            .font(.headline)
            .lineLimit(lines)
            .minimumScaleFactor(0.65)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(fill, in: .rect(cornerRadius: 22))
            .contentShape(.rect(cornerRadius: 22))
    }
}
