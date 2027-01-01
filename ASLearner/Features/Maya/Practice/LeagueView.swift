import SwiftUI

private func leagueName(_ tier: Int) -> String {
    switch tier {
    case 0: "Бронзовая лига"
    case 1: "Серебряная лига"
    case 2: "Золотая лига"
    default: "Алмазная лига"
    }
}

private func marginText(_ difference: Int) -> String {
    if difference == 0 { return "Ничья" }
    return difference > 0 ? "Вы впереди на \(difference) XP" : "До ничьей · \(-difference) XP"
}

private func zone(_ rank: Int, tier: Int) -> String {
    switch rank {
    case 1...3: tier == 3 ? "В тройке лидеров" : "Повышение"
    case 8...9 where tier > 0: "Понижение"
    default: "Сохранение лиги"
    }
}

struct LeagueEntry: View {
    let board: LeagueBoard?
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        Button(action: action) {
            let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading))
                                                  : AnyLayout(HStackLayout(spacing: 12))
            layout {
                if let board { LeagueShield(tier: board.tier).frame(width: 54, height: 54) }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Лига недели · Симуляция").font(.headline)
                    if let board {
                        Text(board.joined ? "\(board.rank)-е место · \(board.score) XP за неделю" : "Вступить после раунда")
                            .font(.subheadline.bold()).foregroundStyle(Color.practiceAccent)
                    } else {
                        Text("Проверьте дату устройства").font(.subheadline)
                    }
                }
                if !size.isAccessibilitySize {
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Color.practiceAccent)
                }
            }.practiceCard().accessibilityElement(children: .combine)
        }.buttonStyle(.plain).accessibilityIdentifier("league.open")
    }
}

struct LeagueCenter: View {
    let memory: PracticeMemory
    let practice: (PracticeDestination) -> Void
    let leave: () -> Void
    private struct PickerState: Hashable {
        let visit = UUID()
        let monday: Int
        let generation: UUID
    }
    @State private var picker: PickerState?
    @State private var issue: String?
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var size

    private func back() {
        issue = nil
        if picker == nil { leave() } else { picker = nil }
    }

    private func choose(_ opponent: Int?, source: PickerState) {
        guard phase == .active, opponent == nil ? picker == nil : picker == source else { return }
        do {
            try memory.selectOpponent(opponent, monday: source.monday, generation: source.generation)
            issue = nil
            picker = nil
        } catch {
            issue = "Выбор не сохранён. Проверьте дату и повторите попытку."
        }
    }

    var body: some View {
        MayaPage(allowsSplit: picker == nil && memory.experience != nil) {
            VStack(alignment: .leading, spacing: 14) {
                PracticeHeading(picker == nil ? "Лига недели" : "Выберите соперника")
                if memory.experience != nil {
                    TimelineView(.everyMinute) { tick in
                        if let day = ReviewSchedule.day(tick.date, zone: .current), let board = memory.leagueBoard(day: day) {
                            if let picker {
                                choices(board, picker)
                            } else {
                                overview(board, source: PickerState(monday: board.monday, generation: memory.generation))
                            }
                        } else {
                            Text("Проверьте дату устройства. В памяти есть занятия с более поздней датой. Рейтинг приостановлен.")
                                .practiceCard()
                        }
                    }
                } else {
                    Text("Для участия включите память и календарь.")
                }
                Label("Черновик · Без оценки", systemImage: "info.circle").font(.footnote.bold())
                    .foregroundStyle(Color.practiceHint)
            }
        }
        .clipped().buttonStyle(PracticeButtonStyle()).id(picker)
        .practiceBar(picker == nil ? "Лига недели" : "Выберите соперника", back: picker == nil ? "Назад" : "К лиге",
            id: "league.back", action: back)
        .accessibilityAction(.escape, back)
        .alert("Дуэль", isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
            Button("Понятно") { issue = nil }
        } message: { Text(issue ?? "") }
    }

    private func hero(_ board: LeagueBoard) -> some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading))
                                              : AnyLayout(HStackLayout(spacing: 12))
        return VStack(alignment: .leading, spacing: 12) {
            layout {
                LeagueShield(tier: board.tier).frame(width: 78, height: 78)
                VStack(alignment: .leading, spacing: 4) {
                    Text(leagueName(board.tier)).font(.title2.bold())
                    if board.joined {
                        Text("Вы · \(board.rank)-е место").font(.headline)
                    } else {
                        Text("До старта · 1 раунд").font(.headline)
                    }
                    Text("\(board.score) XP за неделю").font(.headline)
                        .foregroundStyle(Color.mayaAmber)
                }
            }
            Divider()
            Text(WeeklyView.range(board.monday)).font(.subheadline.bold())
            if board.joined {
                Text("Сейчас · " + zone(board.rank, tier: board.tier)).font(.subheadline.bold())
            }
        }
        .practiceCard(padding: 18, radius: 26)
        .accessibilityElement(children: .combine).accessibilityIdentifier("league.hero")
    }

    @ViewBuilder private func overview(_ board: LeagueBoard, source: PickerState) -> some View {
        MayaColumns(spacing: 14) {
            hero(board)
            Text("Соперники виртуальные. Результаты видны только на этом устройстве.")
                .foregroundStyle(Color.practiceHint).font(.subheadline)
            if let last = board.last { result(last) }
            if board.joined {
                if let rival = board.rival {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Ваша дуэль", systemImage: "flag.checkered").font(.headline)
                        HStack(spacing: 12) {
                            LeagueAvatar(id: rival.id).frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(LeagueAvatar.name(rival.id) + " · Бот").font(.headline)
                                Text("Вы \(board.score) · Бот \(rival.score) XP").font(.subheadline)
                            }
                        }
                        Text(marginText(board.score - rival.score)).foregroundStyle(Color.practiceAccent).bold()
                        Text("Итог в воскресенье по всем XP недели.").font(.subheadline)
                        Button("Завершить сравнение") { choose(nil, source: source) }.accessibilityIdentifier("league.stop")
                    }.practiceCard()
                } else {
                    Button {
                        guard picker == nil, phase == .active else { return }
                        picker = PickerState(monday: source.monday, generation: source.generation)
                    } label: {
                        Label("Выбрать соперника", systemImage: "flag.checkered")
                    }.buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("league.choose")
                }
            } else {
                Text(board.score == 0 ? "Завершите раунд с сохранением, чтобы войти в рейтинг и выбрать соперника." :
                        "Завершите раунд, чтобы вступить в лигу. Уже заработанные на этой неделе XP тоже войдут в рейтинг.")
            }
            Button("К практике на сегодня") { practice(.today) }
                .buttonStyle(PracticeButtonStyle(primary: !board.joined)).accessibilityIdentifier("league.today")
            Button("Выбрать урок") { practice(.lessons) }.accessibilityIdentifier("league.lessons")
        } second: {
            Text("Рейтинг недели").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text("В рейтинг входят все XP недели, включая удвоение за раунды. При равном счёте место общее.")
                .font(.subheadline).foregroundStyle(Color.practiceHint)
            VStack(spacing: 0) {
                ForEach(board.standings) { row in
                    standing(row, tier: board.tier, selected: row.id == board.opponent)
                }
            }.padding(6).background(.white, in: RoundedRectangle(cornerRadius: 20))
            VStack(alignment: .leading, spacing: 10) {
                Text("Как меняется лига").font(.headline)
                Text("В конце воскресенья места с 1-го по 3-е дают повышение, 8-е и 9-е — понижение. Остальные остаются в своей лиге.")
                HStack(spacing: 4) {
                    ForEach(0..<4, id: \.self) { index in
                        LeagueShield(tier: index).frame(width: 46, height: 46)
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                            .background(index == board.tier ? Color.practiceAccent.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 12))
                    }
                }.accessibilityHidden(true)
                Text("Бронзовая → Серебряная → Золотая → Алмазная. Ниже бронзовой и выше алмазной перейти нельзя.")
                Text("В понедельник рейтинг начинается заново. Пропуск целой недели не меняет лигу. Дуэли и места не дают дополнительных XP.")
            }.font(.subheadline).practiceCard()
        }
    }

    private func standing(_ row: LeagueTable.Row, tier: Int, selected: Bool) -> some View {
        let layout = size >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                                      : AnyLayout(HStackLayout(spacing: 8))
        let name = LeagueAvatar.name(row.id)
        let kind = row.id == 0 ? "" : selected ? " · Бот в дуэли" : " · Бот"
        let target = LeagueRules.destination(tier: tier, rank: row.rank)
        let tint = target > tier ? Color(red: 0, green: 0.4, blue: 0.34) :
                   target < tier ? Color(red: 0.72, green: 0.22, blue: 0.12) : Color.practiceHint
        let status = zone(row.rank, tier: tier)
        let rim = row.id == 0 ? memory.equippedFrame : nil
        let accessory = rim.map { " · Рамка «" + SeasonCopy.frame($0) + "»" } ?? ""
        return layout {
            HStack(spacing: 6) {
                Text("\(row.rank)").font(.headline).frame(minWidth: 18)
                if row.id == 0 {
                    FramedAvatar(style: memory.shop?.avatar ?? .standard, index: rim, side: rim == nil ? 36 : 44)
                } else {
                    LeagueAvatar(id: row.id).frame(width: 36, height: 36)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(name + kind).font(.subheadline.bold())
                Text(status).font(.caption.bold()).foregroundStyle(tint)
                if let rim { Text(SeasonCopy.frame(rim)).font(.caption.bold()).foregroundStyle(Color.practiceAccent) }
            }.fixedSize(horizontal: false, vertical: true)
            if size < .xxLarge { Spacer(minLength: 0) }
            Text("\(row.score) XP").font(.subheadline.bold()).monospacedDigit()
        }
        .padding(.horizontal, 9).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.practiceAccent.opacity(row.id == 0 ? 0.13 : selected ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.rank)-е место. \(name + kind). \(row.score) XP. \(status)\(accessory)")
        .accessibilityIdentifier("league.row.\(row.id)")
    }

    @ViewBuilder private func choices(_ board: LeagueBoard, _ source: PickerState) -> some View {
        if source.monday == board.monday && source.generation == memory.generation && board.joined {
            Text("Дуэль с ботом сравнивает все XP недели, включая уже заработанные. Выберите одного из восьми соперников до конца воскресенья.")
            Text("Ваш счёт · \(board.score) XP").font(.headline)
            ForEach(board.table.rows.filter { $0.id != 0 }) { row in
                Button { choose(row.id, source: source) } label: {
                    HStack {
                        LeagueAvatar(id: row.id).frame(width: 40, height: 40)
                        Text(LeagueAvatar.name(row.id))
                        Spacer()
                        Text("\(row.score) XP").font(.subheadline)
                    }.padding(.horizontal, 4)
                }
                .accessibilityLabel("\(LeagueAvatar.name(row.id)) · Бот · \(row.score) XP")
                .accessibilityIdentifier("league.pick.\(row.id)")
            }
        } else {
            Text("Неделя или профиль изменились. Вернитесь в лигу и заново выберите соперника.")
        }
    }

    @ViewBuilder private func result(_ last: LeagueResult) -> some View {
        if let table = try? last.finalBoard(), let next = try? last.destination() {
            VStack(alignment: .leading, spacing: 7) {
                Text("Итоги последнего участия").font(.headline)
                Text(WeeklyView.range(last.monday)).font(.subheadline)
                Text("\(table.player.rank)-е место · \(last.score) XP").bold()
                Text((next > last.tier ? "Повышение · " : next < last.tier ? "Понижение · " : "Без перехода · ") + leagueName(next))
                    .foregroundStyle(Color.practiceAccent).bold()
                if let rival = table.rows.first(where: { $0.id == last.opponent }) {
                    let outcome = switch LeagueRules.duel(score: last.score, rival: rival.score) {
                    case .win: "Победа"
                    case .loss: "Поражение"
                    case .draw: "Ничья"
                    }
                    Text("Дуэль · \(outcome) · Бот " + LeagueAvatar.name(rival.id) + " · \(rival.score) XP")
                }
            }.practiceCard().accessibilityElement(children: .combine).accessibilityIdentifier("league.result")
        }
    }
}

struct LeagueRecap: View {
    let receipt: LeagueReceipt
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(leagueName(receipt.tier) + " · Симуляция", systemImage: "shield.fill")
                .font(.subheadline.bold()).foregroundStyle(Color.practiceAccent)
            Text("\(receipt.rank)-е место · \(receipt.score) XP за неделю").font(.headline)
            if receipt.climbed > 0 { Text("Предыдущее место · \(receipt.rank + receipt.climbed)").font(.subheadline) }
            if let id = receipt.opponent, let margin = receipt.margin {
                Text("Дуэль с ботом · " + LeagueAvatar.name(id) + " · " + marginText(margin)).font(.subheadline)
            }
        }.accessibilityElement(children: .combine).accessibilityIdentifier("league.receipt")
        Divider()
    }
}
