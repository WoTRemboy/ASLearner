import SwiftUI

private func enamel(_ rgb: Int) -> Color {
    Color(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
}

private func panel(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> Path {
    Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius)
}

private func emblem(_ points: [(CGFloat, CGFloat)]) -> Path {
    var path = Path()
    path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
    path.closeSubpath()
    return path
}

private extension GraphicsContext {
    mutating func fitTreasure(_ size: CGSize) {
        let side = min(size.width, size.height)
        translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
        scaleBy(x: side / 100, y: side / 100)
    }

    func glaze(_ path: Path, _ colors: [Int], horizontal: Bool = false) {
        let rect = path.boundingRect
        let end = horizontal ? CGPoint(x: rect.maxX, y: rect.minY) : CGPoint(x: rect.minX, y: rect.maxY)
        fill(path, with: .linearGradient(Gradient(colors: colors.map(enamel)), startPoint: rect.origin, endPoint: end))
    }

    func twinkle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Int) {
        let a = r * 0.26
        let flare = emblem([(0, -r), (a, -a), (r, 0), (a, a), (0, r), (-a, a), (-r, 0), (-a, -a)])
        fill(flare.offsetBy(dx: x, dy: y), with: .color(enamel(color)))
    }
}

struct XPBoostArt: View {
    var body: some View {
        Canvas { c, size in
            c.fitTreasure(size)
            let glass = panel(15, 26, 70, 70, 35)
            c.fill(glass.offsetBy(dx: 0, dy: 2), with: .color(enamel(0x482d9e)))
            c.glaze(panel(37, 4, 26, 18, 5), [0xb64a19, 0xffb740, 0xde7023], horizontal: true)
            c.glaze(panel(33, 15, 34, 25, 4), [0x805aec, 0xe8ecff, 0x805aec], horizontal: true)
            c.glaze(panel(28, 13, 44, 12, 6), [0xfcefff, 0xcf96ff, 0x7644d1])
            c.glaze(glass, [0xb697ff, 0xeafaff, 0xbb80ff, 0x6944d0], horizontal: true)
            var fluid = Path()
            fluid.move(to: CGPoint(x: 21, y: 52))
            fluid.addCurve(to: CGPoint(x: 79, y: 52), control1: CGPoint(x: 39, y: 64), control2: CGPoint(x: 59, y: 38))
            fluid.addCurve(to: CGPoint(x: 21, y: 52), control1: CGPoint(x: 91, y: 103), control2: CGPoint(x: 9, y: 103))
            c.glaze(fluid, [0xf18bff, 0x973aef, 0x4b26b9])
            c.stroke(panel(19, 30, 62, 62, 31), with: .color(.white.opacity(0.6)), lineWidth: 2)
            let bolt = emblem([(50, 36), (68, 36), (54, 55), (68, 55), (39, 85), (46, 64), (32, 64)])
            c.stroke(bolt, with: .color(enamel(0x6933bb)), style: StrokeStyle(lineWidth: 6, lineJoin: .round))
            c.glaze(bolt, [0xfffee3, 0xffea55, 0xffad25])
            c.stroke(bolt, with: .color(.white), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            c.twinkle(23, 42, 10, 0xffffff)
            c.twinkle(84, 24, 11, 0xaa6eff)
            c.twinkle(10, 69, 7, 0xbd77ff)
        }.accessibilityHidden(true)
    }
}

private struct ChestFinish {
    let trim: [Int]
    let paint: [Int]
    let edge: Int

    init(tier: Int) {
        switch tier {
        case 2:
            trim = [0xfdfeff, 0xcbdfff, 0x7187ca]
            paint = [0x9582ff, 0x6645c4, 0x392579]
            edge = 0x241848
        case 3:
            trim = [0xfff7b8, 0xffc72e, 0xd2680f]
            paint = [0xff6c99, 0xc52964, 0x791d48]
            edge = 0x521439
        default:
            trim = [0xffe6b9, 0xf9a55a, 0xbc5427]
            paint = [0x4eefda, 0x099e99, 0x04515f]
            edge = 0x153c4a
        }
    }

    func band(_ c: GraphicsContext, _ path: Path, horizontal: Bool = false) {
        c.stroke(path, with: .color(enamel(edge)), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
        c.glaze(path, trim, horizontal: horizontal)
    }

    func rivet(_ c: GraphicsContext, _ x: CGFloat, _ y: CGFloat) {
        c.fill(panel(x - 2.7, y - 2, 5.4, 5.4, 3), with: .color(enamel(edge)))
        c.glaze(panel(x - 2.6, y - 3, 5.2, 5.2, 3), trim)
    }
}

struct QuestChestArt: View {
    let tier: Int
    let opened: Bool

    var body: some View {
        Canvas { c, size in
            c.fitTreasure(size)
            let finish = ChestFinish(tier: tier)
            c.fill(panel(9, 84, 82, 10, 5), with: .color(enamel(finish.edge).opacity(0.14)))
            if opened {
                finish.band(c, panel(8, 14, 84, 43, 14))
                c.glaze(panel(13, 19, 74, 35, 10), [finish.paint[2], finish.edge])
                c.fill(panel(9, 43, 82, 10, 5), with: .color(enamel(finish.edge)))
                if let prize = c.resolveSymbol(id: 1) {
                    if tier == 2 {
                        c.draw(prize, at: CGPoint(x: 50, y: 26))
                    } else {
                        c.draw(prize, at: CGPoint(x: 63, y: 24))
                        c.draw(prize, at: CGPoint(x: 38, y: 31))
                    }
                }
                c.twinkle(12, 15, 11, 0xffbf27)
                c.twinkle(88, 13, 10, 0xffca21)
                c.twinkle(76, 36, 8, 0xfffbad)
                c.twinkle(28, 22, 6, 0xffffff)
            } else {
                let lid = panel(5, 14, 90, 48, 18)
                c.stroke(lid, with: .color(enamel(finish.edge)), lineWidth: 4)
                c.glaze(lid, finish.paint)
                c.fill(panel(22, 18, 56, 5, 3), with: .color(.white.opacity(0.36)))
                for x: CGFloat in [14, 74] {
                    finish.band(c, panel(x, 15, 12, 43, 5))
                    finish.rivet(c, x + 6, 34)
                }
                let count = min(3, max(1, tier))
                for i in 0..<count {
                    let x = 50 + CGFloat(2 * i - count + 1) * 7
                    c.twinkle(x, 29, count == 1 ? 8 : 6, finish.trim[0])
                }
            }

            let base = panel(8, 48, 84, 40, 9)
            c.stroke(base, with: .color(enamel(finish.edge)), lineWidth: 4)
            c.glaze(base, finish.paint)
            c.fill(panel(10, 55, 80, 4, 2), with: .color(enamel(finish.edge).opacity(0.46)))
            c.fill(panel(11, 76, 78, 7, 3), with: .color(.white.opacity(0.14)))
            for x: CGFloat in [14, 74] {
                finish.band(c, panel(x, 51, 12, 36, 4), horizontal: true)
                finish.rivet(c, x + 6, 63)
                finish.rivet(c, x + 6, 79)
            }
            finish.band(c, panel(4, 45, 92, 10, 4))
            let clasp = emblem([(35, 43), (41, 38), (59, 38), (65, 43), (65, 63), (50, 72), (35, 63)])
            var lock = c
            if opened { lock.translateBy(x: 0, y: 10) }
            finish.band(lock, clasp)
            lock.fill(panel(39, 43, 22, 22, 11), with: .color(enamel(finish.edge)))
            lock.twinkle(50, 54, 10, finish.trim[0])
            c.twinkle(21, 46, 6, 0xffffff)
        } symbols: {
            if opened {
                if tier == 2 {
                    XPBoostArt().frame(width: 52, height: 52).tag(1)
                } else {
                    PracticeCoin().frame(width: 42, height: 42).tag(1)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
