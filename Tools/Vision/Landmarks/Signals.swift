import Foundation
import Vision

/// Normalized upright image coordinates. A missing point is never a zero-length limb.
struct Landmark: Codable, Equatable {
    let x: Double
    let y: Double

    init?(_ point: CGPoint, confidence: Float = 1) {
        guard (0.2...1).contains(confidence),
              (0...1).contains(point.x), (0...1).contains(point.y) else { return nil }
        x = point.x
        y = 1 - point.y
    }

    init?(_ point: VNRecognizedPoint?) {
        guard let point else { return nil }
        self.init(point.location, confidence: point.confidence)
    }
}

struct Signals: Encodable, Equatable {
    static let hand: [VNHumanHandPoseObservation.JointName] = [
        .wrist, .thumbCMC, .thumbMP, .thumbIP, .thumbTip,
        .indexMCP, .indexPIP, .indexDIP, .indexTip,
        .middleMCP, .middlePIP, .middleDIP, .middleTip,
        .ringMCP, .ringPIP, .ringDIP, .ringTip,
        .littleMCP, .littlePIP, .littleDIP, .littleTip
    ]
    static let body: [VNHumanBodyPoseObservation.JointName] = [
        .nose, .neck, .leftShoulder, .leftElbow, .leftWrist, .rightShoulder, .rightElbow, .rightWrist
    ]

    let points: [Landmark?]
    let mask: [Bool]

    init(hands: [(VNChirality, [Landmark?])], body: [Landmark?], face: [Landmark?]) {
        // Do not guess a side from x or the order in which the detector returned hands.
        func side(_ chirality: VNChirality) -> [Landmark?] {
            let found = hands.filter { $0.0 == chirality }
            if found.count == 1, found[0].1.count == Self.hand.count { return found[0].1 }
            return Array(repeating: nil, count: Self.hand.count)
        }
        points = side(.left) + side(.right)
            + (body.count == Self.body.count ? body : Array(repeating: nil, count: Self.body.count))
            + (face.count == 9 ? face : Array(repeating: nil, count: 9))
        mask = points.map { $0 != nil }
    }
}

struct Sample: Encodable, Equatable {
    let timeUS: Int64
    let signals: Signals
}

/// Keep PTS relative to the first frame. Each window indexes its samples, with nil indicating padding or a gap.
struct Timeline: Encodable {
    enum Failure: Error { case invalidTimestamp }
    static let step: Int64 = 40_000
    static let width = 64
    private(set) var samples = [Sample]()
    private(set) var windows = [[Int?]]()

    mutating func append(_ sample: Sample) throws {
        let time = sample.timeUS
        guard (0..<60_000_000).contains(time),
              samples.last.map({ $0.timeUS < time }) ?? (time == 0) else { throw Failure.invalidTimestamp }
        let tick = (time + Self.step / 2) / Self.step
        let (window, slot) = Int(tick).quotientAndRemainder(dividingBy: Self.width)
        while windows.count <= window { windows.append(Array(repeating: nil, count: Self.width)) }
        let target = tick * Self.step
        if let previous = windows[window][slot],
           abs(samples[previous].timeUS - target) <= abs(time - target) {
            samples.append(sample)
            return
        }
        windows[window][slot] = samples.count
        samples.append(sample)
    }
}

final class Detector {
    private let hands = VNDetectHumanHandPoseRequest()
    private let body = VNDetectHumanBodyPoseRequest()
    private let face = VNDetectFaceLandmarksRequest()

    init() {
        hands.revision = VNDetectHumanHandPoseRequestRevision1
        hands.maximumHandCount = 2
        body.revision = VNDetectHumanBodyPoseRequestRevision1
        face.revision = VNDetectFaceLandmarksRequestRevision3
    }

    // Input must be upright. Only undo mirroring of pixels, never mirroring of a preview layer.
    static func orientation(mirrored: Bool) -> CGImagePropertyOrientation {
        mirrored ? .upMirrored : .up
    }

    func read(_ image: CVPixelBuffer, mirrored: Bool) throws -> Signals {
        let handler = VNImageRequestHandler(cvPixelBuffer: image, orientation: Self.orientation(mirrored: mirrored))
        try handler.perform([hands, body, face])
        let handPoints = (hands.results ?? []).map { pose in
            (pose.chirality, Signals.hand.map { Landmark(try? pose.recognizedPoint($0)) })
        }
        var bodyPoints = [Landmark?]()
        if let people = body.results, people.count == 1 {
            bodyPoints = Signals.body.map { Landmark(try? people[0].recognizedPoint($0)) }
        }
        let faces = face.results ?? []
        let features = faces.count == 1 ? Self.facePoints(faces[0]) : []
        return Signals(hands: handPoints, body: bodyPoints, face: features)
    }

    private static func facePoints(_ face: VNFaceObservation) -> [Landmark?] {
        guard let features = face.landmarks else { return [] }
        let box = face.boundingBox
        func imagePoint(_ p: CGPoint) -> CGPoint {
            CGPoint(x: box.minX + p.x * box.width, y: box.minY + p.y * box.height)
        }
        func center(_ region: VNFaceLandmarkRegion2D?) -> Landmark? {
            guard let points = region?.normalizedPoints, !points.isEmpty else { return nil }
            let n = CGFloat(points.count)
            let x = points.reduce(0) { $0 + $1.x } / n
            let y = points.reduce(0) { $0 + $1.y } / n
            return Landmark(imagePoint(CGPoint(x: x, y: y)))
        }
        let lips = features.outerLips?.normalizedPoints.map(imagePoint) ?? []
        let mouth = [lips.min { $0.x < $1.x }, lips.max { $0.x < $1.x },
                     lips.max { $0.y < $1.y }, lips.min { $0.y < $1.y }]
        return [center(features.leftEye), center(features.rightEye),
                center(features.leftEyebrow), center(features.rightEyebrow), center(features.nose)]
            + mouth.map { $0.flatMap { Landmark($0) } }
    }
}
