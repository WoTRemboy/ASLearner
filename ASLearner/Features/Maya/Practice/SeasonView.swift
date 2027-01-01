import SwiftUI

struct SeasonCenter: View {
    let memory: PracticeMemory
    let daily: () -> Void
    let leave: () -> Void

    private enum Page: Hashable {
        case overview, album, medal(Int), frames
        var title: String {
            switch self {
            case .overview: "Испытание месяца"
            case .album: "Значки"
            case .medal: "Значок месяца"
            case .frames: "Рамки сезона"
            }
        }
    }
    @State private var page = Page.overview
    @State private var problem: Int?
    @State private var feedback: String?
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.scenePhase) private var phase

    private func back() {
        switch page {
        case .overview: leave()
        case .medal: page = .album
        case .album, .frames:
            feedback = nil
            problem = nil
            page = .overview
        }
    }

    private func wear(_ index: Int, board: SeasonBoard, generation: UUID) {
        guard phase == .active, page == .frames else { return }
        let remove = board.equipped == index
        do {
            try memory.equipFrame(remove ? nil : index, displayedDay: board.day, generation: generation)
            problem = nil
            feedback = remove ? "Рамка снята" : "Выбрана рамка «\(SeasonCopy.frame(index))»"
        } catch {
            feedback = nil
            problem = index
        }
    }

    var body: some View {
        MayaPage(allowsSplit: page == .overview) {
            VStack(alignment: .leading, spacing: 15) {
                PracticeHeading(page.title)
                TimelineView(.everyMinute) { _ in
                    if let board = memory.seasonBoard(at: .now) {
                        switch page {
                        case .overview: overview(board)
                        case .album:
                            SeasonAlbum(board: board) { page = .medal($0) }
                        case .medal(let number):
                            MonthSpotlight(board: board, month: number)
                            Button("К коллекции", action: back).accessibilityIdentifier("season.collection")
                        case .frames:
                            frames(board)
                        }
                    } else {
                        Label("Проверьте дату и время, а также состояние памяти практики.", systemImage: "clock")
                            .font(.headline).practiceCard().accessibilityIdentifier("season.clock")
                    }
                }
                Label("Черновик · Без оценки", systemImage: "info.circle").font(.footnote.bold())
                    .foregroundStyle(Color.practiceHint)
            }
        }
        .clipped().buttonStyle(PracticeButtonStyle()).id(page)
        .practiceBar(page.title, back: page == .overview ? "Назад" : page == .album || page == .frames ? "К испытанию" : "К значкам",
            id: "season.back", action: back)
        .accessibilityAction(.escape, back)
    }

    @ViewBuilder private func overview(_ board: SeasonBoard) -> some View {
        MayaColumns(spacing: 15) {
            MonthChallenge(board: board)
            Button("К заданиям дня", action: daily).buttonStyle(PracticeButtonStyle(primary: true))
                .accessibilityIdentifier("season.tasks")
            let layout = size >= .xxLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                Button { page = .album } label: {
                    Label("Значки · \(board.badges.compactMap { $0 }.count)/12", systemImage: "medal.fill")
                }.accessibilityIdentifier("season.album")
                Button { page = .frames } label: {
                    Label("Рамки · \(board.awards.compactMap { $0 }.count)/4", systemImage: "person.crop.circle")
                }.accessibilityIdentifier("season.frames")
            }
        } second: {
            track(board)
            VStack(alignment: .leading, spacing: 8) {
                Label("Идея для практики", systemImage: "lightbulb.fill")
                    .font(.headline).foregroundStyle(Color.practiceAccent)
                Text(SeasonCopy.tip(board.month))
            }.practiceCard().accessibilityElement(children: .combine)
            Text("В зачёт идут задания дня, выполненные в сохранённых раундах. За день можно сделать до трёх шагов, даже после лимита XP. Первого числа прогресс месяца начинается заново. Значки и рамки остаются.")
                .font(.callout).foregroundStyle(Color.practiceHint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func track(_ board: SeasonBoard) -> some View {
        let active = board.index
        let stops = board.stops
        let keys = board.months
        let award = board.awards[active]
        let needed = SeasonCalendar.frameTarget
        let current = stops.count >= needed
        let title = "Рамка «\(SeasonCopy.frame(active))»"
        let stack = size >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) :
                                      AnyLayout(HStackLayout(spacing: 10))
        return VStack(alignment: .leading, spacing: 14) {
            stack {
                FramedAvatar(style: memory.shop?.avatar ?? .standard, index: active, side: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text(SeasonCopy.title(active)).font(.title2.bold())
                    Text(SeasonCopy.label(keys[0]) + " — " + SeasonCopy.label(keys[2]).lowercased())
                        .font(.subheadline.bold()).foregroundStyle(Color.practiceHint)
                    Text(title).font(.headline).foregroundStyle(Color.practiceAccent)
                }.fixedSize(horizontal: false, vertical: true)
            }.accessibilityElement(children: .combine)
            stack {
                ForEach(keys, id: \.self) { key in
                    let won = stops.contains { $0 / 100 == key }
                    let now = key == board.day / 100
                    let ended = key < board.day / 100
                    let tint = won ? Color(red: 0.0, green: 0.37, blue: 0.28) : now ? Color.practiceAccent : .practiceHint
                    let text = SeasonCopy.month(key % 100)
                    let label = won ? "Значок получен" : now ? "Сейчас" : ended ? "Завершён" : "Впереди"
                    let symbol = won ? "checkmark.circle.fill" : now ? "target" : ended ? "minus.circle" : "lock.fill"
                    VStack(spacing: 5) {
                        Image(systemName: symbol).font(.title3)
                        Text(text).font(.footnote.bold())
                    }.foregroundStyle(tint).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 10).frame(maxWidth: .infinity)
                    .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(text + ". " + label)
                    .accessibilityIdentifier("season.stop.\(key % 100)")
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                if award != nil {
                    Text("Значков за сезон · \(stops.count) из 3").font(.headline)
                    Label(board.equipped == active ? "Рамка надета" : "Рамка получена", systemImage: "checkmark.seal.fill")
                        .font(.headline).foregroundStyle(Color.practiceAccent)
                    if !current { Text("Рамка осталась у вас с прошлого сезона.") }
                } else {
                    Text("Значков для рамки · \(stops.count) из \(needed)").font(.headline)
                    Text("Получите значки за любые два месяца этого сезона, чтобы открыть рамку для аватара в лиге.")
                    if !board.frameReachable, let key = SeasonCalendar.months(board.season + 1).first {
                        Text("В этом сезоне двух значков уже не собрать. Новый сезон начнётся " +
                             SeasonCopy.date(key * 100 + 1, year: false) + ".")
                            .font(.callout).foregroundStyle(Color.practiceHint)
                    }
                }
            }.fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine).accessibilityIdentifier("season.track")
            Button(award == nil ? "Посмотреть рамки" : "Мои рамки") { page = .frames }
                .accessibilityIdentifier("season.preview")
        }
        .practiceCard()
    }

    @ViewBuilder private func frames(_ board: SeasonBoard) -> some View {
        let generation = memory.generation
        Text("Два значка за сезон откроют рамку для аватара в лиге. Она останется у вас, даже если её снять.")
            .font(.callout).fixedSize(horizontal: false, vertical: true)
        if let feedback {
            Text(feedback).font(.headline).foregroundStyle(Color.practiceAccent)
                .accessibilityIdentifier("season.equipped")
        }
        ForEach(0..<4, id: \.self) { offset in
            let index = (board.index + offset) % 4
            let award = board.awards[index]
            let selected = board.equipped == index
            let label = SeasonCopy.frame(index)
            VStack(alignment: .leading, spacing: 12) {
                let layout = size >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) :
                                                AnyLayout(HStackLayout(spacing: 14))
                layout {
                    FramedAvatar(style: memory.shop?.avatar ?? .standard, index: index, side: 94)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(SeasonCopy.title(index)).font(.headline).foregroundStyle(Color.practiceAccent)
                        Text(label).font(.title2.bold())
                        Text(SeasonCopy.span(index)).font(.subheadline.bold()).foregroundStyle(Color.practiceHint)
                        if let award {
                            Label(selected ? "Надета" : "Получена", systemImage: "checkmark.circle.fill")
                                .font(.headline).foregroundStyle(Color(red: 0.0, green: 0.37, blue: 0.28))
                            Text(SeasonCopy.date(award.second)).font(.subheadline)
                        } else {
                            Label("Закрыта", systemImage: "lock.fill").font(.subheadline.bold())
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("season.frame.\(index)")
                if award != nil {
                    if problem == index {
                        Text("Не удалось сохранить выбор. Попробуйте ещё раз.")
                            .font(.headline).accessibilityIdentifier("season.error")
                    }
                    let action = selected ? "Снять" : "Надеть"
                    Button(problem == index ? "Повторить" : action) {
                        wear(index, board: board, generation: generation)
                    }
                    .buttonStyle(PracticeButtonStyle(primary: !selected))
                    .accessibilityLabel((problem == index ? "Повторить" : action) + " · " + label)
                    .accessibilityIdentifier("season.wear.\(index)")
                }
            }
            .practiceCard()
            .overlay { if selected { RoundedRectangle(cornerRadius: 20).strokeBorder(Color.practiceAccent, lineWidth: 2) } }
        }
    }
}
