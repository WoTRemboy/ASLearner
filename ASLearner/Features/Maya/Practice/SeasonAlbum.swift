import SwiftUI

private let albumGreen = Color(red: 0, green: 0.38, blue: 0.31)

private func medalPaper(_ month: Int) -> Color {
    switch month {
    case 3...5: Color(red: 0.88, green: 0.98, blue: 0.92)
    case 6...8: Color(red: 1, green: 0.95, blue: 0.80)
    case 9...11: Color(red: 1, green: 0.91, blue: 0.85)
    default: Color(red: 0.86, green: 0.94, blue: 1)
    }
}

struct SeasonAlbum: View {
    let board: SeasonBoard
    let select: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let count = board.badges.compactMap { $0 }.count
        let columns = typeSize.isAccessibilitySize ? 1 : typeSize >= .xLarge ? 2 : 3
        let heading = columns == 3 ? AnyLayout(HStackLayout(spacing: 8)) :
                                     AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        VStack(alignment: .leading, spacing: 12) {
            heading {
                Text("Моя коллекция").font(.title2.bold())
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(count) из 12").font(.headline).monospacedDigit()
                    .foregroundStyle(Color.practiceAccent)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Моя коллекция · \(count) из 12")
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("season.albumCount")
            Text("Нажмите на значок, чтобы узнать, когда его можно получить.")
                .foregroundStyle(Color.practiceHint).font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(0..<(12 / columns), id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(1...columns, id: \.self) { col in
                        tile(row * columns + col)
                    }
                }
            }
        }
    }

    private func tile(_ month: Int) -> some View {
        let current = month == board.month
        let badge = board.badges[month - 1]
        let upcoming = board.year + (month < board.month ? 1 : 0)
        let year = badge.map { $0.lastDay / 10_000 } ?? upcoming
        let status = badge != nil ? "Получен" : "Испытание"
        let symbol = badge != nil ? "checkmark.circle.fill" : current ? "target" : "lock.fill"
        let accent = badge != nil ? albumGreen : current ? Color.practiceAccent : Color.practiceHint
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let side: CGFloat = typeSize >= .xLarge ? 96 : 74
        return Button {
            select(month)
        } label: {
            VStack(spacing: 5) {
                Text(SeasonCopy.month(month)).font(.subheadline.bold())
                MonthMedal(month: month)
                    .frame(width: side, height: side)
                    .saturation(current || badge != nil ? 1 : 0.58)
                HStack(spacing: 4) {
                    Image(systemName: symbol)
                    Text(current && badge == nil ? "Сейчас" : String(year))
                }
                .font(.footnote.bold()).foregroundStyle(accent)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4).padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(LinearGradient(colors: [medalPaper(month), .white], startPoint: .top, endPoint: .bottom),
                        in: shape)
            .overlay { shape.strokeBorder(Color.practiceAccent.opacity(current ? 1 : 0.14), lineWidth: current ? 2.5 : 1) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(SeasonCopy.month(month) + ". " + SeasonCopy.name(month) +
                            (current ? ". Текущий месяц" : "") + ". \(status) · \(year)")
        .accessibilityHint("Подробнее о значке")
        .accessibilityIdentifier("season.badge.\(month)")
    }
}

struct MonthSpotlight: View {
    let board: SeasonBoard
    let month: Int

    var body: some View {
        let badge = board.badges[month - 1]
        VStack(spacing: 16) {
            VStack(spacing: 10) {
                Text(SeasonCopy.month(month)).font(.headline).foregroundStyle(Color.practiceAccent)
                MonthMedal(month: month).frame(width: 166, height: 166)
                Text(SeasonCopy.name(month)).font(.title2.bold())
                if let badge {
                    Label("В коллекции", systemImage: "checkmark.circle.fill")
                        .font(.headline).foregroundStyle(albumGreen)
                    if badge.count == 1 {
                        Text("Получен " + SeasonCopy.date(badge.firstDay))
                    } else {
                        Text("Впервые · " + SeasonCopy.date(badge.firstDay))
                        Text("Последний раз · " + SeasonCopy.date(badge.lastDay))
                        let few = (2...4).contains(badge.count % 10) && !(12...14).contains(badge.count % 100)
                        Text("Получен \(badge.count) " + (few ? "раза" : "раз")).bold()
                    }
                }
            }
            .padding(18).frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [medalPaper(month), .white], startPoint: .top, endPoint: .center),
                        in: RoundedRectangle(cornerRadius: 22))
            VStack(spacing: 10) {
                if month == board.month {
                    let earned = min(board.credits, board.goal)
                    Text("Испытание · " + String(board.year)).font(.headline)
                    ProgressView(value: Double(earned), total: Double(board.goal))
                        .tint(.practiceAccent).accessibilityHidden(true)
                    Text("Выполнено · \(earned) из \(board.goal)").font(.headline).foregroundStyle(Color.practiceAccent)
                    if earned == board.goal {
                        Text("Испытание месяца пройдено!")
                    } else if !board.possible {
                        Text("В этом месяце заданий уже не хватит. Следующая возможность получить этот значок — " +
                             SeasonCopy.month(month).lowercased() + " " + String(board.year + 1) + " года.")
                    } else {
                        Text(badge == nil ? "Выполняйте задания дня до конца месяца, чтобы получить значок." :
                             "Выполняйте задания дня до конца месяца, чтобы получить значок ещё раз.")
                    }
                } else {
                    let next = board.year + (month < board.month ? 1 : 0)
                    Text("Следующее испытание").font(.headline)
                    Text(SeasonCopy.month(month) + " " + String(next)).font(.title3.bold()).foregroundStyle(Color.practiceAccent)
                    Text(badge == nil ? "Когда начнётся испытание, выполняйте задания дня, чтобы получить значок." :
                         "Значок можно получать каждый год. Он останется на своём месте в коллекции.")
                }
            }
            .practiceCard()
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("season.detail")
    }
}
