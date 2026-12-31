import SwiftUI

extension Color {
    static let freezeInk = Color(red: 0.08, green: 0.31, blue: 0.60)
    static let coinInk = Color(red: 0.48, green: 0.24, blue: 0.04)
}

func coins(_ value: Int) -> String {
    switch value % 100 {
    case 11...14: return "\(value) монет"
    default:
        switch value % 10 {
        case 1: return "\(value) монета"
        case 2...4: return "\(value) монеты"
        default: return "\(value) монет"
        }
    }
}

func frozenDates(_ days: [Int]) -> String {
    let style = Date.FormatStyle(timeZone: .gmt).locale(Locale(identifier: "ru_RU"))
    return days.compactMap(Daybook.date).map {
        $0.formatted(style.day().month(.wide))
    }.joined(separator: " и ")
}

extension ShopItem {
    var title: String {
        switch self {
        case .freeze: "Заморозка серии"
        case .classic: "Классика"
        case .aurora: "Сияние"
        case .sunset: "Закат"
        case .night: "Полночь"
        case .standard: "Обычный"
        case .whale: "Кит"
        case .owlSky: "Сова"
        }
    }
}

struct ShopEntry: View {
    let wallet: ShopState
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let layout = size >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) :
                                      AnyLayout(HStackLayout(spacing: 10))
        Button(action: action) {
            HStack(spacing: 10) {
                layout {
                    HStack(spacing: 8) {
                        PracticeCoin().frame(width: 34, height: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Магазин").font(.subheadline.bold()).foregroundStyle(Color.practiceHint)
                            Text(coins(wallet.balance)).font(.headline).foregroundStyle(Color.coinInk)
                        }
                    }
                    if size < .xxLarge { Spacer(minLength: 0) }
                    HStack(spacing: 4) {
                        Image(systemName: "snowflake")
                        Text("\(wallet.stock) из \(ShopState.capacity)").monospacedDigit()
                    }
                    .font(.subheadline.bold()).foregroundStyle(Color.freezeInk)
                    .padding(.vertical, 6).padding(.horizontal, 9)
                    .background(Color.freezeInk.opacity(0.08), in: Capsule())
                }
                if size >= .xxLarge { Spacer(minLength: 0) }
                Image(systemName: "chevron.right").font(.headline).foregroundStyle(Color.practiceAccent)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 10).padding(.horizontal, 14)
            .background(.white, in: RoundedRectangle(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).stroke(Color.orange.opacity(0.38)) }
        }.buttonStyle(.plain)
        .accessibilityLabel("Магазин. " + coins(wallet.balance) + ". Заморозки · \(wallet.stock) из \(ShopState.capacity)")
        .accessibilityIdentifier("shop.open")
    }
}

struct ShopRecap: View {
    let receipt: ShopReceipt
    var body: some View {
        if receipt.earned > 0 {
            HStack(spacing: 10) {
                PracticeCoin().frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text("+" + coins(receipt.earned)).font(.title2.bold()).foregroundStyle(Color.coinInk)
                    Text(receipt.first && receipt.goal ? "Первый раунд и цель дня" :
                         receipt.first ? "Первый раунд дня" : "Цель дня").font(.subheadline.bold())
                    Text("Баланс после раунда · " + coins(receipt.balance)).font(.subheadline)
                }
            }.accessibilityElement(children: .combine).accessibilityIdentifier("shop.receipt")
        }
        if !receipt.protected.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Label("Серия сохранена", systemImage: "snowflake").font(.headline)
                Text("Без занятия · " + frozenDates(receipt.protected))
                Text("Заморозок использовано · \(receipt.protected.count). Осталось · \(receipt.stock).")
            }.font(.subheadline).foregroundStyle(Color.freezeInk)
             .accessibilityElement(children: .combine).accessibilityIdentifier("shop.protected")
        }
    }
}

struct ShopTile: View {
    let item: ShopItem
    let wallet: ShopState
    private var status: String {
        if wallet.selected(item) { return "Выбрано" }
        if wallet.owns(item) { return "Применить" }
        return coins(item.price)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let theme = item.theme {
                RewardBackdrop(theme: theme).frame(height: 94).clipShape(RoundedRectangle(cornerRadius: 13))
            } else if let avatar = item.avatar {
                RewardAvatar(style: avatar).frame(width: 78, height: 78)
                    .frame(maxWidth: .infinity, minHeight: 94)
                    .background(Color.practiceAccent.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
            }
            Text(item.title).font(.headline).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 4) {
                if wallet.owns(item) {
                    Image(systemName: wallet.selected(item) ? "checkmark.circle.fill" : "arrow.right.circle")
                } else {
                    PracticeCoin().frame(width: 22, height: 22)
                }
                Text(status).font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
            }.foregroundStyle(wallet.owns(item) ? Color.practiceAccent : Color.coinInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(11)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            if wallet.selected(item) { RoundedRectangle(cornerRadius: 18).stroke(Color.practiceAccent, lineWidth: 2) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((item.theme == nil ? "Аватар " : "Фон ") + item.title + ". " + status)
    }
}
