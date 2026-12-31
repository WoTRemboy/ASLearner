import Foundation

/// A saved day extends practice once. A protected gap joins runs without adding practice.
nonisolated struct PracticeStreak: Codable, Equatable {
    private(set) var best = 0
    // Active days before the first retained day, in the same run.
    private var carry = 0
    // Empty without protection. Otherwise byte i counts the 1–2 missed days protected
    // before retained day i. Byte zero flags any protected gap in the compressed prefix.
    private var links = Data()

    init() {}

    var valid: Bool {
        guard (0...3_660_000).contains(best), carry >= 0, carry == 0 || carry < best else { return false }
        guard let prefix = links.first else { return true }
        return links.count <= 366 && best >= 2 && (prefix == 0 || (prefix == 1 && carry > 0))
            && links.contains(where: { $0 > 0 }) && links.allSatisfy { $0 <= 2 }
    }

    private static let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .gmt
        return value
    }()

    // Both endpoints are validated civil dates. Do not scan an arbitrarily long absence.
    static func gap(_ earlier: Int, _ later: Int) -> [Int]? {
        guard earlier < later else { return nil }
        if earlier / 100 == later / 100 {
            guard later - earlier <= 3 else { return nil }
            return Array((earlier + 1)..<later)
        }
        guard let date = Daybook.date(earlier) else { return nil }
        var missed: [Int] = []
        for offset in 1...3 {
            guard let next = calendar.date(byAdding: .day, value: offset, to: date) else { return nil }
            let id = Daybook.id(next)
            if id == later { return missed }
            missed.append(id)
        }
        return nil
    }

    private func coverage(in book: Daybook) -> Set<Int>? {
        if links.isEmpty { return [] }
        guard links.count == book.days.count else { return nil }
        var dates = Set<Int>()
        for index in book.days.indices.dropFirst() where links[index] > 0 {
            guard let missed = Self.gap(book.days[index - 1].id, book.days[index].id),
                  missed.count == Int(links[index]) else { return nil }
            dates.formUnion(missed)
        }
        return dates
    }

    func coveredDays(in book: Daybook) -> Set<Int> {
        coverage(in: book) ?? []
    }

    private func joined(_ index: Int, in book: Daybook) -> Bool {
        if links.indices.contains(index), links[index] > 0 { return true }
        return Self.gap(book.days[index - 1].id, book.days[index].id)?.isEmpty == true
    }

    private func longest(in book: Daybook) -> Int {
        guard !book.days.isEmpty else { return 0 }
        var length = carry + 1
        var peak = length
        for index in book.days.indices.dropFirst() {
            length = joined(index, in: book) ? length + 1 : 1
            peak = max(peak, length)
        }
        return peak
    }

    func valid(for book: Daybook) -> Bool {
        guard valid, coverage(in: book) != nil, carry == 0 || book.isFull else { return false }
        // Only a full window may have lost an older record.
        let peak = longest(in: book)
        return book.isFull ? peak <= best : peak == best
    }

    /// Call once with an empty before-book for migration, then once per saved round.
    mutating func advance(from before: Daybook, to after: Daybook, covering: [Int] = []) {
        guard let first = after.days.first?.id else { return }
        // Rebuild from civil dates so inserting a late round splits an existing bridge.
        var protected = coveredDays(in: before)
        if (1...2).contains(covering.count), let last = before.days.last?.id,
           let next = after.days.last?.id, Self.gap(last, next) == covering {
            protected.formUnion(covering)
        }
        func bridge(_ earlier: Int, _ later: Int) -> UInt8? {
            guard let gap = Self.gap(earlier, later), gap.allSatisfy(protected.contains) else { return nil }
            return UInt8(gap.count)
        }

        var compressed = links.first == 1
        if let evicted = before.days.first?.id, evicted < first {
            if let missed = bridge(evicted, first) {
                carry += 1
                compressed = compressed || missed > 0
            } else {
                carry = 0
                compressed = false
            }
        }
        links = Data()
        if compressed || !protected.isEmpty {
            var updated = Data([compressed ? 1 : 0])
            for index in after.days.indices.dropFirst() {
                updated.append(bridge(after.days[index - 1].id, after.days[index].id) ?? 0)
            }
            if updated.contains(where: { $0 > 0 }) { links = updated }
        }
        best = max(best, longest(in: after))
    }

    func current(book: Daybook, today: Int, pending: [Int] = []) -> Int {
        guard let date = Daybook.date(today), let first = book.days.first?.id else { return 0 }
        guard let end = book.days.lastIndex(where: { $0.id <= today }) else {
            // The exact positions of protected dates are lost beyond the retention limit.
            guard carry > 0, links.first != 1, let oldest = Daybook.date(first),
                  let distance = Self.calendar.dateComponents([.day], from: date, to: oldest).day
            else { return 0 }
            return max(0, carry - distance + 1)
        }
        let last = book.days[end].id
        if last != today {
            guard let gap = Self.gap(last, today) else { return 0 }
            if !gap.isEmpty {
                if end == book.days.count - 1 {
                    guard gap == pending else { return 0 }
                } else if !joined(end + 1, in: book) { return 0 }
            }
        }
        var start = end
        while start > 0 && joined(start, in: book) { start -= 1 }
        return end - start + 1 + (start == 0 ? carry : 0)
    }

    private enum CodingKeys: CodingKey { case best, carry, links }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        best = try values.decode(Int.self, forKey: .best)
        carry = try values.decode(Int.self, forKey: .carry)
        if values.contains(.links) { links = try values.decode(Data.self, forKey: .links) }
        guard valid else { throw PracticeContent.Invalid.content }
    }
}
