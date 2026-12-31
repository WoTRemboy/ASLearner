import SwiftUI

extension Trophy {
    var title: String {
        switch self {
        case .first: "Первый шаг"
        case .daily: "Пятёрка дня"
        case .extra: "Ещё раз"
        case .streak3: "В ритме"
        case .streak7: "Целая неделя"
        case .streak30: "Сила привычки"
        case .signs10: "Первая десятка"
        case .signs25: "Полпути"
        case .signs50: "Вся коллекция"
        case .themes: "Все темы"
        case .goal: "Точно в цель"
        case .goals7: "Семь целей"
        }
    }

    fileprivate var criterion: String {
        switch self {
        case .first: "Завершить первый раунд"
        case .daily: "Пройти подборку дня"
        case .extra: "Завершить дополнительный повтор"
        case .streak3: "Собрать 3 дня практики в одной серии"
        case .streak7, .streak30: "Собрать \(threshold) дней практики в одной серии"
        case .signs10, .signs25, .signs50: "Потренировать \(threshold) разных жестов"
        case .themes: "Потренироваться в каждом из 10 уроков"
        case .goal: "Выполнить цель дня"
        case .goals7: "Выполнить цель в любые 7 дней"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .first: "leaf.fill"
        case .daily: "sun.max.fill"
        case .extra: "arrow.triangle.2.circlepath"
        case .streak3: "flame.fill"
        case .streak7: "bolt.fill"
        case .streak30: "crown.fill"
        case .signs10: "hand.raised.fill"
        case .signs25: "hands.sparkles.fill"
        case .signs50: "trophy.fill"
        case .themes: "books.vertical.fill"
        case .goal: "target"
        case .goals7: "star.fill"
        }
    }

    fileprivate var tint: Color {
        switch self {
        case .first, .extra, .signs10, .themes: Color(red: 0.01, green: 0.44, blue: 0.39)
        case .daily, .streak3, .streak7, .streak30: Color(red: 0.78, green: 0.28, blue: 0.06)
        default: .practiceAccent
        }
    }
}

/// A continuous scalloped rim lets the same seal fit a compact recap or a gallery tile.
private struct Rosette: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        for i in 0..<120 {
            let angle = CGFloat(i) * .pi / 60
            let r = radius * (0.96 + 0.04 * cos(12 * angle))
            let point = CGPoint(x: rect.midX + r * cos(angle), y: rect.midY + r * sin(angle))
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

struct TrophySeal: View {
    let trophy: Trophy
    let earned: Bool

    var body: some View {
        GeometryReader { frame in
            let side = min(frame.size.width, frame.size.height)
            let tint = earned ? trophy.tint : Color.practiceHint
            let shine = earned ? Color(red: 1, green: 0.91, blue: 0.52) : Color.white
            let edge = earned ? Color(red: 0.92, green: 0.50, blue: 0.09) : Color.practiceAccent.opacity(0.17)
            ZStack {
                Rosette().fill(edge).offset(y: side * 0.04)
                Rosette().fill(LinearGradient(colors: [shine, edge], startPoint: .top, endPoint: .bottom))
                Circle()
                    .fill(tint.gradient)
                    .overlay { Circle().strokeBorder(shine, lineWidth: side * 0.04) }
                    .padding(side * 0.105)
                Image(systemName: trophy.symbol)
                    .font(.system(size: side * 0.38, weight: .bold))
                    .foregroundStyle(.white)
                Image(systemName: earned ? "checkmark" : "lock.fill")
                    .font(.system(size: side * 0.15, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: side * 0.32, height: side * 0.32)
                    .background(tint, in: Circle())
                    .overlay { Circle().stroke(.white, lineWidth: side * 0.035) }
                    .offset(x: side * 0.32, y: side * 0.33)
            }
            .frame(width: side, height: side)
            .position(x: frame.size.width / 2, y: frame.size.height / 2)
        }.accessibilityHidden(true)
    }
}

struct TrophyGallery: View {
    let items: [TrophyStatus]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let earned = items.filter(\.earned).count
        let columns = typeSize.isAccessibilitySize ? 1 : 2
        VStack(alignment: .leading, spacing: 12) {
            Text("Открыто · \(earned) из \(items.count)")
                .font(.headline).foregroundStyle(Color.practiceAccent)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 12) {
                ForEach(items) { item in
                    tile(item)
                }
            }
        }
    }

    private func tile(_ item: TrophyStatus) -> some View {
        let tint = item.earned ? item.id.tint : Color.practiceHint
        let status = label(item)
        let count = min(item.count, item.id.threshold)
        return VStack(spacing: 8) {
            TrophySeal(trophy: item.id, earned: item.earned)
                .frame(width: 76, height: 76).padding(.bottom, 4)
            Text(item.id.title).font(.headline)
            Text(item.id.criterion).font(.subheadline).foregroundStyle(Color.practiceHint)
            Spacer(minLength: 2)
            if !item.earned {
                ProgressView(value: Double(count), total: Double(item.id.threshold)).tint(.practiceAccent)
            }
            Text(status).font(.footnote.bold()).foregroundStyle(tint)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 10).padding(.vertical, 15)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).stroke(tint.opacity(item.earned ? 0.28 : 0.1)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.id.title). \(item.id.criterion). \(item.earned ? "Открыто" : "Пока закрыто"). \(status)")
        .accessibilityIdentifier("trophy." + item.id.rawValue)
    }

    private func label(_ item: TrophyStatus) -> String {
        guard item.earned else { return "\(min(item.count, item.id.threshold)) из \(item.id.threshold)" }
        guard let id = item.date, let date = Daybook.date(id) else { return "Из истории" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .gmt
        formatter.dateFormat = "d MMM yyyy"
        return formatter.string(from: date)
    }
}
