import PracticeFeature
import LearningDomain
import LearningFeature
import SwiftUI
import LearningProgress

struct LearningTaskProgressBar: View {
    let progress: Double
    var tint: Color = LiquidGlassTheme.progressInk

    var body: some View {
        LiquidGlassProgressView(value: progress, height: 18, tint: tint)
            .frame(maxWidth: StudyLayout.contentWidth, minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityRepresentation {
                ProgressView("Прогресс задания", value: progress)
            }
            .padding(.horizontal, 20)
    }
}

struct LearningTaskBottomControls: View {
    let referencePageID: String?
    let timeString: String
    let elapsedSeconds: Int
    let canMoveForward: Bool
    let close: () -> Void
    let moveForward: () -> Void

    var body: some View {
        if let referencePageID {
            ReferenceControls(controls: self)
                .id(referencePageID)
        } else {
            buttons(close: close, moveForward: moveForward)
        }
    }

    private struct ReferenceControls: View {
        let controls: LearningTaskBottomControls
        @State private var actions = LearningReferenceActions()

        var body: some View {
            controls.buttons(close: { send(.close) }, moveForward: { send(.forward) })
        }

        private func send(_ action: LearningReferenceActions.Action) {
            actions.send(
                action,
                canMoveForward: controls.canMoveForward,
                close: controls.close,
                moveForward: controls.moveForward
            )
        }
    }

    // SwiftUI can replace a Text format style's locale with the system language.
    private var spokenDuration: String {
        Duration.seconds(elapsedSeconds).formatted(
            .units(allowed: [.minutes, .seconds], width: .wide).locale(Locale(identifier: "ru_RU"))
        )
    }

    private func buttons(close: @escaping () -> Void, moveForward: @escaping () -> Void) -> some View {
        GlassEffectContainer {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    closeButton(close)
                    timer.fixedSize(horizontal: true, vertical: false)
                        .frame(maxWidth: .infinity)
                    forwardButton(moveForward)
                }
                VStack(spacing: 8) {
                    timer
                    HStack {
                        closeButton(close)
                        Spacer()
                        forwardButton(moveForward)
                    }
                }
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
    }

    private var timer: some View {
        Text(timeString)
            .accessibilityLabel("Время занятия")
            .accessibilityValue(Text(verbatim: spokenDuration))
            .accessibilityAddTraits(.updatesFrequently)
            .font(.system(.largeTitle, design: .rounded, weight: .semibold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .contentTransition(.numericText(countsDown: false))
            .animation(.default, value: elapsedSeconds)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glassEffect(.regular)
    }

    private func closeButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(Color(red: 0.73, green: 0.12, blue: 0.17))
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.glass)
        .accessibilityLabel(Texts.LearningFlowPage.close)
    }

    private func forwardButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "arrow.forward")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(canMoveForward ? LiquidGlassTheme.progressInk : LiquidGlassTheme.mutedForeground)
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.glass)
        .accessibilityLabel(Texts.LearningFlowPage.continueButton)
        .disabled(!canMoveForward)
    }
}

struct LearningTaskResultButton: View {
    let title: String
    var isEnabled = true
    let action: () -> Void

    init(
        title: String = Texts.LearningFlowPage.complete,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.title2)
                .fontWeight(.semibold)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 54)
        }
        .buttonStyle(.glassProminent)
        .tint(isEnabled ? Color.mayaTeal : LiquidGlassTheme.mutedForeground.opacity(0.45))
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.56)
        .scaleEffect(isEnabled ? 1 : 0.97)
        .animation(.spring(response: 0.34, dampingFraction: 0.78), value: isEnabled)
        .frame(maxWidth: 560, minHeight: 70)
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }
}

/// Keep the same capture when the popover closes without a decision.
/// Confirmation consumes the ID once and leaves analysis paused until teardown.
@MainActor
struct PracticeSkipConfirmation {
    private var attemptID: UUID?
    var isPresented: Bool { attemptID != nil }

    mutating func open(_ recognition: LiveGestureRecognitionViewModel, fallbackID: UUID) {
        guard !isPresented, !recognition.isRecognitionPaused, recognition.practice.accepted == nil else { return }
        attemptID = recognition.practice.activeAttempt?.id ?? fallbackID
        recognition.setRecognitionPaused(true)
    }

    mutating func cancel(_ recognition: LiveGestureRecognitionViewModel) {
        guard isPresented else { return }
        attemptID = nil
        recognition.setRecognitionPaused(false)
    }

    mutating func confirm() -> CourseOutcome? {
        guard let attemptID else { return nil }
        self.attemptID = nil
        return .skipped(attemptID)
    }
}

struct SkipGestureToolbarButton: View {
    let recognition: LiveGestureRecognitionViewModel
    let fallbackID: UUID
    let onConfirm: (CourseOutcome) -> Void

    @Environment(\.dynamicTypeSize) private var type
    @State private var confirmation = PracticeSkipConfirmation()

    var body: some View {
        Button(Texts.LearningFlowPage.skipGesture) {
            confirmation.open(recognition, fallbackID: fallbackID)
        }
        .font(.headline)
        .popover(
            isPresented: Binding(
                get: { confirmation.isPresented },
                set: { if !$0 { confirmation.cancel(recognition) } }
            ),
            attachmentAnchor: .rect(.bounds),
            arrowEdge: .top
        ) {
            SkipGestureConfirmationPopover {
                if let outcome = confirmation.confirm() { onConfirm(outcome) }
            } onCancel: {
                confirmation.cancel(recognition)
            }
            .presentationCompactAdaptation(type.isAccessibilitySize ? .sheet : .popover)
        }
    }
}

struct SkippedPracticeResult: View {
    @AccessibilityFocusState(for: .voiceOver) private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    let saved: Bool

    var body: some View {
        let title = saved ? Texts.LearningFlowPage.practiceSkipped : Texts.LearningFlowPage.skipUnsaved
        VStack(spacing: 16) {
            if typeSize.isAccessibilitySize {
                Text(title).font(.headline)
            } else {
                Label(title, systemImage: saved ? "arrow.clockwise" : "exclamationmark.triangle")
                    .font(.title2.bold())
            }
            Text(Texts.LearningFlowPage.skippedXP)
                .font(.largeTitle.bold())
            if saved {
                Text(Texts.LearningFlowPage.skipRetryHint)
            }
        }
        .foregroundStyle(LiquidGlassTheme.foreground)
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .accessibilityFocused($focused)
        .onChange(of: saved, initial: true) { _, didSave in
            if didSave { focused = true }
        }
    }
}

private struct SkipGestureConfirmationPopover: View {
    @Environment(\.dynamicTypeSize) private var type
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            content.fixedSize(horizontal: false, vertical: true)
            ScrollView { content }
        }
        .frame(idealWidth: type.isAccessibilitySize ? 420 : 300)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(Texts.LearningFlowPage.skipGestureTitle)
                .accessibilityAddTraits(.isHeader)
                .font(.headline)
                .foregroundStyle(LiquidGlassTheme.foreground)

            Text(Texts.LearningFlowPage.skipGestureMessage)
                .font(.subheadline)
                .foregroundStyle(LiquidGlassTheme.mutedForeground)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 10) {
                Button(role: .destructive, action: onConfirm) {
                    Text(Texts.LearningFlowPage.skipGesture)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button(action: onCancel) {
                    Text(Texts.OnboardingPage.CameraAlert.cancel)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
    }
}

struct LearningTaskResultPage: View {
    let percent: Int
    let isShowingContent: Bool
    let title: String
    let value: String
    let timeString: String
    let systemImage: String
    var tint: Color = LiquidGlassTheme.progressInk
    var focusOnReveal = true
    @Environment(\.dynamicTypeSize) private var type

    @Namespace private var namespace
    @ScaledMetric(relativeTo: .largeTitle) private var scoreSize: CGFloat = 104
    @AccessibilityFocusState(for: .voiceOver) private var resultFocused: Bool

    var body: some View {
        VStack(spacing: 40) {
            Spacer(minLength: 12)

            Text("\(percent)\(isShowingContent ? "%" : "")")
                .font(.system(size: scoreSize, weight: .heavy, design: .rounded))
                .minimumScaleFactor(0.2)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .foregroundStyle(Color.SupportColors.blue)
                .contentTransition(.numericText(value: Double(percent)))
                .accessibilityHidden(!isShowingContent)
                .accessibilityFocused($resultFocused)
                .onChange(of: isShowingContent, initial: true) { _, shown in
                    if shown && focusOnReveal { resultFocused = true }
                }
                .accessibilityAddTraits(.isHeader)

            if isShowingContent {
                let layout = type.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 12))
                    : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    resultPill(
                        title: title,
                        value: value,
                        systemImage: systemImage,
                        tint: tint,
                        glassID: "learning-task-result-main"
                    )

                    resultPill(
                        title: "Время",
                        value: timeString,
                        systemImage: "timer",
                        tint: LiquidGlassTheme.accent,
                        glassID: "learning-task-result-time"
                    )
                }
                .transition(.blurReplace)
            }

            Spacer(minLength: 12)
        }
        .frame(maxWidth: .infinity, minHeight: 540)
    }

    private func resultPill(title: String, value: String, systemImage: String, tint: Color, glassID: String) -> some View {
        VStack(spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(LiquidGlassTheme.foreground)

            Text(value)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(LiquidGlassTheme.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .padding()
        .glassEffect(.regular.interactive().tint(tint.opacity(0.18)), in: .rect(cornerRadius: 24))
        .glassEffectID(glassID, in: namespace)
        .accessibilityElement(children: .combine)
    }
}

struct LearningStreakCelebrationPage: View {
    let update: DayStreakUpdate
    var onCountAnimationCompleted: () -> Void = {}

    @State private var displayedStreak: Int
    @State private var didAnimateStreak = false

    init(update: DayStreakUpdate, onCountAnimationCompleted: @escaping () -> Void = {}) {
        self.update = update
        self.onCountAnimationCompleted = onCountAnimationCompleted
        _displayedStreak = State(initialValue: update.previousStreak)
    }

    var body: some View {
        VStack(spacing: 32) {
            Spacer(minLength: 16)

            VStack(spacing: 10) {
                HStack(alignment: .center, spacing: 16) {
                    Text("\(displayedStreak)")
                        .font(.system(size: 132, weight: .heavy, design: .rounded))
                        .foregroundStyle(LiquidGlassTheme.secondaryAccent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.58)
                        .contentTransition(.numericText(value: Double(displayedStreak)))

                    Image(systemName: "flame.fill")
                        .font(.system(size: 96, weight: .black))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [
                                    LiquidGlassTheme.secondaryAccent,
                                    LiquidGlassTheme.warning
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: LiquidGlassTheme.secondaryAccent.opacity(0.28), radius: 20, x: 0, y: 12)
                        .symbolEffect(.bounce, value: update.currentStreak)
                }
                .frame(maxWidth: .infinity)

                Text(Texts.LearningFlowPage.streakTitle)
                    .font(.title2)
                    .fontWeight(.semibold)
                    .foregroundStyle(LiquidGlassTheme.secondaryAccent)
            }

            streakWeekView

            Text(Texts.LearningFlowPage.streakSubtitle)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(LiquidGlassTheme.mutedForeground)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)

            Spacer(minLength: 16)
        }
        .frame(maxWidth: .infinity, minHeight: 540)
        .onAppear {
            guard !didAnimateStreak else { return }
            didAnimateStreak = true
            displayedStreak = update.previousStreak

            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_000_000_000)

                withAnimation(.spring(response: 0.46, dampingFraction: 0.82)) {
                    displayedStreak = update.currentStreak
                }

                try? await Task.sleep(nanoseconds: 520_000_000)
                onCountAnimationCompleted()
            }
        }
    }

    private var streakWeekView: some View {
        HStack(spacing: 6) {
            ForEach(streakDays) { day in
                StreakDayCircle(day: day)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var streakDays: [StreakDayModel] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: update.date)
        let orderedWeekdayIndexes = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 }
        let todayWeekdayIndex = calendar.component(.weekday, from: today) - 1
        let todayPosition = orderedWeekdayIndexes.firstIndex(of: todayWeekdayIndex) ?? 0
        let startOfWeek = calendar.date(byAdding: .day, value: -todayPosition, to: today) ?? today
        let symbols = calendar.shortWeekdaySymbols
        let completedEndPosition = displayedStreak == update.currentStreak ? todayPosition : todayPosition - 1
        let completedStartPosition = max(0, completedEndPosition - max(0, displayedStreak - 1))

        return orderedWeekdayIndexes.enumerated().map { position, weekdayIndex in
            let date = calendar.date(byAdding: .day, value: position, to: startOfWeek) ?? today
            let isToday = calendar.isDate(date, inSameDayAs: today)
            let isCompleted = displayedStreak > 0 && position >= completedStartPosition && position <= completedEndPosition

            return StreakDayModel(
                id: position,
                title: symbols[weekdayIndex].prefix(2).description,
                isToday: isToday,
                isCompleted: isCompleted
            )
        }
    }
}

private struct StreakDayModel: Identifiable {
    let id: Int
    let title: String
    let isToday: Bool
    let isCompleted: Bool
}

private struct StreakDayCircle: View {
    let day: StreakDayModel

    var body: some View {
        VStack(spacing: 8) {
            Text(day.title)
                .font(.caption.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(day.isToday ? LiquidGlassTheme.secondaryAccent : LiquidGlassTheme.mutedForeground)

            ZStack {
                Circle()
                    .fill(circleFill)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: 42, maxHeight: 42)
                    .shadow(color: shadowColor, radius: day.isToday ? 14 : 8, x: 0, y: 6)

                Image(systemName: day.isCompleted ? "checkmark" : "circle")
                    .font(.system(size: day.isCompleted ? 18 : 12, weight: .heavy))
                    .foregroundStyle(day.isCompleted ? .white : LiquidGlassTheme.mutedForeground.opacity(0.7))
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 42, maxHeight: 42)
            .overlay {
                if day.isToday {
                    Circle()
                        .stroke(Color.white.opacity(0.66), lineWidth: 2)
                }
            }
            .scaleEffect(day.isToday ? 1.1 : 1)
            .animation(.spring(response: 0.42, dampingFraction: 0.78), value: day.isCompleted)
        }
        .frame(maxWidth: .infinity)
    }

    private var circleFill: Color {
        if day.isCompleted {
            return day.isToday ? LiquidGlassTheme.secondaryAccent : LiquidGlassTheme.warning
        }

        return LiquidGlassTheme.mutedForeground.opacity(0.16)
    }

    private var shadowColor: Color {
        day.isCompleted ? circleFill.opacity(0.28) : .clear
    }
}

struct LearningTaskReferencePage: View {
    let node: LearningNode
    let symbolName: String
    let title: String
    let text: String
    let notes: [String]

    static func practice(node: LearningNode, gesture: GestureModel) -> Self {
        let hasDiagram = node.gestureId.flatMap { Image.GestureScheme.assetName(for: $0) } != nil
        return Self(
            node: node,
            symbolName: gesture.symbolName,
            title: Texts.LearningFlowPage.gestureDiagramTitle(gesture.englishName),
            text: hasDiagram
                ? gesture.executionDescription
                : Texts.LearningFlowPage.missingGestureDiagram + "\n\n" + gesture.executionDescription,
            notes: [gesture.russianName, gesture.difficulty.rawValue, gesture.category]
        )
    }

    var body: some View {
        LessonReference(
            title: title,
            text: text,
            notes: notes,
            foreground: LiquidGlassTheme.foreground,
            mutedForeground: LiquidGlassTheme.mutedForeground,
            noteTint: LiquidGlassTheme.success
        ) {
            headerVisual
        }
    }

    @ViewBuilder
    private var headerVisual: some View {
        if let gesture = node.gestureId, Image.GestureScheme.assetName(for: gesture) != nil {
            GestureSchemeImageView(gesture: gesture, widthRatio: 0.68, maxSide: 300)
        } else {
            Image(systemName: symbolName)
                .font(.system(size: 58, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 100, height: 100)
                .background(
                    LinearGradient(
                        colors: [
                            LiquidGlassTheme.accent,
                            LiquidGlassTheme.secondaryAccent.opacity(0.82)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: RoundedRectangle(cornerRadius: 30, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .stroke(Color.white.opacity(0.42), lineWidth: 1)
                }
                .shadow(color: LiquidGlassTheme.accent.opacity(0.24), radius: 26, x: 0, y: 16)
                .accessibilityHidden(true)
        }
    }
}
