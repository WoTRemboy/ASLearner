import SwiftUI

private func pigment(_ rgb: Int) -> Color {
    Color(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
}

private func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}

private func facet(_ points: [(CGFloat, CGFloat)]) -> Path {
    var path = Path()
    path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
    path.closeSubpath()
    return path
}

private extension GraphicsContext {
    mutating func fitIcon(_ size: CGSize) {
        let side = min(size.width, size.height)
        translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
        scaleBy(x: side / 100, y: side / 100)
    }

    func shade(_ path: Path, _ colors: [Int], _ from: CGPoint, _ to: CGPoint) {
        fill(path, with: .linearGradient(Gradient(colors: colors.map(pigment)), startPoint: from, endPoint: to))
    }

    func glint(_ p: CGPoint, _ r: CGFloat, _ color: Int = 0xffffff) {
        let a = r * 0.24
        let star = facet([(0, -r), (a, -a), (r, 0), (a, a), (0, r), (-a, a), (-r, 0), (-a, -a)])
        fill(star.offsetBy(dx: p.x, dy: p.y), with: .color(pigment(color)))
    }
}

struct PracticeCoin: View {
    var body: some View {
        Canvas { c, size in
            c.fitIcon(size)
            let top = CGPoint(x: 28, y: 6)
            let foot = CGPoint(x: 72, y: 90)
            c.shade(disc(50, 53, 45), [0xfcb234, 0xb54a0b, 0xf79216], CGPoint(x: 8, y: 50), CGPoint(x: 92, y: 50))
            c.shade(disc(50, 47, 45), [0xfff7b5, 0xffd03b, 0xf69508, 0xffe97d, 0xffb210], top, foot)
            c.stroke(disc(50, 47, 45), with: .color(pigment(0xe58f16)), lineWidth: 2)
            c.shade(disc(50, 47, 36), [0xbf5610, 0xe58b0d, 0xffec85], top, foot)
            c.shade(disc(50, 49, 33), [0xffb51a, 0xffda54, 0xf69707], top, foot)
            // The two leaves and the central bud form a single stamped hallmark.
            var mark = facet([(50, 20), (60, 35), (50, 50), (40, 35)])
            mark.move(to: CGPoint(x: 50, y: 72))
            mark.addQuadCurve(to: CGPoint(x: 23, y: 38), control: CGPoint(x: 24, y: 68))
            mark.addQuadCurve(to: CGPoint(x: 50, y: 58), control: CGPoint(x: 40, y: 42))
            mark.addQuadCurve(to: CGPoint(x: 77, y: 38), control: CGPoint(x: 60, y: 42))
            mark.addQuadCurve(to: CGPoint(x: 50, y: 72), control: CGPoint(x: 76, y: 68))
            c.fill(mark.offsetBy(dx: 0, dy: 3), with: .color(pigment(0xfff0a0)))
            c.shade(mark, [0x943511, 0xc35a09], top, foot)
            c.glint(CGPoint(x: 20, y: 17), 15)
            c.glint(CGPoint(x: 84, y: 73), 8, 0xfff7bd)
        }.accessibilityHidden(true)
    }
}

struct FreezeCrystal: View {
    var body: some View {
        Canvas { c, size in
            c.fitIcon(size)
            let hex = facet([(50, 2), (92, 26), (92, 73), (50, 97), (8, 73), (8, 26)])
            c.fill(hex.offsetBy(dx: 0, dy: 3), with: .color(pigment(0x3160ce)))
            c.shade(hex, [0xc9fffe, 0x30ecff, 0x1462e1, 0x9beeff], CGPoint(x: 28, y: 3), CGPoint(x: 70, y: 98))
            c.translateBy(x: 50, y: 49.5)
            let branch = facet([(-2.6, 0), (-2.6, -17), (-12, -23), (-10, -28), (-2.6, -23),
                                (-2.6, -32), (2.6, -32), (2.6, -23), (10, -28), (12, -23), (2.6, -17), (2.6, 0)])
            for i in 0..<6 {
                c.fill(facet([(0, -47), (42, -24), (32, -18), (0, -37)]),
                       with: .color(i.isMultiple(of: 2) ? .white.opacity(0.46) : .blue.opacity(0.25)))
                c.fill(facet([(0, -37), (32, -18.5), (0, 0)]), with: .color(pigment([0x1768db, 0x128bdf, 0x114bb8][i % 3])))
                c.rotate(by: .degrees(60))
            }
            for _ in 0..<6 {
                c.fill(branch, with: .color(.white))
                c.rotate(by: .degrees(60))
            }
            c.fill(disc(0, 0, 9), with: .color(.white))
            c.fill(facet([(0, -6), (5, 0), (0, 6), (-5, 0)]), with: .color(pigment(0x43cdfa)))
            c.glint(CGPoint(x: 36, y: -21), 12)
        }.accessibilityHidden(true)
    }
}

struct RewardAvatar: View {
    let style: RewardAvatarStyle

    var body: some View {
        Group {
            if style == .standard {
                LeagueAvatar(id: 0)
            } else {
                Canvas { c, size in
                    c.fitIcon(size)
                    c.clip(to: disc(50, 50, 50))
                    if style == .whale { whale(c) } else { owl(c) }
                }
            }
        }.accessibilityHidden(true)
    }

    private func whale(_ c: GraphicsContext) {
        c.fill(disc(50, 50, 50), with: .color(pigment(0xbceeff)))
        var body = Path()
        body.move(to: CGPoint(x: 8, y: 61))
        body.addCurve(to: CGPoint(x: 57, y: 40), control1: CGPoint(x: 7, y: 35), control2: CGPoint(x: 35, y: 22))
        body.addCurve(to: CGPoint(x: 80, y: 50), control1: CGPoint(x: 66, y: 47), control2: CGPoint(x: 70, y: 56))
        body.addQuadCurve(to: CGPoint(x: 66, y: 26), control: CGPoint(x: 64, y: 45))
        body.addQuadCurve(to: CGPoint(x: 82, y: 37), control: CGPoint(x: 79, y: 28))
        body.addQuadCurve(to: CGPoint(x: 96, y: 32), control: CGPoint(x: 89, y: 30))
        body.addQuadCurve(to: CGPoint(x: 87, y: 49), control: CGPoint(x: 96, y: 43))
        body.addCurve(to: CGPoint(x: 8, y: 61), control1: CGPoint(x: 83, y: 93), control2: CGPoint(x: 12, y: 98))
        c.shade(body, [0x12caba, 0x0164a0], CGPoint(x: 44, y: 30), CGPoint(x: 44, y: 85))
        var belly = Path()
        belly.move(to: CGPoint(x: 9, y: 65))
        belly.addQuadCurve(to: CGPoint(x: 73, y: 70), control: CGPoint(x: 30, y: 80))
        belly.addCurve(to: CGPoint(x: 9, y: 65), control1: CGPoint(x: 54, y: 91), control2: CGPoint(x: 17, y: 89))
        c.fill(belly, with: .color(pigment(0xdcffff)))
        var smile = Path()
        smile.move(to: CGPoint(x: 13, y: 60))
        smile.addQuadCurve(to: CGPoint(x: 29, y: 59), control: CGPoint(x: 20, y: 71))
        c.stroke(smile, with: .color(pigment(0x082d58)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        c.fill(disc(36, 52, 6), with: .color(pigment(0x082d58)))
        c.fill(disc(35, 50, 2), with: .color(.white))
        c.fill(disc(43, 62, 4), with: .color(pigment(0xffada9)))
        for (x, y, r) in [(31.0, 21.0, 5.0), (44, 14, 6), (52, 24, 3)] {
            c.fill(disc(x, y, r), with: .color(pigment(0x26b3e1)))
        }
    }

    private func owl(_ c: GraphicsContext) {
        c.fill(disc(50, 50, 50), with: .color(pigment(0xe4d3ff)))
        c.shade(disc(50, 62, 42), [0x845ddb, 0x39286e], CGPoint(x: 50, y: 21), CGPoint(x: 50, y: 87))
        c.fill(disc(50, 96, 25), with: .color(pigment(0xa87bec)))
        for x: CGFloat in [33, 67] {
            c.fill(disc(x, 53, 21), with: .color(pigment(0xffdec5)))
            c.fill(disc(x, 53, 15), with: .color(pigment(0xfd973c)))
            c.fill(disc(x, 53, 11), with: .color(pigment(0x221546)))
            c.fill(disc(x - 3, 49, 4), with: .color(.white))
        }
        c.fill(facet([(42, 64), (50, 59), (58, 64), (50, 75)]), with: .color(pigment(0xffb433)))
        c.glint(CGPoint(x: 50, y: 28), 12, 0xffed8b)
        c.glint(CGPoint(x: 20, y: 20), 7)
        c.glint(CGPoint(x: 80, y: 20), 7)
    }
}

struct RewardBackdrop: View {
    let theme: RewardTheme

    var body: some View {
        Group {
            if theme == .classic {
                LinearGradient(colors: [.practiceAccent, Color(red: 0.31, green: 0.18, blue: 0.54)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            } else {
                Canvas { context, size in
                    let scene = Scenery(size: size)
                    switch theme {
                    case .classic: break
                    case .aurora: scene.aurora(context)
                    case .sunset: scene.sunset(context)
                    case .night: scene.night(context)
                    }
                }
                .overlay {
                    LinearGradient(colors: [Color.black.opacity(0.46), Color.black.opacity(0.36), .clear, .clear],
                                   startPoint: .leading, endPoint: .trailing)
                }
            }
        }.accessibilityHidden(true)
    }
}

/// Terrain follows the card, while the moon, stars and sun stay circular at any aspect ratio.
private struct Scenery {
    let size: CGSize
    var unit: CGFloat { min(size.width, size.height) / 100 }
    var sky: Path { Path(CGRect(origin: .zero, size: size)) }

    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: size.width * x / 100, y: size.height * y / 100)
    }

    func layer(_ points: [(CGFloat, CGFloat)]) -> Path {
        facet(points.map { ($0.0 * size.width / 100, $0.1 * size.height / 100) })
    }

    func stars(_ c: GraphicsContext, color: Int) {
        for i in 1...57 {
            let point = p(CGFloat((i * 43) % 101), CGFloat((i * i * 17 + i) % 73))
            if i.isMultiple(of: 11) {
                c.glint(point, 3 * unit, color)
            } else {
                c.fill(disc(point.x, point.y, unit * (i.isMultiple(of: 3) ? 0.7 : 0.4)), with: .color(pigment(color)))
            }
        }
    }

    func aurora(_ c: GraphicsContext) {
        c.shade(sky, [0x110c37, 0x142960, 0x126364], p(50, 0), p(50, 75))
        stars(c, color: 0x376a87)
        for i in 0...1 {
            let offset: CGFloat = i == 0 ? -16 : 0
            var curtain = Path()
            curtain.move(to: p(0, 60 + offset))
            curtain.addCurve(to: p(66, 22 + offset), control1: p(23, 80 + offset), control2: p(45, 4 + offset))
            curtain.addCurve(to: p(103, 6 + offset), control1: p(81, 32 + offset), control2: p(90, 52 + offset))
            curtain.addLine(to: p(112, -30))
            curtain.addLine(to: p(0, -30))
            let light = pigment(i == 0 ? 0x5857b1 : 0x1b7065)
            c.fill(curtain, with: .linearGradient(Gradient(colors: [.clear, light]), startPoint: p(67, offset - 8),
                                                  endPoint: p(68, 38 + offset)))
            c.stroke(curtain, with: .color(light), lineWidth: 1.4 * unit)
        }
        c.fill(layer([(0, 51), (15, 70), (38, 48), (57, 68), (67, 46), (83, 71), (100, 42), (100, 100), (0, 100)]),
               with: .color(pigment(0x1c3d61)))
        c.fill(layer([(37, 100), (57, 74), (63, 77), (81, 42), (93, 66), (100, 60), (100, 100)]),
               with: .color(pigment(0x101b42)))
        c.fill(layer([(63, 77), (81, 42), (76, 62), (77, 65), (70, 89)]), with: .color(pigment(0x205274)))
        c.fill(layer([(72, 60), (81, 42), (88, 56), (81, 51), (79, 56), (78, 53)]), with: .color(pigment(0x376a87)))
        c.fill(layer([(0, 70), (42, 85), (62, 80), (76, 91), (100, 72), (100, 100), (0, 100)]),
               with: .color(pigment(0x081433)))
    }

    func sunset(_ c: GraphicsContext) {
        c.shade(sky, [0x240f38, 0x581744, 0x7a2339], p(50, 0), p(50, 63))
        let sun = p(81, 50)
        c.shade(disc(sun.x, sun.y, 16 * unit), [0x805d32, 0xaa4412], p(81, 33), p(81, 65))
        c.fill(layer([(54, 23), (84, 29), (72, 24), (61, 22)]), with: .color(pigment(0x87304b)))
        c.fill(layer([(86, 43), (100, 37), (100, 42)]), with: .color(pigment(0x952d44)))
        let sea = layer([(0, 61), (100, 61), (100, 100), (0, 100)])
        c.shade(sea, [0x702546, 0x31163f, 0x180f34], p(50, 61), p(50, 100))
        for i in 0..<10 {
            let x = sun.x + CGFloat((i * 7) % 13 - 6) * unit
            let y = p(0, 63 + CGFloat(i * 3)).y
            let half = CGFloat(16 - i) * unit
            let ripple = facet([(x - half, y), (x, y - unit), (x + half, y), (x, y + unit)])
            c.fill(ripple, with: .color(pigment(i < 4 ? 0xa04c26 : 0x8e3452)))
        }
        c.fill(layer([(0, 45), (27, 52), (39, 47), (49, 58), (58, 56), (70, 63), (0, 63)]),
               with: .color(pigment(0x452043)))
        c.fill(layer([(100, 65), (96, 69), (93, 77), (86, 80), (79, 90), (59, 100), (100, 100)]),
               with: .color(pigment(0x1c1033)))
        for (x, y) in [(63.0, 38.0), (57, 30), (54, 40)] {
            var bird = Path()
            bird.move(to: p(x - 3, y))
            bird.addQuadCurve(to: p(x, y + 2), control: p(x - 1, y))
            bird.addQuadCurve(to: p(x + 3, y - 1), control: p(x + 1, y - 1))
            c.stroke(bird, with: .color(pigment(0x2b133c)), lineWidth: 1.1 * unit)
        }
    }

    func night(_ c: GraphicsContext) {
        c.shade(sky, [0x080d2f, 0x272063, 0x523477], p(50, 0), p(50, 87))
        let center = p(81, 34)
        c.fill(sky, with: .radialGradient(Gradient(colors: [pigment(0x352975), .clear]), center: center,
                                           startRadius: 0, endRadius: unit * 46))
        stars(c, color: 0x5857b1)
        let r = unit * 15
        var moon = Path()
        moon.addArc(center: center, radius: r, startAngle: .degrees(10), endAngle: .degrees(260), clockwise: false)
        moon.addQuadCurve(to: CGPoint(x: center.x + 0.985 * r, y: center.y + 0.174 * r),
                          control: CGPoint(x: center.x - 0.4 * r, y: center.y + 0.35 * r))
        c.shade(moon, [0x645a93, 0x6554ae], p(81, 18), p(81, 50))
        c.glint(p(86, 27), unit * 5, 0x805d32)
        c.glint(p(60, 42), unit * 4, 0x6554ae)
        c.fill(layer([(0, 76), (20, 53), (50, 80), (69, 62), (77, 67), (97, 51), (100, 53), (100, 100), (0, 100)]),
               with: .color(pigment(0x231744)))
        c.fill(layer([(0, 74), (49, 90), (72, 83), (100, 68), (100, 100), (0, 100)]), with: .color(pigment(0x101331)))
        for i in 1...16 {
            let x = CGFloat(52 + 3 * i)
            let y = 100 - (x - 52) * 0.6
            let height = CGFloat(10 + i * 9 % 14)
            c.fill(layer([(x, y - height), (x - 2.5, y + 3), (x + 2.5, y + 3)]), with: .color(pigment(0x101331)))
        }
    }
}
