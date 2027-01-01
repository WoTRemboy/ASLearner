import Foundation
import Vision

/// Normalized upright image coordinates. A missing point is never a zero-length limb.
nonisolated extension MotionPoint {
    init?(_ point: CGPoint, confidence: Float = 1) {
        guard (0.2...1).contains(confidence),
              (0...1).contains(point.x), (0...1).contains(point.y) else { return nil }
        self.init(x: point.x, y: 1 - point.y)
    }

    init?(_ point: VNRecognizedPoint?) {
        guard let point else { return nil }
        self.init(point.location, confidence: point.confidence)
    }
}

nonisolated struct MotionSignals {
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

    let points: [MotionPoint?]

    init(hands: [(VNChirality, [MotionPoint?])], body: [MotionPoint?], face: [MotionPoint?]) {
        // Do not guess a side from x or the order in which the detector returned hands.
        func side(_ chirality: VNChirality) -> [MotionPoint?] {
            let found = hands.filter { $0.0 == chirality }
            if found.count == 1, found[0].1.count == Self.hand.count { return found[0].1 }
            return Array(repeating: nil, count: Self.hand.count)
        }
        points = side(.left) + side(.right)
            + (body.count == Self.body.count ? body : Array(repeating: nil, count: Self.body.count))
            + (face.count == 9 ? face : Array(repeating: nil, count: 9))
    }
}

nonisolated final class MotionVision {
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

    func read(_ image: CVPixelBuffer, mirrored: Bool, allowPartialPose: Bool = false) throws -> [MotionPoint?]? {
        try read(image, orientation: Self.orientation(mirrored: mirrored), allowPartialPose: allowPartialPose)
    }

    func read(_ image: CVPixelBuffer, orientation: CGImagePropertyOrientation,
              allowPartialPose: Bool) throws -> [MotionPoint?]? {
        let handler = VNImageRequestHandler(cvPixelBuffer: image, orientation: orientation)
        try handler.perform([hands, body, face])
        // An isolated hand can be visualized. Scoring still requires exactly one body.
        let people = body.results ?? []
        guard people.count <= 1, (allowPartialPose || !people.isEmpty),
              (face.results?.count ?? 0) <= 1 else { return nil }
        let handPoints = (hands.results ?? []).map { pose in
            (pose.chirality, MotionSignals.hand.map { MotionPoint(try? pose.recognizedPoint($0)) })
        }
        let bodyPoints = people.first.map { person in
            MotionSignals.body.map { MotionPoint(try? person.recognizedPoint($0)) }
        } ?? []
        let faces = face.results ?? []
        let features = faces.count == 1 ? Self.facePoints(faces[0]) : []
        return MotionSignals(hands: handPoints, body: bodyPoints, face: features).points
    }

    private static func facePoints(_ face: VNFaceObservation) -> [MotionPoint?] {
        guard let features = face.landmarks else { return [] }
        let box = face.boundingBox
        func imagePoint(_ p: CGPoint) -> CGPoint {
            CGPoint(x: box.minX + p.x * box.width, y: box.minY + p.y * box.height)
        }
        func center(_ region: VNFaceLandmarkRegion2D?) -> MotionPoint? {
            guard let points = region?.normalizedPoints, !points.isEmpty else { return nil }
            let n = CGFloat(points.count)
            let x = points.reduce(0) { $0 + $1.x } / n
            let y = points.reduce(0) { $0 + $1.y } / n
            return MotionPoint(imagePoint(CGPoint(x: x, y: y)))
        }
        let lips = features.outerLips?.normalizedPoints.map(imagePoint) ?? []
        let mouth = [lips.min { $0.x < $1.x }, lips.max { $0.x < $1.x },
                     lips.max { $0.y < $1.y }, lips.min { $0.y < $1.y }]
        return [center(features.leftEye), center(features.rightEye),
                center(features.leftEyebrow), center(features.rightEyebrow), center(features.nose)]
            + mouth.map { $0.flatMap { MotionPoint($0) } }
    }
}
