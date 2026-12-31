import Foundation

/// Ordinals are meaningful only under the exact packaged catalogue digest.
nonisolated struct CardKey: Codable, Hashable {
    let lesson: Int
    let sign: Int
}

nonisolated enum ReviewSignal: String, Codable {
    case match, miss, doubt, request, difficulty, study
}

/// A transient scheduling input. The schedule never stores choices or partners.
nonisolated struct RecallEvent {
    let key: CardKey
    let signal: ReviewSignal
    let time: Date
    // A hint from an earlier step affects independent mistake recovery only.
    var nameShownEarlier = false
}

nonisolated struct RecallBatch {
    let generation: UUID
    let started: Date
    let ended: Date
    let daily: Bool
    let events: [RecallEvent]
    let misses: [MissedSign]
    let extra: Bool
    let targets: Set<CardKey>
    let zone: TimeZone
    let startZone: TimeZone

    init(generation: UUID, started: Date, ended: Date, daily: Bool, events: [RecallEvent],
         extra: Bool = false, targets: Set<CardKey>? = nil, zone: TimeZone = .current,
         startZone: TimeZone? = nil, misses: [MissedSign] = []) {
        self.generation = generation
        self.started = started
        self.ended = ended
        self.daily = daily
        self.events = events
        self.misses = misses
        self.extra = extra
        self.targets = targets ?? Set(events.map(\.key))
        self.zone = zone
        self.startZone = startZone ?? zone
    }
}
