import SwiftUI

enum MayaComparison {
    case freeze(MayaSample)
    case choose([GestureModel])
}

/// A modal can be recreated when the tab container moves to a different
/// display. The presenting study card owns this session until dismissal.
@MainActor @Observable
final class MayaComparisonSession: Identifiable {
    let tool: MayaComparison
    let first = MayaPlayerState()
    let second = MayaPlayerState()
    var other: GestureModel?
    var replacement: MayaAnimation.Frame?
    var showingSecond = false

    init(_ tool: MayaComparison) { self.tool = tool }
}

/// Only a labelled host study card can open these tools. No exercise, camera,
/// scoring or persistent storage is attached to either comparison.
struct MayaComparisonView: View {
    let sign: GestureModel
    let session: MayaComparisonSession

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mayaPracticeHost) private var host
    @Environment(\.scenePhase) private var phase
    private var other: GestureModel? { session.other }

    private var initial: MayaSample? {
        if case .freeze(let sample) = session.tool { return sample }
        return nil
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassBackground()
                if case .choose(let choices) = session.tool, other == nil {
                    chooser(choices)
                } else {
                    GeometryReader { proxy in
                        let layout = StudyPairLayout(size: proxy.size, type: type, division: proxy.studyDivision)
                        ZStack(alignment: .topLeading) {
                            Color.clear
                            pane(second: false, layout: layout)
                            pane(second: true, layout: layout)
                        }
                        .onChange(of: layout.paired, initial: true) {
                            if layout.paired && initial != nil { session.showingSecond = false }
                        }
                    }
                    .onAppear { markExamples() }
                    .onChange(of: phase) { markExamples() }
                }
            }
            .navigationTitle(initial == nil ? "Сравнение жестов" : "Разбор движения")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(initial == nil ? "К словарю" : "Убрать кадр", systemImage: "xmark") { dismiss() }
                        .accessibilityIdentifier("study.close")
                }
            }
        }
        .tint(Color.SupportColors.blue)
    }

    private func chooser(_ choices: [GestureModel]) -> some View {
        List {
            Section {
                ForEach(choices) { choice in
                    Button {
                        session.other = choice
                    } label: {
                        HStack(spacing: 14) {
                            MayaThumbnail(clip: choice.clip)
                            Text(choice.russianName).font(.headline).foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.right").accessibilityHidden(true)
                        }
                        .frame(minHeight: 52)
                        .contentShape(.rect)
                    }
                    .accessibilityLabel(Text(choice.russianName))
                    .modifier(MayaDictionaryExposure(sign: choice))
                }
            } header: {
                Text("С чем сравнить жест «\(sign.russianName)»?")
            } footer: {
                Text("Без оценки. Выберите второй жест из той же темы.")
            }
        }
        .scrollContentBackground(.hidden)
        .frame(maxWidth: 600)
    }

    private func markExamples() {
        guard let host, phase == .active else { return }
        let signs = [sign, other].compactMap { $0 }
        host.memory.markAssisted(signs.compactMap { host.index.key(for: $0) })
    }

    private func title(_ second: Bool) -> String {
        if let other { return (second ? other : sign).russianName }
        return second ? "Стоп-кадр" : "Движение"
    }

    // Both media owners stay mounted through changes in size, supported
    // orientation and division. The inactive animation does no decoding work.
    private func pane(second: Bool, layout: StudyPairLayout) -> some View {
        let rect = second ? layout.second : layout.first
        let selected = second == session.showingSecond
        let visible = layout.paired || selected
        let heightLimit = max(216, (rect.height - (initial == nil ? 162 : 202)) * 360 / 380)
        let width = min(380, heightLimit, max(0, rect.width - 24))
        return ScrollView {
            VStack(spacing: 14) {
                if layout.paired {
                    if other == nil {
                        Text(title(second)).font(.title3.bold()).frame(minHeight: 44)
                            .accessibilityAddTraits(.isHeader)
                    } else {
                        option(second)
                    }
                } else {
                    let row = type.isAccessibilitySize
                        ? AnyLayout(VStackLayout(spacing: 6))
                        : AnyLayout(HStackLayout(spacing: 8))
                    row {
                        option(false)
                        option(true)
                    }
                }
                if second, let frame = session.replacement ?? initial?.frame {
                    Image(decorative: frame.image, scale: 2)
                        .resizable().scaledToFit()
                        .frame(width: width)
                        .clipShape(.rect(cornerRadius: 20))
                        .accessibilityHidden(true)
                    Text("Кадр \(frame.index + 1) из \(frame.count)")
                        .monospacedDigit().font(.headline).frame(minHeight: 44)
                        .accessibilityIdentifier("study.still")
                } else {
                    let example = second ? (other ?? sign) : sign
                    MayaPlayer(sign: example, suspended: !selected, initial: initial,
                               pin: initial == nil ? nil : { session.replacement = $0.frame },
                               replacing: initial != nil, activate: selected ? nil : { session.showingSecond = second },
                               retained: second ? session.second : session.first)
                        .frame(maxWidth: width)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("\((second ? other : nil)?.russianName ?? sign.russianName) · Без оценки")
                        .font(.headline)
                    if second && initial != nil {
                        Text("Сравните положение рук с движением Майи. Стрелки под анимацией меняют кадр. Кнопка ↻ обновляет стоп-кадр.")
                    } else {
                        Text((second ? other : nil)?.executionDescription ?? sign.executionDescription)
                    }
                    Text("Учебный пример · Ожидает проверки специалистом РЖЯ")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 410, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: rect.width, height: rect.height)
        .offset(x: rect.minX, y: rect.minY)
        .opacity(visible ? 1 : 0)
        .accessibilityHidden(!visible)
        .allowsHitTesting(visible)
    }

    private func option(_ second: Bool) -> some View {
        let selected = second == session.showingSecond
        return Button {
            session.showingSecond = second
        } label: {
            HStack(spacing: 6) {
                if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
                Text(title(second)).font(.headline).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(selected ? Color.SupportColors.blue : Color.secondary.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(second ? "study.second" : "study.first")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityRemoveTraits(selected ? [] : .isSelected)
    }
}
