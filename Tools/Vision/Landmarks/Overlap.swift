// KAN-102. Build separately from Extract.swift and the app.
// swiftc -swift-version 6 -target arm64-apple-macos14 -O -parse-as-library Overlap.swift -o overlap
// overlap MANIFEST_JSON VIDEO_DIRECTORY   (0 clear, 2 flagged, 1 invalid or incomplete)
import AVFoundation
import CryptoKit
import Foundation

enum OverlapError: Error { case input, video }

struct OverlapRow: Decodable, Sendable {
    enum Partition: String, Decodable, Sendable { case train, tuning, test }

    let clip: String
    let sha256: String
    let partition: Partition
    let frames: Int?

    static func read(_ data: Data) throws -> [Self] {
        let rows = try JSONDecoder().decode([Self].self, from: data)
        guard rows.contains(where: { $0.partition == .test }),
              rows.contains(where: { $0.partition != .test }),
              Set(rows.map(\.clip)).count == rows.count,
              rows.allSatisfy({ row in
                  row.clip.utf8.count == 5 && row.clip.utf8.allSatisfy { (48...57).contains($0) }
                      && row.sha256.utf8.count == 64 && row.sha256.allSatisfy(\.isHexDigit)
              }) else { throw OverlapError.input }
        return rows
    }

    func fingerprint(in folder: URL) async throws -> LumaSequence {
        let url = folder.appendingPathComponent(clip + ".mp4")
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink == false else { throw OverlapError.input }
        let digest = try SHA256.hash(data: Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
        guard digest == sha256.lowercased() else { throw OverlapError.input }

        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard tracks.count == 1, try await tracks[0].load(.preferredTransform) == .identity
        else { throw OverlapError.video }
        let range = try await tracks[0].load(.timeRange)
        guard range.start.isNumeric, range.duration.isNumeric, range.duration.seconds > 0
        else { throw OverlapError.video }
        return try autoreleasepool {
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: tracks[0], outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
            ])
            output.alwaysCopiesSampleData = false
            guard reader.canAdd(output) else { throw OverlapError.video }
            reader.add(output)
            guard reader.startReading() else { throw OverlapError.video }
            defer { if reader.status == .reading { reader.cancelReading() } }

            // At each midpoint use the last frame presented by that time.
            var previous: CVPixelBuffer?
            var previousPTS = -Double.infinity
            var count = 0, pixels: [UInt8] = []
            let midpoints = (0..<LumaSequence.bins).map {
                range.start.seconds + (Double($0) + 0.5) * range.duration.seconds / Double(LumaSequence.bins)
            }
            var next = 0
            func emit(before end: Double) throws {
                while next < midpoints.count && midpoints[next] < end {
                    guard let previous else { throw OverlapError.video }
                    pixels += try LumaSequence.thumbnail(previous)
                    next += 1
                }
            }
            while let sample = output.copyNextSampleBuffer() {
                try Task.checkCancellation()
                let pts = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                guard pts.isFinite, pts > previousPTS, let image = CMSampleBufferGetImageBuffer(sample)
                else { throw OverlapError.video }
                try emit(before: pts)
                previous = image
                previousPTS = pts
                count += 1
            }
            guard reader.status == .completed, count > 0, frames == nil || frames == count
            else { throw OverlapError.video }
            try emit(before: range.end.seconds)
            return try LumaSequence(pixels)
        }
    }
}

struct LumaSequence: Sendable {
    static let bins = 8, side = 24
    static let area = side * side
    private var pixels: [UInt8]

    init(_ pixels: [UInt8]) throws {
        guard pixels.count == Self.bins * Self.area else { throw OverlapError.video }
        self.pixels = pixels
    }

    static func thumbnail(_ buffer: CVPixelBuffer) throws -> [UInt8] {
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
              CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { throw OverlapError.video }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let w = CVPixelBufferGetWidthOfPlane(buffer, 0), h = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let pitch = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        guard w >= side, h >= side, pitch >= w, let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0)
        else { throw OverlapError.video }
        let plane = base.assumingMemoryBound(to: UInt8.self)
        // Symmetric cell boundaries preserve horizontal reflections for even widths.
        let edges = (0...side).map { $0 <= side / 2 ? $0 * w / side : w - (side - $0) * w / side }
        var image: [UInt8] = []
        image.reserveCapacity(area)
        for y in 0..<side {
            let rows = (y * h / side)..<((y + 1) * h / side)
            for x in 0..<side {
                let columns = edges[x]..<edges[x + 1]
                let n = rows.count * columns.count
                var sum = 0
                for row in rows {
                    let start = plane.advanced(by: row * pitch)
                    for column in columns { sum += Int(start[column]) }
                }
                image.append(UInt8((sum + n / 2) / n))
            }
        }
        return image
    }

    func reflected() -> Self {
        // Reflect a whole sequence once per test clip. Never choose orientation per frame.
        var copy = self
        for row in stride(from: 0, to: pixels.count, by: Self.side) {
            copy.pixels[row..<(row + Self.side)].reverse()
        }
        return copy
    }

    // Every corresponding frame must have MAE <= 2 and RMSE <= 3 video-range luma codes.
    func matches(_ other: Self) -> Bool {
        for frame in stride(from: 0, to: pixels.count, by: Self.area) {
            var absolute = 0, squared = 0
            for i in frame..<(frame + Self.area) {
                let delta = Int(pixels[i]) - Int(other.pixels[i])
                absolute += abs(delta)
                squared += delta * delta
            }
            if absolute > 2 * Self.area || squared > 9 * Self.area { return false }
        }
        return true
    }
}

struct OverlapReport: Encodable {
    let developmentClips, testClips, crossPairs, withinTestPairs: Int
    let crossFlagged, withinTestFlagged, flagged: Int

    init(development: [LumaSequence], test: [LumaSequence]) throws {
        developmentClips = development.count
        testClips = test.count
        crossPairs = test.count * development.count
        withinTestPairs = test.count * (test.count - 1) / 2
        var cross = 0, within = 0
        for (index, clip) in test.enumerated() {
            try Task.checkCancellation()
            let reflected = clip.reflected()
            func matches(_ other: LumaSequence) -> Bool { clip.matches(other) || reflected.matches(other) }
            for other in development where matches(other) { cross += 1 }
            for other in test.prefix(index) where matches(other) { within += 1 }
        }
        crossFlagged = cross
        withinTestFlagged = within
        flagged = cross + within
    }

    static func screen(_ rows: [OverlapRow], in folder: URL) async throws -> Self {
        var development: [LumaSequence] = [], test: [LumaSequence] = []
        let workers = min(4, rows.count)
        try await withThrowingTaskGroup(of: (Int, LumaSequence).self) { group in
            var next = workers
            func enqueue(_ index: Int) {
                group.addTask { (index, try await rows[index].fingerprint(in: folder)) }
            }
            for index in 0..<workers { enqueue(index) }
            for try await (index, sequence) in group {
                if rows[index].partition == .test { test.append(sequence) }
                else { development.append(sequence) }
                if next < rows.count {
                    enqueue(next)
                    next += 1
                }
            }
        }
        return try Self(development: development, test: test)
    }
}

#if !OVERLAP_CHECKS
@main
enum Overlap {
    static func main() async {
        do {
            let args = CommandLine.arguments
            guard args.count == 3 else { throw OverlapError.input }
            let rows = try OverlapRow.read(Data(contentsOf: URL(fileURLWithPath: args[1])))
            let report = try await OverlapReport.screen(rows, in: URL(fileURLWithPath: args[2], isDirectory: true))
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            print(String(decoding: try encoder.encode(report), as: UTF8.self))
            if report.flagged > 0 { exit(2) }
        } catch {
            // Underlying I/O and media errors may include private source paths.
            FileHandle.standardError.write(Data("Overlap screen failed. No complete result.\n".utf8))
            exit(1)
        }
    }
}
#endif
