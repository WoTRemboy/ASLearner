import SwiftUI

private typealias Vertex = (CGFloat, CGFloat)

private func ink(_ rgb: Int) -> Color {
    Color(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
}

private func polygon(_ points: [Vertex]) -> Path {
    var path = Path()
    path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
    path.closeSubpath()
    return path
}

private extension GraphicsContext {
    mutating func fitBadge(_ size: CGSize) {
        let side = min(size.width, size.height)
        translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
        scaleBy(x: side / 100, y: side / 100)
    }

    func oval(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: Int) {
        fill(Path(ellipseIn: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height)),
             with: .color(ink(color)))
    }
}

struct LeagueShield: View {
    let tier: Int

    var body: some View {
        Canvas { context, size in
            context.fitBadge(size)
            let rim: [Vertex]
            let jewel: [Vertex]
            let colors: [Int]
            switch tier {
            case 1:
                rim = [(50, 5), (94, 20), (84, 67), (50, 94), (16, 67), (6, 20)]
                jewel = [(50, 18), (72, 44), (50, 73), (28, 44)]
                colors = [0xffffff, 0xddeeff, 0x9bb2e1, 0x6479af, 0x2b386b]
            case 2:
                rim = [(50, 3), (69, 22), (94, 10), (84, 67), (50, 95), (16, 67), (6, 10), (31, 22)]
                jewel = [(50, 23), (58, 40), (77, 43), (63, 56), (67, 74),
                         (50, 65), (33, 74), (37, 56), (23, 43), (42, 40)]
                colors = [0xfffaca, 0xffdc55, 0xffa323, 0xb75a12, 0x64314b]
            case 3:
                rim = [(26, 5), (74, 5), (98, 33), (85, 55), (50, 95), (15, 55), (2, 33)]
                jewel = [(31, 22), (69, 22), (81, 39), (50, 73), (19, 39)]
                colors = [0xffffff, 0x92fffa, 0x33c5ff, 0x266acf, 0x233c77]
            default:
                rim = [(13, 12), (87, 12), (87, 50), (77, 76), (50, 93), (23, 76), (13, 50)]
                jewel = [(50, 25), (74, 64), (26, 64)]
                colors = [0xffebc7, 0xffb570, 0xd9773b, 0x9d4229, 0x542539]
            }

            let metal = colors.map(ink)
            let outline = polygon(rim)
            context.fill(outline.offsetBy(dx: 0, dy: 4), with: .color(metal[3]))
            context.fill(outline, with: .linearGradient(
                Gradient(colors: [metal[0], metal[1], metal[2], metal[0], metal[1], metal[2]]),
                startPoint: CGPoint(x: 22, y: 6), endPoint: CGPoint(x: 77, y: 82)))
            let inset = polygon(rim.map { (50 + ($0.0 - 50) * 0.79, 48 + ($0.1 - 48) * 0.78) })
            context.fill(inset, with: .color(metal[4]))
            context.stroke(inset, with: .color(metal[3]), style: StrokeStyle(lineWidth: 2, lineJoin: .round))

            let gem = polygon(jewel)
            context.fill(gem, with: .color(metal[1]))
            let facets = [metal[1], metal[2], metal[0], metal[1], metal[2], metal[0]]
            for i in jewel.indices {
                let triangle = polygon([jewel[i], jewel[(i + 1) % jewel.count], (50, tier == 3 ? 39 : 50)])
                context.fill(triangle, with: .color(facets[i % facets.count]))
            }
            if tier == 3 {
                context.fill(polygon([(31, 22), (69, 22), (60, 39), (40, 39)]), with: .color(metal[0]))
                context.fill(polygon([(40, 39), (60, 39), (50, 73)]), with: .color(metal[1]))
            }
            context.stroke(gem, with: .color(metal[0]), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            let glint = polygon([(16, 5), (19, 16), (29, 19), (19, 22), (16, 33), (13, 22), (3, 19), (13, 16)])
            context.fill(glint, with: .color(.white))
        }.accessibilityHidden(true)
    }
}

struct LeagueAvatar: View {
    let id: Int

    nonisolated static func name(_ id: Int) -> String {
        let names = ["Вы", "Лиса", "Филин", "Заяц", "Кот", "Мишка", "Панда", "Енот", "Коала"]
        return names.indices.contains(id) ? names[id] : "Соперник"
    }

    var body: some View {
        Canvas { context, size in
            context.fitBadge(size)
            let dark = 0x292344
            let cream = 0xfff7de
            let (sky, fur): (Int, Int)
            switch id {
            case 1: (sky, fur) = (0xffe3a8, 0xf47c38)
            case 2: (sky, fur) = (0xd6cdff, 0x785ac1)
            case 3: (sky, fur) = (0xf8c5d9, 0xfffaf5)
            case 4: (sky, fur) = (0xadeae3, 0x2ca99d)
            case 5: (sky, fur) = (0xffc2a0, 0xba6948)
            case 6: (sky, fur) = (0x9fdcbe, 0xffffef)
            case 7: (sky, fur) = (0xace2ff, 0x6c92c0)
            case 8: (sky, fur) = (0xffd892, 0x8f86ad)
            default:
                context.oval(50, 50, 100, 100, 0x534cb5)
                context.oval(50, 38, 32, 32, 0xffffff)
                context.oval(50, 72, 56, 26, 0xffffff)
                return
            }
            context.oval(50, 50, 100, 100, sky)
            for x: CGFloat in [25, 75] {
                switch id {
                case 3:
                    context.oval(x, 32, 21, 53, fur)
                    context.oval(x, 31, 10, 37, 0xfa9bb6)
                case 5, 6, 8:
                    let width: CGFloat = id == 8 ? 38 : 29
                    context.oval(x, 33, width, width, id == 6 ? dark : fur)
                    if id != 6 { context.oval(x, 33, width * 0.58, width * 0.58, 0xffb1a5) }
                default:
                    let sign: CGFloat = x < 50 ? -1 : 1
                    let ear = polygon([(x + 11 * sign, 10), (x + 10 * sign, 53), (x - 16 * sign, 47)])
                    context.fill(ear, with: .color(ink(fur)))
                }
            }

            context.oval(50, 58, 76, 66, fur)
            if id == 7 { context.oval(50, 56, 75, 31, dark) }
            if id != 2 && id != 3 { context.oval(50, 73, id == 1 ? 49 : 32, 25, cream) }
            for x: CGFloat in [34, 66] {
                if id == 6 { context.oval(x, 55, 26, 31, dark) }
                if id == 2 { context.oval(x, 53, 34, 36, cream) }
                if id == 4 { context.oval(x, 55, 19, 22, 0xffe668) }
                context.oval(x, 55, id == 2 ? 17 : 11, id == 2 ? 20 : 14, [6, 7].contains(id) ? 0xffffff : dark)
                context.oval(x - 1, 52, 4, 4, [6, 7].contains(id) ? dark : 0xffffff)
            }
            if id == 2 {
                context.fill(polygon([(42, 67), (58, 67), (50, 78)]), with: .color(ink(0xffb335)))
            } else {
                context.oval(50, 68, id == 8 ? 17 : 12, id == 8 ? 23 : 9, id == 3 ? 0xed759a : dark)
            }
        }.accessibilityHidden(true)
    }
}
