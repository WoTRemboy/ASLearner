import Foundation

nonisolated struct MotionPoint: Equatable, Sendable {
    let x: Double
    let y: Double
}

/// Unfitted features for one ordered prefix on the finalized 25 Hz grid.
/// A nil slot or point remains missing. Only the identity blocks use NaN masks.
nonisolated struct MotionFeatures: Sendable {
    let positions: [Double?]
    let extent: Double
    let roughness: Double
    let blocks: [[Double]]?
    let ending: [Double]?
    let resumed: Bool
    let ticks: Int

    enum Failure: Error { case invalidPrefix }

    static func extract(_ frames: [[MotionPoint?]?]) throws -> MotionFeatures? {
        guard frames.count <= 256 else { throw Failure.invalidPrefix }
        let points = try frames.map { frame -> [XY] in
            guard let frame else { return Array(repeating: .missing, count: 59) }
            guard frame.count == 59 else { throw Failure.invalidPrefix }
            return try frame.map { point in
                guard let point else { return .missing }
                guard (0...1).contains(point.x), (0...1).contains(point.y) else {
                    throw Failure.invalidPrefix
                }
                return XY(point.x, point.y)
            }
        }
        guard points.count >= 9 else { return nil }
        let clip = Prefix(points)
        guard let descriptor = clip.descriptor() else { return nil }
        let body = points.map { row in row.map { ($0 - clip.center) / clip.scale } }
        return MotionFeatures(
            positions: descriptor.values, extent: descriptor.extent, roughness: descriptor.roughness,
            blocks: clip.identity(body), ending: clip.endpoint(body),
            resumed: clip.hasRestart(), ticks: points.count
        )
    }
}

private typealias XY = SIMD2<Double>

private nonisolated extension SIMD2 where Scalar == Double {
    static var missing: Self { Self(repeating: .nan) }
    var seen: Bool { x.isFinite && y.isFinite }
    var length2D: Double { (x * x + y * y).squareRoot() }
    var pair: [Double] { [x, y] }

    func clipped(_ limit: Double) -> Self {
        guard seen else { return .missing }
        return Self(Swift.min(limit, Swift.max(-limit, x)), Swift.min(limit, Swift.max(-limit, y)))
    }
}

private nonisolated struct Prefix {
    let points: [[XY]]
    let center: XY
    let scale: Double
    let tips = [4, 8, 12, 16, 20]
    let bases = [5, 9, 13, 17]

    init(_ points: [[XY]]) {
        self.points = points
        let valid = points.filter { ($0[44] - $0[47]).length2D >= 0.05 }
        let mids = valid.map { ($0[44] + $0[47]) / 2 }
        center = valid.isEmpty ? XY(repeating: 0.5) : XY(
            Self.median(mids.map { $0.x }), Self.median(mids.map { $0.y })
        )
        scale = valid.isEmpty ? 0.4 : Self.median(valid.map { ($0[44] - $0[47]).length2D })
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let n = sorted.count
        return (sorted[(n - 1) / 2] + sorted[n / 2]) / 2
    }

    func mean(_ values: [Double]) -> Double {
        let observed = values.filter { $0.isFinite }
        return observed.isEmpty ? .nan : observed.reduce(0, +) / Double(observed.count)
    }

    func centroid(_ points: [XY]) -> XY {
        let observed = points.filter { $0.seen }
        return observed.isEmpty ? .missing : observed.reduce(.zero, +) / Double(observed.count)
    }

    // MARK: KAN-101 admission

    func descriptor() -> (values: [Double?], extent: Double, roughness: Double)? {
        var longest = 0
        var travel = 0.0
        var pairs = 0
        var runs = Array(repeating: 0, count: 42)
        for i in 1..<points.count {
            for j in 0..<42 {
                let d = points[i][j] - points[i - 1][j]
                guard d.seen else { runs[j] = 0; continue }
                travel += hypot(d.x, d.y)
                pairs += 1
                runs[j] += 1
                longest = max(longest, runs[j])
            }
        }
        guard longest >= 8, points.contains(where: { $0[0].seen || $0[21].seen }) else { return nil }
        var extent = 0.0
        for j in 0..<42 {
            let track = points.map { $0[j] }.filter { $0.seen }
            guard track.count > 1 else { continue }
            let x = track.map { $0.x }
            let y = track.map { $0.y }
            extent = max(extent, hypot(x.max()! - x.min()!, y.max()! - y.min()!))
        }

        var values = [Double?]()
        for bin in 0..<6 {
            let slots = points.indices.filter { $0 * 6 / points.count == bin }
            for side in [0, 21] {
                var rows = [[Double]]()
                for i in slots where points[i][side].seen {
                    let p = points[i]
                    let wrist = p[side]
                    let distances = bases.compactMap { j -> Double? in
                        let v = p[side + j] - wrist
                        return v.seen ? hypot(v.x, v.y) : nil
                    }
                    let unit = distances.isEmpty ? 0.2 * scale : max(0.045 * scale, Self.median(distances))
                    var row = ((wrist - center) / scale).clipped(2).pair
                    for tip in tips {
                        row += ((p[side + tip] - wrist) / unit).clipped(2).pair
                    }
                    let previous = i > 0 ? points[i - 1][side] : .missing
                    row += ((wrist - previous) * 8 / scale).clipped(2).pair
                    rows.append(row)
                }
                values.append(Double(rows.count) / Double(max(1, slots.count)))
                for j in 0..<14 {
                    let m = mean(rows.map { $0[j] })
                    values.append(m.isFinite ? m : nil)
                }
            }
        }
        return (values, extent / scale, travel / Double(pairs) / max(extent, 1e-9))
    }

    // MARK: KAN-142 identity

    /// One temporal bin per row of the output. Missing joints contribute no mass.
    func pool(_ rows: [[Double]], _ levels: [Int]) -> [Double] {
        var result = [Double]()
        for count in levels {
            for bin in 0..<count {
                var sum = Array(repeating: 0.0, count: rows[0].count)
                var mass = sum
                for (i, row) in rows.enumerated() {
                    let t = (Double(i) + 0.5) / Double(rows.count)
                    let weight = count == 1 ? 1 : 1 - abs(t * Double(count) - Double(bin) - 0.5)
                    guard weight > 0 else { continue }
                    for j in row.indices where row[j].isFinite {
                        sum[j] += weight * row[j]
                        mass[j] += weight
                    }
                }
                for j in sum.indices {
                    result.append(mass[j] > 0.1 ? sum[j] / mass[j] : .nan)
                }
            }
        }
        return result
    }

    func summary(_ rows: [[Double]]) -> [Double] {
        var means = [Double](), spread = [Double](), low = [Double](), high = [Double]()
        for j in rows[0].indices {
            let column = rows.map { $0[j] }.filter { $0.isFinite }
            let m = mean(column)
            means.append(m)
            spread.append(mean(column.map { ($0 - m) * ($0 - m) }).squareRoot())
            low.append(column.min() ?? .nan)
            high.append(column.max() ?? .nan)
        }
        return means + spread + low + high
    }

    func identity(_ body: [[XY]]) -> [[Double]] {
        var paths = [[Double]](), relative = [[Double]](), motion = [[Double]]()
        var orientation = [[Double]](), shape = [[Double]]()
        var previous: [XY]?
        for frame in body {
            let p = frame.map { $0.clipped(3) }
            let wrists = [p[0], p[21]]
            let arms = [p[46], p[49], p[45], p[48]]
            var palms = [XY](), ends = [XY]()
            var angles = [Double](), distances = [Double]()
            for side in [0, 21] {
                let wrist = p[side]
                let knuckles = bases.map { p[$0 + side] }
                palms.append(centroid(knuckles))
                ends.append(centroid(tips.map { p[$0 + side] }))
                let size = mean(knuckles.map { ($0 - wrist).length2D })
                let unit: Double = size.isFinite ? min(0.5, max(0.09, size)) : .nan
                func local(_ j: Int) -> XY { ((p[side + j] - wrist) / unit).clipped(3) }
                for j in [2, 4, 5, 8, 9, 12, 16, 17, 20] {
                    angles += local(j).pair
                }
                let fingers = tips.map(local)
                distances += fingers.map { $0.length2D }
                distances += tips.map { (local($0) - local($0 - 3)).length2D }
                distances += fingers.dropFirst().map { ($0 - fingers[0]).length2D }
                distances += (1..<5).map { (fingers[$0] - fingers[$0 - 1]).length2D }
            }
            orientation.append(angles)
            shape.append(distances)
            paths.append((wrists + palms + ends + arms).flatMap { $0.pair })
            let offset = palms[0] - palms[1]
            var geometry = offset.pair + [offset.length2D]
            geometry += palms.map { ($0 - p[42]).length2D }
            geometry += (0..<2).map { (palms[$0] - arms[$0 + 2]).length2D }
            geometry += wrists.map { ($0 - p[42]).length2D }
            relative.append(geometry)

            let current = [p[0], p[21], p[46], p[49], p[9], p[30]]
            if let previous {
                motion.append(current.indices.flatMap { j in
                    let d = ((current[j] - previous[j]) * 10).clipped(1)
                    return [d.x, d.y, abs(d.x), abs(d.y)]
                })
            }
            previous = current
        }
        let location = pool(paths, [1, 3, 6]) + summary(paths) + pool(relative, [1, 3]) + summary(relative)
        return [location, pool(motion, [1, 3, 5]), pool(orientation, [1, 3]), pool(shape, [1, 3]) + summary(shape)]
    }

    // MARK: KAN-142 completion

    func peak(_ speeds: [Double]) -> Double {
        let sorted = speeds.sorted()
        let q = Double(speeds.count - 1) * 0.9
        let i = Int(q)
        let t = q - Double(i)
        let lower = sorted[i]
        let upper = sorted[min(i + 1, speeds.count - 1)]
        // Mirror NumPy's linear percentile, including its precision near the upper bound.
        let delta = upper - lower
        return max(0.01, t < 0.5 ? lower + t * delta : upper - (1 - t) * delta)
    }

    /// Per-side hand observations take precedence over the corresponding body wrist.
    /// Never subtract points from different detectors or non-adjacent ticks.
    func movement(_ body: [[XY]]) -> [Double]? {
        var speed = [Double](), vertical = [Double](), steps = [Int]()
        var hasHand = false
        var final = [Int]()
        for i in 1..<points.count {
            var fastest = -1.0, dy = 0.0
            var observed = false
            for side in [0, 21] {
                var indices = (side..<(side + 21)).filter { points[i][$0].seen && points[i - 1][$0].seen }
                if indices.isEmpty {
                    let wrist = side == 0 ? 46 : 49
                    if points[i][wrist].seen && points[i - 1][wrist].seen { indices = [wrist] }
                } else {
                    hasHand = true
                }
                if !indices.isEmpty { observed = true }
                if i == points.count - 1 { final += indices }
                let delta = indices.map { (points[i][$0] - points[i - 1][$0]) / scale }
                let value = delta.isEmpty ? 0 : mean(delta.map { $0.length2D })
                if value > fastest {
                    fastest = value
                    dy = delta.isEmpty ? 0 : mean(delta.map { $0.y })
                }
            }
            if observed {
                speed.append(fastest)
                vertical.append(dy)
                steps.append(i - 1)
            }
        }
        guard hasHand, speed.count >= 4, !final.isEmpty,
              let last = speed.lastIndex(where: { $0 > 1e-6 }) else { return nil }
        let reference = peak(speed)
        let recent = steps.indices.filter { steps[$0] >= points.count - 5 }
        let approach = steps.indices.filter { steps[$0] >= steps[last] - 2 && speed[$0] > 1e-6 }
        let end = mean(recent.map { speed[$0] })
        let q = max(1, speed.count / 4)
        var row = [
            speed.last! / reference, end / reference, mean(approach.map { speed[$0] }) / reference,
            mean(Array(speed.prefix(q))) / reference, mean(Array(speed.suffix(q))) / reference,
            mean(speed) / reference, mean(recent.map { vertical[$0] }) / reference,
            mean(Array(vertical.suffix(q))) / reference, mean(vertical) / reference,
            log1p(20 * reference), log1p(20 * end)
        ]
        let y = final.map { body.last![$0].y }
        var offset = [Double]()
        var fall = 0.0, rise = 0.0, range = 0.0
        for j in final {
            let path = body.map { $0[j].y }.filter { $0.isFinite }
            let high = path.min()!, low = path.max()!
            offset.append(path.last! - path.first!)
            fall = max(fall, path.last! - high)
            rise = max(rise, low - path.last!)
            range = max(range, low - high)
        }
        row += [Self.median(y), y.min()!, Self.median(final.map { abs(body.last![$0].x) }),
                Self.median(offset), Self.median(offset.map(abs)), fall, rise, range]
        return row
    }

    // MARK: KAN-143 guarded completion

    func activity(_ group: [[XY]]) -> [Double] {
        var speeds = [Double](), recent = [Double](), tail = [Double]()
        for i in 1..<group.count {
            let observed = group[i].indices.map { (group[i][$0] - group[i - 1][$0]).length2D }
                .filter { $0.isFinite }
            guard let fastest = observed.max() else {
                if i == group.count - 1 { return Array(repeating: -1, count: 7) }
                continue
            }
            let speed = min(fastest, 0.5)
            speeds.append(speed)
            if i > group.count - 4 { recent.append(speed) }
            if i >= group.count - 8 { tail.append(speed) }
        }
        let reference = peak(speeds)
        let end = mean(recent), average = mean(tail)
        return [log1p(50 * end), speeds.last! / reference, end / reference, average / reference,
                (end - average) / reference, Double(tail.filter { $0 < 0.002 }.count) / Double(tail.count),
                Double(tail.filter { $0 > reference * 0.5 }.count) / Double(tail.count)]
    }

    func displacement(_ group: [[XY]]) -> [Double] {
        var result = [0.0, 0, 0, Double.infinity, 0, 0]
        for j in group[0].indices where group.last![j].seen && group[group.count - 2][j].seen {
            let track = group.map { $0[j] }.filter { $0.seen }
            let separation = track.map { ($0 - track[0]).length2D }
            let end = separation.last!, excursion = separation.max()!
            let y = track.map { $0.y }
            result[0] = max(result[0], end)
            result[1] = max(result[1], excursion)
            result[2] = max(result[2], end / max(0.12, excursion))
            result[3] = min(result[3], y.last!)
            result[4] = max(result[4], y.last! - y.min()!)
            result[5] = max(result[5], y.max()! - y.last!)
        }
        return result[3].isFinite ? result : Array(repeating: -1, count: 6)
    }

    func endpoint(_ body: [[XY]]) -> [Double]? {
        guard var row = movement(body) else { return nil }
        let groups = [[0, 21], [46, 49], [45, 48]].map { indices in
            body.map { p in indices.map { p[$0] } }
        }
        let fingers = body.map { p in
            (tips + tips.map { $0 + 21 }).map { p[$0] - p[$0 - 3] }
        }
        for group in groups + [fingers] { row += activity(group) }
        for group in groups { row += displacement(group) }
        return row
    }

    func hasRestart() -> Bool {
        guard points.count >= 13 else { return false }
        let threshold = 0.002 * scale
        let speeds = (1..<points.count).map { i in
            [0, 21].map { side -> Double in
                var fastest = -1.0
                for j in side..<(side + 21) {
                    let d = points[i][j] - points[i - 1][j]
                    if d.seen { fastest = max(fastest, d.length2D) }
                }
                return fastest
            }
        }
        var quiet = 0
        for (i, speed) in speeds.enumerated() {
            if speed.contains(where: { $0 >= 0 }) && speed.allSatisfy({ $0 < threshold }) {
                quiet += 1
                continue
            }
            if quiet >= 3, i > quiet, speeds.count - i >= 8 {
                for side in 0..<2 where speeds[i - quiet - 1][side] >= threshold {
                    if speed[side] >= threshold, speeds[i + 1][side] >= threshold,
                       speeds[(i - quiet)...].allSatisfy({ $0[side] >= 0 }) {
                        return true
                    }
                }
            }
            quiet = 0
        }
        return false
    }
}
