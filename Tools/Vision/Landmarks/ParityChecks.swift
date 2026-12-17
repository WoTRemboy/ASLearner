import Foundation

@main
enum ParityChecks {
    static func main() throws {
        func requireFailure(_ expected: Parity.Failure, _ check: () throws -> Void) {
            do {
                try check()
                fatalError("Accepted an invalid comparison")
            } catch {
                precondition((error as? Parity.Failure) == expected)
            }
        }

        func timeline(_ x: Double = 0, empty: Bool = false, shifted: Bool = false,
                      missing: Bool = false, swapped: Bool = false) throws -> Timeline {
            var result = Timeline()
            let point = Landmark(CGPoint(x: x, y: 0))
            let joints = Array(repeating: point, count: 21)
            let signals = Signals(hands: [(swapped ? .right : .left, joints)],
                                  body: Array(repeating: point, count: 8),
                                  face: Array(repeating: point, count: 9))
            for index in 0..<6 {
                let masked = empty || (missing && index == 2)
                let time = Int64(index) * Timeline.step + (shifted && index == 3 ? 1 : 0)
                try result.append(Sample(timeUS: time, signals: masked ? Signals(hands: [], body: [], face: []) : signals))
            }
            return result
        }

        let good = try timeline(), empty = try timeline(empty: true)
        try Parity.compare(good, timeline(0.01))
        requireFailure(.digest) { try Parity.verify(Data([1]), sha: Parity.digest(Data([2]))) }
        requireFailure(.sequence) { try Parity.compare(Timeline(), Timeline()) }
        requireFailure(.sequence) { try Parity.compare(good, timeline(shifted: true)) }
        requireFailure(.coverage) { try Parity.compare(empty, empty) }
        requireFailure(.visibility) { try Parity.compare(good, timeline(missing: true)) }
        requireFailure(.visibility) { try Parity.compare(good, timeline(swapped: true)) }
        requireFailure(.tolerance) { try Parity.compare(good, timeline(0.0101)) }
        print("Synthetic parity checks passed")
    }
}
