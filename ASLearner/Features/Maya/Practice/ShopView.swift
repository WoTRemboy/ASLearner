import SwiftUI

struct ShopCenter: View {
    let memory: PracticeMemory
    let practice: (PracticeDestination) -> Void
    let leave: () -> Void

    // A quote authorizes one specific intent against exactly the displayed snapshot.
    private struct Quote {
        let id = UUID()
        let item: ShopItem
        let generation: UUID
        let day: Int
    }
    @State private var quote: Quote?
    @State private var inventory = false
    @State private var notice: String?
    @State private var problem = false
    @State private var details = false
    @State private var quests = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var size

    private var stack: AnyLayout {
        size >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) :
                           AnyLayout(HStackLayout(spacing: 12))
    }

    private func back() {
        if quote != nil {
            quote = nil
            problem = false
        } else {
            leave()
        }
    }

    private func inspect(_ item: ShopItem, day: Int) {
        guard phase == .active, quote == nil else { return }
        notice = nil
        problem = false
        quote = Quote(item: item, generation: memory.generation, day: day)
    }

    private func confirm(_ action: ShopAction, source: Quote) {
        guard phase == .active, source.id == quote?.id else { return }
        do {
            try memory.transact(action, displayedDay: source.day, generation: source.generation)
            switch action {
            case .buy(.freeze): notice = "Заморозка в запасе. Списано " + coins(source.item.price) + "."
            case .buy: notice = "«\(source.item.title)» куплено и выбрано. Списано " + coins(source.item.price) + "."
            case .apply: notice = "Выбрано «\(source.item.title)». Без списания монет."
            }
            problem = false
            quote = nil
        } catch {
            problem = true
        }
    }

    var body: some View {
        if quests {
            QuestCenter(memory: memory, practice: practice) { quests = false }
        } else {
            content
        }
    }

    private var content: some View {
        MayaPage(allowsSplit: quote == nil && memory.shop != nil) {
            VStack(alignment: .leading, spacing: 15) {
                PracticeHeading(quote?.item.title ?? "Магазин")
                if let wallet = memory.shop, let book = memory.history?.book {
                    TimelineView(.everyMinute) { tick in
                        if let day = ReviewSchedule.day(tick.date, zone: .current) {
                            if let quote {
                                detail(quote, wallet: wallet, book: book, today: day)
                            } else {
                                storefront(wallet, book: book, day: day)
                            }
                        }
                    }
                } else {
                    Text("Для магазина нужны память и календарь практики.")
                }
                Label("Черновик · Без оценки", systemImage: "info.circle")
                    .font(.footnote.bold()).foregroundStyle(Color.practiceHint)
            }
        }
        .clipped().buttonStyle(PracticeButtonStyle()).id(quote?.id)
        .practiceBar(quote?.item.title ?? "Магазин", back: quote == nil ? "Назад" : "В магазин",
            id: "shop.back", action: back)
        .accessibilityAction(.escape, back)
    }

    @ViewBuilder private func storefront(_ wallet: ShopState, book: Daybook, day: Int) -> some View {
        MayaColumns(spacing: 15) {
            if let notice {
                Label(notice, systemImage: "checkmark.circle.fill").font(.headline)
                    .foregroundStyle(Color.practiceAccent).accessibilityIdentifier("shop.success")
            }
            purse(wallet)
            if !wallet.canAct(on: day, book: book) {
                Label("В памяти есть более поздняя запись. Проверьте дату устройства.", systemImage: "clock")
            }
        } second: {
            let tabs = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
            tabs {
                tab(false, "Витрина")
                tab(true, "Мои вещи")
            }
            .padding(4).background(Color.practiceAccent.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))

            Button { inspect(.freeze, day: day) } label: {
                freezeCard(wallet, book: book, day: day)
            }.buttonStyle(.plain).accessibilityIdentifier("shop.item.freeze")
            catalog("Фоны для цели", items: ShopItem.allCases.filter { $0.theme != nil }, wallet: wallet, day: day)
            catalog("Аватары для лиги", items: ShopItem.allCases.filter { $0.avatar != nil }, wallet: wallet, day: day)
            Text("Всё хранится в памяти практики этого устройства. Монеты нельзя купить за деньги или обменять на XP.")
                .font(.footnote).foregroundStyle(Color.practiceHint)
        }
    }

    private func tab(_ mine: Bool, _ title: String) -> some View {
        Button {
            inventory = mine
            notice = nil
        } label: {
            Text(title).font(.headline).foregroundStyle(mine == inventory ? .white : Color.practiceAccent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(mine == inventory ? Color.practiceAccent : .clear, in: RoundedRectangle(cornerRadius: 13))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(mine == inventory ? .isSelected : [])
        .accessibilityIdentifier(mine ? "shop.mine" : "shop.browse")
    }

    private func purse(_ wallet: ShopState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            stack {
                PracticeCoin().frame(width: 62, height: 62)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ваш баланс").font(.subheadline.bold())
                    Text(coins(wallet.balance)).font(.title.bold()).monospacedDigit()
                }
            }.foregroundStyle(Color.coinInk).accessibilityElement(children: .combine)
             .accessibilityIdentifier("shop.balance")
            Button { details.toggle() } label: {
                HStack(spacing: 12) {
                    Text("Как получить монеты").multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: details ? "chevron.up" : "chevron.down")
                        .accessibilityHidden(true)
                }
                .font(.headline).foregroundStyle(Color.coinInk)
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(details ? "Правила показаны" : "Правила скрыты")
            .accessibilityIdentifier("shop.rules")
            if details {
                VStack(alignment: .leading, spacing: 7) {
                    Text("+5 за первый сохранённый раунд дня.")
                    Text("+5 за выполнение цели дня.")
                    Text("Если цель — один раунд, вы получите сразу 10 монет.")
                    Text("Ещё 2 монеты в бронзовом сундуке и 3 в золотом. Всего до 15 монет в день.")
                    Divider()
                    Text("Получено · " + coins(wallet.earned))
                    if wallet.chestBonus > 0 {
                        Text("Из них в сундуках · " + coins(wallet.chestBonus))
                    }
                    Text("Потрачено · " + coins(wallet.spent))
                }.font(.subheadline).foregroundStyle(Color.coinInk)
                 .frame(maxWidth: .infinity, alignment: .leading)
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
         .background(LinearGradient(colors: [Color(red: 1, green: 0.97, blue: 0.86),
                                            Color(red: 1, green: 0.89, blue: 0.65)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing),
                     in: RoundedRectangle(cornerRadius: 20))
    }

    private func freezeCard(_ wallet: ShopState, book: Daybook, day: Int) -> some View {
        let full = wallet.stock == ShopState.capacity
        let pending = wallet.pending(book: book, day: day)
        return VStack(alignment: .leading, spacing: 10) {
            stack {
                FreezeCrystal().frame(width: 65, height: 65)
                VStack(alignment: .leading, spacing: 4) {
                    Text(ShopItem.freeze.title).font(.title3.bold())
                    Text("В запасе · \(wallet.stock) из \(ShopState.capacity)").font(.subheadline.bold())
                }
            }.foregroundStyle(Color.freezeInk)
            if !pending.isEmpty {
                Text("Завершите раунд сегодня, чтобы защитить " + frozenDates(pending) + ".").font(.subheadline.bold())
            } else if !wallet.armed {
                Text("Защита возобновится после сохранённого раунда.").font(.subheadline)
            } else {
                Text("Одна заморозка сохраняет серию за один пропущенный день.").font(.subheadline)
            }
            HStack(spacing: 6) {
                if !full { PracticeCoin().frame(width: 23, height: 23) }
                Text(full ? "Запас полон" : coins(ShopItem.freeze.price)).font(.headline)
                Spacer()
                Image(systemName: "chevron.right")
            }.foregroundStyle(full ? Color.freezeInk : Color.coinInk)
        }.fixedSize(horizontal: false, vertical: true)
         .frame(maxWidth: .infinity, alignment: .leading).padding(16)
         .background(Color(red: 0.89, green: 0.96, blue: 1), in: RoundedRectangle(cornerRadius: 20))
         .overlay { RoundedRectangle(cornerRadius: 20).stroke(Color.freezeInk.opacity(0.18)) }
         .accessibilityElement(children: .combine)
    }

    private func catalog(_ title: String, items: [ShopItem], wallet: ShopState, day: Int) -> some View {
        let visible = items.filter { inventory ? wallet.owns($0) : $0.price > 0 }
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: size >= .xxLarge ? 1 : 2)
        return VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(visible) { item in
                    Button { inspect(item, day: day) } label: {
                        ShopTile(item: item, wallet: wallet)
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("shop.item." + item.id)
                }
            }
        }
    }

    private func earningHint(book: Daybook, today: Int) -> String {
        guard let row = book.days.first(where: { $0.id == today }) else {
            return "Получите 5 монет за первый раунд дня и ещё 5 за выполнение цели."
        }
        guard let goal = row.goal else {
            return "За сегодня уже есть запись без цели. Монеты за практику можно заработать завтра."
        }
        if row.reached {
            return "Цель дня уже выполнена. Новые монеты за практику будут завтра."
        }
        let remaining = goal - row.rounds
        return (remaining == 1 ? "До цели остался один раунд." : "До цели осталось два раунда.") +
            " Выполните её сегодня и получите 5 монет."
    }

    @ViewBuilder private func detail(_ source: Quote, wallet: ShopState, book: Daybook, today: Int) -> some View {
        let item = source.item
        let owned = wallet.owns(item)
        let price = owned ? 0 : item.price
        preview(item, wallet: wallet)
        if source.generation != memory.generation || source.day != today || !wallet.canAct(on: today, book: book) {
            Text("Данные или дата изменились. Проверьте дату и откройте товар заново.").bold()
        } else if item == .freeze && wallet.stock == ShopState.capacity {
            Label("Запас полон. Дополнительные заморозки пока не нужны.", systemImage: "checkmark.circle.fill")
                .font(.headline).foregroundStyle(Color.freezeInk).accessibilityIdentifier("shop.full")
        } else if wallet.selected(item) {
            Label("Уже выбрано", systemImage: "checkmark.circle.fill").font(.headline)
                .foregroundStyle(Color.practiceAccent).accessibilityIdentifier("shop.selected")
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Баланс · " + coins(wallet.balance))
                Text(owned ? "Смена оформления бесплатна" : "Цена · " + coins(price))
                if wallet.balance >= price {
                    Divider()
                    Text("Останется · " + coins(wallet.balance - price)).bold().accessibilityIdentifier("shop.after")
                } else {
                    Text("Не хватает " + coins(price - wallet.balance)).bold().accessibilityIdentifier("shop.missing")
                }
            }.practiceCard()
            if wallet.balance >= price {
                if problem {
                    Text("Сохранить не удалось. Монеты не списаны. Попробуйте ещё раз.").bold()
                }
                Button(owned ? "Применить бесплатно" : "Купить за " + coins(price)) {
                    confirm(owned ? .apply(item) : .buy(item), source: source)
                }.buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("shop.confirm")
            } else {
                Text(earningHint(book: book, today: today)).font(.subheadline)
                    .accessibilityIdentifier("shop.earningHint")
                Button("Проверить сундуки дня") {
                    back()
                    quests = true
                }.accessibilityIdentifier("shop.quests")
                Button("К практике на сегодня") { practice(.today) }
                    .buttonStyle(PracticeButtonStyle(primary: true)).accessibilityIdentifier("shop.practice")
                Button("Выбрать урок") { practice(.lessons) }.accessibilityIdentifier("shop.lessons")
            }
        }
        Button("Закрыть", action: back).accessibilityIdentifier("shop.cancel")
    }

    @ViewBuilder private func preview(_ item: ShopItem, wallet: ShopState) -> some View {
        if let theme = item.theme {
            VStack(alignment: .leading, spacing: 35) {
                Label("Цель на сегодня", systemImage: "target").font(.headline)
                Text(item.title).font(.title2.bold())
            }.foregroundStyle(.white).padding(18).frame(maxWidth: .infinity, alignment: .leading)
             .background { RewardBackdrop(theme: theme).clipShape(RoundedRectangle(cornerRadius: 20)) }
            Text("Фон для карточки цели. " + cosmeticHint(item, wallet))
        } else if let avatar = item.avatar {
            RewardAvatar(style: avatar).frame(width: 108, height: 108).frame(maxWidth: .infinity)
            Text("Аватар рядом с вашим местом в лиге. " + cosmeticHint(item, wallet))
        } else {
            stack {
                FreezeCrystal().frame(width: 82, height: 82)
                Text("В запасе · \(wallet.stock) из \(ShopState.capacity)").font(.title3.bold())
            }.foregroundStyle(Color.freezeInk).practiceCard()
            Text("Купите заморозку до конца дня пропуска. При сохранении следующего раунда спишется по одной заморозке за каждый пропущенный день.")
            Text("Если запаса не хватит на весь перерыв, серия начнётся заново, а заморозки останутся. Пропуски не дают дней практики, монет или XP.")
                .font(.subheadline).foregroundStyle(Color.practiceHint)
            if !wallet.armed {
                Text("После паузы защита начнёт действовать с нового сохранённого раунда.").bold()
            }
        }
    }

    private func cosmeticHint(_ item: ShopItem, _ wallet: ShopState) -> String {
        wallet.owns(item) ? "Можно менять бесплатно." :
            "Применится сразу после покупки и останется в разделе «Мои вещи»."
    }
}
