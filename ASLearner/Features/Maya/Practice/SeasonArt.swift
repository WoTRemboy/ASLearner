import SwiftUI

/// Ribbons sit behind a stamped gold edge. Each face uses a 64-point enamel field.
struct MonthMedal: View {
    let month: Int

    var body: some View {
        Canvas { context, size in
            context.fitMedallion(size)
            let art = MedalArt(context)
            art.mount(month)
            context.translateBy(x: 50, y: 43)
            MedalArt(context).symbol(month)
        }
        .accessibilityHidden(true)
    }
}

/// Draw above a centred avatar sized to 70% of the same square.
struct SeasonRim: View {
    let index: Int

    var body: some View {
        Canvas { context, size in
            context.fitMedallion(size)
            context.translateBy(x: 50, y: 50)
            var ring = Path(CGRect(x: -50, y: -50, width: 100, height: 100))
            ring.addEllipse(in: CGRect(x: -34.5, y: -34.5, width: 69, height: 69))
            context.clip(to: ring, style: FillStyle(eoFill: true))
            MedalArt(context).frame(index)
        }
        .accessibilityHidden(true)
    }
}

private extension GraphicsContext {
    mutating func fitMedallion(_ size: CGSize) {
        let length = min(size.width, size.height)
        translateBy(x: (size.width - length) / 2, y: (size.height - length) / 2)
        scaleBy(x: length / 100, y: length / 100)
    }
}

private struct MedalArt {
    typealias Point = (CGFloat, CGFloat)
    let c: GraphicsContext

    init(_ context: GraphicsContext) { c = context }

    private func tint(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    private func placed(_ x: CGFloat, _ y: CGFloat, angle: Double = 0, scale: CGFloat = 1) -> Self {
        var copy = c
        copy.translateBy(x: x, y: y)
        copy.rotate(by: .degrees(angle))
        copy.scaleBy(x: scale, y: scale)
        return Self(copy)
    }

    private func dot(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat? = nil) -> Path {
        let h = ry ?? rx
        return Path(ellipseIn: CGRect(x: x - rx, y: y - h, width: rx * 2, height: h * 2))
    }

    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }

    private func points(_ vertices: [Point], close: Bool = true) -> Path {
        var path = Path()
        path.addLines(vertices.map { CGPoint(x: $0.0, y: $0.1) })
        if close { path.closeSubpath() }
        return path
    }

    private func paint(_ path: Path, _ color: Int, _ opacity: Double = 1) {
        c.fill(path, with: .color(tint(color).opacity(opacity)))
    }

    private func shine(_ path: Path, _ colors: [Int], diagonal: Bool = false) {
        let b = path.boundingRect
        c.fill(path, with: .linearGradient(Gradient(colors: colors.map(tint)), startPoint: b.origin,
                                           endPoint: CGPoint(x: diagonal ? b.maxX : b.minX, y: b.maxY)))
    }

    private func outline(_ path: Path, _ color: Int, _ width: CGFloat) {
        c.stroke(path, with: .color(tint(color)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private func line(_ vertices: [Point], _ color: Int, _ width: CGFloat) {
        outline(points(vertices, close: false), color, width)
    }

    private func flare(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Int = 0xffffff) {
        let t = r * 0.26
        paint(points([(0, -r), (t, -t), (r, 0), (t, t), (0, r), (-t, t), (-r, 0), (-t, -t)])
            .offsetBy(dx: x, dy: y), color)
    }

    func mount(_ month: Int) {
        let (sky, night, ribbon): (Int, Int, Int)
        switch month {
        case 1: (sky, night, ribbon) = (0x3768e3, 0x231375, 0x2dcbff)
        case 2: (sky, night, ribbon) = (0x6fdcff, 0x1c479c, 0xff4187)
        case 3: (sky, night, ribbon) = (0x36bfe2, 0x103877, 0x38d178)
        case 4: (sky, night, ribbon) = (0xbd96ff, 0x43228f, 0x976bff)
        case 5: (sky, night, ribbon) = (0x47d2b9, 0x075461, 0xff74a2)
        case 6: (sky, night, ribbon) = (0x58d6ff, 0x174db1, 0x2599f2)
        case 7: (sky, night, ribbon) = (0x38dfba, 0x12588a, 0xff4260)
        case 8: (sky, night, ribbon) = (0x84e9fc, 0x127dc1, 0xff794b)
        case 9: (sky, night, ribbon) = (0x9957b6, 0x431655, 0xff6435)
        case 10: (sky, night, ribbon) = (0x47c09b, 0x084c4c, 0xff8b35)
        case 11: (sky, night, ribbon) = (0x7350b9, 0x200e53, 0xa051c9)
        default: (sky, night, ribbon) = (0xf27395, 0x9d1950, 0x16be9f)
        }
        for mirror: CGFloat in [-1, 1] {
            var copy = c
            copy.translateBy(x: 50, y: 0)
            copy.scaleBy(x: mirror, y: 1)
            let band = Self(copy)
            let tail = points([(0, 68), (23, 59), (40, 92), (24, 89), (15, 99)])
            band.shine(tail, [night, ribbon, night], diagonal: true)
            band.paint(points([(10, 73), (29, 72), (40, 92), (24, 89)]), ribbon, 0.68)
            band.line([(30, 80), (34, 87)], 0xffe692, 2)
        }
        paint(dot(50, 46, 40), 0xa74a19)
        shine(dot(50, 43, 41), [0xfff1a2, 0xffb120, 0xd2680e, 0xffde63, 0xe26f0d], diagonal: true)
        shine(dot(50, 43, 39), [0xffffff, 0xffe16b, 0xffb222, 0xfffdb6, 0xffc42e], diagonal: true)
        shine(dot(50, 43, 35.5), [0xbf5c12, 0xffad13, 0xfffcbe])
        paint(dot(50, 43, 33.5), night)
        shine(dot(50, 44, 32.5), [sky, night])
        var gloss = Path()
        gloss.move(to: CGPoint(x: 20, y: 39))
        gloss.addCurve(to: CGPoint(x: 75, y: 28), control1: CGPoint(x: 24, y: 11), control2: CGPoint(x: 58, y: 5))
        gloss.addQuadCurve(to: CGPoint(x: 20, y: 39), control: CGPoint(x: 52, y: 24))
        paint(gloss, 0xffffff, 0.19)
        for x: CGFloat in [13, 87] {
            paint(dot(x, 44, 2.4), 0xd77419)
            shine(dot(x, 43, 2.2), [0xfffbe1, 0xffc731])
        }
        flare(24, 15, 10)
        flare(82, 63, 7, 0xfffdda)
    }

    func symbol(_ month: Int) {
        switch month {
        case 1: crystal()
        case 2: placed(0, 0, angle: -14).mitten()
        case 3: sprout()
        case 4: drop()
        case 5: blossom()
        case 6: sun()
        case 7: placed(0, 0, angle: 10).berry()
        case 8: sail()
        case 9: placed(0, 0, angle: 16).maple()
        case 10: placed(0, 0, angle: 20).acorn()
        case 11: lantern()
        default: fir()
        }
    }

    private func crystal() {
        let cut = points([(0, -28), (18, -13), (18, 11), (0, 27), (-18, 11), (-18, -13)])
        outline(cut, 0xd9ffff, 2)
        shine(cut, [0xffffff, 0x50edff, 0x067bef], diagonal: true)
        paint(points([(-18, -13), (-9, -6), (-9, 8), (-18, 11)]), 0x32c6ff)
        paint(points([(18, -13), (9, -6), (9, 8), (18, 11)]), 0x167de1)
        shine(points([(-9, -6), (0, -13), (9, -6), (9, 8), (0, 14), (-9, 8)]), [0xc9fcff, 0x36b5ff])
        paint(points([(-18, -13), (0, -28), (0, -13), (-9, -6)]), 0xfaffff)
        paint(points([(0, 27), (0, 14), (-9, 8), (-18, 11)]), 0x8ce9ff)
        line([(-9, -6), (0, -13), (9, -6)], 0xffffff, 2)
        flare(-8, -6, 9)
        flare(22, -13, 5)
    }

    private func mitten() {
        var wool = Path()
        wool.move(to: CGPoint(x: -12, y: 16))
        wool.addLine(to: CGPoint(x: -20, y: 1))
        wool.addCurve(to: CGPoint(x: -10, y: -5), control1: CGPoint(x: -25, y: -8), control2: CGPoint(x: -16, y: -14))
        wool.addCurve(to: CGPoint(x: 18, y: -13), control1: CGPoint(x: -12, y: -32), control2: CGPoint(x: 17, y: -33))
        wool.addQuadCurve(to: CGPoint(x: 14, y: 16), control: CGPoint(x: 19, y: 4))
        outline(wool, 0x962051, 3)
        shine(wool, [0xff91a2, 0xff3767, 0xb21758])
        let trim = box(-15, 12, 33, 12, 5)
        outline(trim, 0x6b3a88, 2)
        shine(trim, [0xfffeff, 0xcbdcff])
        for x: CGFloat in [-7, 0, 7] { line([(x, 16), (x, 20)], 0xb0c4f5, 2.5) }
        for i in 0..<3 {
            placed(3, -5, angle: Double(60 * i)).line([(0, -8), (0, 8)], 0xfff6ef, 3.3)
        }
        flare(-17, -15, 5)
    }

    private func sprout() {
        shine(dot(0, 19, 19, 5), [0xedde90, 0x9a4b2c])
        var stem = Path()
        stem.move(to: CGPoint(x: -2, y: 19))
        stem.addQuadCurve(to: CGPoint(x: 10, y: -11), control: CGPoint(x: -6, y: 3))
        outline(stem, 0x135c46, 6)
        outline(stem, 0xb6ed53, 4)
        var leaf = Path()
        leaf.move(to: CGPoint(x: 0, y: 0))
        leaf.addQuadCurve(to: CGPoint(x: 22, y: -22), control: CGPoint(x: -2, y: -24))
        leaf.addQuadCurve(to: CGPoint(x: 0, y: 0), control: CGPoint(x: 23, y: 2))
        for sign: CGFloat in [-1, 1] {
            var copy = c
            copy.translateBy(x: sign == 1 ? 0 : -2, y: sign == 1 ? -1 : 6)
            copy.scaleBy(x: sign, y: sign == 1 ? 1 : 0.75)
            let blade = Self(copy)
            blade.outline(leaf, 0x0f6952, 3)
            blade.shine(leaf, [0xe7ff73, 0x6edf37, 0x169957], diagonal: true)
            blade.line([(1, -1), (14, -14)], 0xeaffae, 2.8)
        }
        flare(-9, -16, 6)
    }

    private func drop() {
        outline(dot(0, 18, 22, 6), 0x9feeff, 2.6)
        var water = Path()
        water.move(to: CGPoint(x: 0, y: -26))
        water.addCurve(to: CGPoint(x: 0, y: 19), control1: CGPoint(x: -7, y: -16), control2: CGPoint(x: -35, y: 18))
        water.addCurve(to: CGPoint(x: 0, y: -26), control1: CGPoint(x: 35, y: 18), control2: CGPoint(x: 7, y: -16))
        outline(water, 0xd5ffff, 3)
        shine(water, [0x98fcff, 0x15cefc, 0x0874dc])
        var reflection = Path()
        reflection.move(to: CGPoint(x: -6, y: -6))
        reflection.addQuadCurve(to: CGPoint(x: -9, y: 6), control: CGPoint(x: -11, y: 0))
        outline(reflection, 0xeeffff, 4)
        flare(15, -13, 6)
    }

    private func blossom() {
        for i in 0..<5 {
            let flower = placed(0, 0, angle: Double(i * 72))
            var petal = Path()
            petal.move(to: .zero)
            petal.addCurve(to: CGPoint(x: 0, y: -23), control1: CGPoint(x: -21, y: -9), control2: CGPoint(x: -11, y: -34))
            petal.addCurve(to: .zero, control1: CGPoint(x: 11, y: -34), control2: CGPoint(x: 21, y: -9))
            flower.outline(petal, 0xc1437b, 2)
            flower.shine(petal, [0xfffff4, 0xffc6de, 0xf26198])
            flower.line([(0, -7), (0, -14)], 0xfff1f0, 2)
        }
        paint(dot(0, 1, 8), 0xc1552f)
        shine(dot(0, 0, 7), [0xfffc95, 0xffad12])
        paint(dot(-2, -2, 2.5), 0xffffdf)
    }

    private func sun() {
        for i in 0..<10 {
            let ray = placed(0, 0, angle: Double(36 * i))
            ray.shine(points([(-4, -18), (0, -28), (4, -18)]), [0xfffd9f, 0xffae00])
        }
        paint(dot(0, 1, 16), 0xda6321)
        shine(dot(0, 0, 16), [0xffffbe, 0xffdc2c, 0xff891b], diagonal: true)
        for x: CGFloat in [-6, 6] { paint(dot(x, -1, 1.7, 2.6), 0x833b23) }
        var smile = Path()
        smile.move(to: CGPoint(x: -4, y: 5))
        smile.addQuadCurve(to: CGPoint(x: 4, y: 5), control: CGPoint(x: 0, y: 10))
        outline(smile, 0x833b23, 2)
    }

    private func berry() {
        var fruit = Path()
        fruit.move(to: CGPoint(x: 0, y: -13))
        fruit.addCurve(to: CGPoint(x: 0, y: 25), control1: CGPoint(x: -34, y: -24), control2: CGPoint(x: -21, y: 21))
        fruit.addCurve(to: CGPoint(x: 0, y: -13), control1: CGPoint(x: 21, y: 21), control2: CGPoint(x: 34, y: -24))
        outline(fruit, 0x9a154f, 3)
        shine(fruit, [0xff9791, 0xff3c4a, 0xb00041], diagonal: true)
        for (x, y): Point in [(-12, -4), (0, -3), (12, -4), (-7, 6), (7, 6), (0, 15)] {
            paint(dot(x, y, 1.9, 2.7), 0xffef90)
        }
        let crown = points([(-19, -9), (-10, -15), (-17, -23), (-3, -19), (1, -27), (5, -18),
                            (17, -23), (11, -14), (19, -10), (5, -12), (0, -7), (-6, -13)])
        outline(crown, 0x17664d, 2.5)
        shine(crown, [0xd7ff76, 0x38c248])
    }

    private func sail() {
        line([(0, -23), (0, 11)], 0x283785, 3)
        shine(points([(-3, -22), (-3, 6), (-23, 6)]), [0xffffff, 0xfff4c0])
        shine(points([(3, -15), (20, 6), (3, 6)]), [0xff9857, 0xec2c4d])
        paint(points([(1, -25), (15, -22), (1, -17)]), 0xf93853)
        let hull = points([(-24, 9), (24, 9), (14, 20), (-11, 20)])
        outline(hull, 0x11488c, 2)
        shine(hull, [0xfffff4, 0xb5e6ff])
        for x: CGFloat in [-8, 0, 8] { paint(dot(x, 14, 1.8), 0x2864a9) }
        line([(-18, 19), (-11, 22), (-4, 19), (3, 22), (10, 19), (17, 21)], 0x6efff5, 3)
        flare(16, -10, 4)
    }

    private func maple() {
        let leaf = points([(0, -27), (6, -15), (12, -19), (10, -3), (19, -12), (20, -6), (28, -7),
                           (24, 3), (27, 6), (12, 14), (15, 20), (0, 17), (-15, 20), (-12, 14),
                           (-27, 6), (-24, 3), (-28, -7), (-20, -6), (-19, -12), (-10, -3),
                           (-12, -19), (-6, -15)])
        line([(0, 9), (0, 26)], 0xffd65e, 4)
        outline(leaf, 0xb13b2e, 2)
        shine(leaf, [0xfffa95, 0xffaa12, 0xfa452b], diagonal: true)
        line([(-14, 0), (0, 14), (14, 0)], 0xffdf68, 2.2)
        line([(0, -12), (0, 17)], 0xffe590, 2.4)
    }

    private func acorn() {
        line([(0, -13), (0, -19), (5, -24)], 0x80432a, 5)
        var nut = Path()
        nut.move(to: CGPoint(x: -17, y: -5))
        nut.addQuadCurve(to: CGPoint(x: 0, y: 26), control: CGPoint(x: -18, y: 19))
        nut.addQuadCurve(to: CGPoint(x: 17, y: -5), control: CGPoint(x: 18, y: 19))
        outline(nut, 0x793321, 2)
        shine(nut, [0xffefa4, 0xf49127, 0xb04a1a], diagonal: true)
        line([(-10, 1), (-9, 8)], 0xffe794, 3.6)
        let cap = box(-21, -16, 42, 15, 7)
        outline(cap, 0x59242a, 3)
        shine(cap, [0xf79b53, 0xa8482a, 0x67302c])
        for x: CGFloat in [-12, -4, 4, 12] { line([(x - 2, -10), (x, -7), (x + 2, -10)], 0xffc68f, 2) }
        flare(-17, -17, 5)
    }

    private func lantern() {
        outline(dot(0, -17, 8), 0xf5af58, 3)
        let glass = box(-14, -10, 28, 27, 5)
        outline(glass, 0xb54d34, 4)
        shine(glass, [0xff8b34, 0xffea48, 0xff9036])
        let lid = points([(-19, -9), (-9, -18), (9, -18), (19, -9)])
        outline(lid, 0x9f3c27, 3)
        shine(lid, [0xffed88, 0xff8120])
        shine(box(-18, 16, 36, 7, 3), [0xffde6f, 0xc44d21])
        var flame = Path()
        flame.move(to: CGPoint(x: 2, y: -7))
        flame.addCurve(to: CGPoint(x: 2, y: 13), control1: CGPoint(x: 3, y: 0), control2: CGPoint(x: 13, y: 13))
        flame.addCurve(to: CGPoint(x: 2, y: -7), control1: CGPoint(x: -11, y: 14), control2: CGPoint(x: -5, y: -1))
        paint(flame, 0xffffe6)
        flare(-22, 2, 5, 0xffe592)
        flare(21, -5, 4)
    }

    private func fir() {
        paint(box(-4, 13, 8, 11, 2), 0x79372c)
        for (y, radius): Point in [(-6, 23), (-14, 18), (-22, 13)] {
            let bough = points([(0, y), (radius, y + radius + 2), (0, y + radius - 1), (-radius, y + radius + 2)])
            outline(bough, 0x075246, 2)
            shine(bough, [0xbcfc9a, 0x11c483, 0x008067], diagonal: true)
            line([(-radius, y + radius + 2), (0, y + radius - 1), (radius, y + radius + 2)], 0xc9fff1, 2)
        }
        paint(dot(5, -2, 2.5), 0xffe04f)
        paint(dot(-7, 4, 2.5), 0xff7266)
        paint(dot(9, 12, 2.5), 0xffda27)
        paint(dot(-11, 14, 2.5), 0xffb07f)
        flare(0, -21, 8, 0xfff390)
        flare(0, -21, 3)
    }

    func frame(_ season: Int) {
        let (light, body, edge): (Int, Int, Int)
        switch season {
        case 0: (light, body, edge) = (0xb9ffff, 0x35b9ff, 0x26479c)
        case 1: (light, body, edge) = (0xceff9a, 0x10ce87, 0x066756)
        case 2: (light, body, edge) = (0xffffad, 0xffb520, 0xc64514)
        default: (light, body, edge) = (0xffdc84, 0xe86832, 0x821e36)
        }
        paint(dot(0, 1, 45), edge)
        shine(dot(0, 0, 44), [light, body, edge, body, light], diagonal: true)
        outline(dot(0, 0, 42), light, 1.6)
        shine(dot(0, 0, 40), [edge, body, edge], diagonal: true)
        shine(dot(0, 0, 37), [0xffeaa0, 0xff9728, 0xfffccc])
        for angle in [0, 90, 180, 270] {
            let trim = placed(0, 0, angle: Double(angle))
            trim.flare(0, -40, 5, light)
            trim.flare(0, -40, 2)
        }
        for angle in [-45, 135] {
            let pos = placed(0, 0, angle: Double(angle))
            let accent = pos.placed(0, -42, angle: Double(-angle), scale: 0.4)
            switch season {
            case 0: accent.crystal()
            case 1: accent.blossom()
            case 2: accent.sun()
            default: accent.placed(0, 0, angle: angle < 0 ? -36 : 120).maple()
            }
            for x: CGFloat in [-13, 13] {
                pos.shine(dot(x, -39, 3.4), [0xfff8b6, 0xff9821])
                pos.paint(dot(x - 1, -40, 1.2), 0xffffff)
            }
        }
    }
}
