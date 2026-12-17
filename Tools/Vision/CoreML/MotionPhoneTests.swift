import CryptoKit
import UIKit
// Standalone hosted XCTest for an isolated, signed MotionCheck app. See KAN-104.md.
import XCTest

@testable import MotionCheck

final class PhysicalTests: XCTestCase {
  func testSyntheticCameraPipeline() async throws {
    let line = try await Task.detached(priority: .userInitiated) { try Self.run() }.value
    print(line)
    let report = XCTAttachment(string: line)
    report.name = "Aggregate"
    report.lifetime = .keepAlways
    add(report)
    XCTAssertTrue(
      line.contains("synthetic512=db251b6682f037c46bfe945a14c8886dd95eef4a21f4ee5533aa0c1270832c5e")
    )
    XCTAssertTrue(line.contains("identity=415 accepted=328"))
  }
  enum Problem: Error { case check }
  nonisolated static func run() throws -> String {
    let folder = Bundle.main.bundleURL.appendingPathComponent("bundle", isDirectory: true)
    let time = { ProcessInfo.processInfo.systemUptime * 1000.0 }
    let start = time()
    let model = try MotionScorer.load(from: folder)
    let load = time() - start
    guard (try? MotionScorer.load(from: folder.appendingPathComponent("missing"))) == nil else {
      throw Problem.check
    }
    var emitted = 0
    var identities = 0
    var checksum = SHA256()
    let empty = try model.score(nil)
    precondition(empty == .empty)
    for i in 0..<512 {
      let positions = (0..<180).map { j -> Double? in
        if j % 15 == 0 { return i & (1 << ((j / 15) % 2)) == 0 ? 1 : 0 }
        if i % 2 == 1 && j % 15 > 2 { return nil }
        return sin(Double(i / 4) * 0.2 + Double(j % 15) / 3) * 0.8
      }
      let blocks: [[Double]] = [352, 216, 144, 288].map { n in
        (0..<n).map { Double(($0 + i) % 13) / 12 }
      }
      let row: [Double] = (0..<65).map { Double(($0 + i) % 17 - 5) / 10 }
      let x = MotionFeatures(
        positions: positions, extent: 0.5, roughness: 0.03,
        blocks: blocks, ending: row, resumed: i % 2 == 0, ticks: 32)
      let result = try model.score(x)
      checksum.update(data: Data(((result.identity ?? "---") + (result.accepted ?? "---")).utf8))
      if result.identity != nil { identities += 1 }
      if result.accepted != nil { emitted += 1 }
      if let accepted = result.accepted { precondition(result.identity == accepted) }
    }
    let hash = Data(checksum.finalize()).map { String(format: "%02x", $0) }.joined()
    var pixels: CVPixelBuffer?
    guard CVPixelBufferCreate(nil, 640, 480, kCVPixelFormatType_32BGRA, nil, &pixels) == 0,
      let pixels
    else { throw Problem.check }
    CVPixelBufferLockBaseAddress(pixels, [])
    memset(CVPixelBufferGetBaseAddress(pixels)!, 0, CVPixelBufferGetBytesPerRow(pixels) * 480)
    CVPixelBufferUnlockBaseAddress(pixels, [])
    let detector = MotionVision()
    var visionTimes = [Double]()
    for i in 0..<12 {
      let before = time()
      let output = try detector.read(pixels, mirrored: i.isMultiple(of: 2))
      visionTimes.append(time() - before)
      guard output == nil else { throw Problem.check }
    }
    var frames: [[MotionPoint?]?] = []
    for t in 0..<32 {
      var points = [MotionPoint?](repeating: nil, count: 59)
      points[44] = MotionPoint(x: 0.36, y: 0.39)
      points[47] = MotionPoint(x: 0.64, y: 0.39)
      for j in 0..<42 {
        let x = (j < 21 ? 0.29 : 0.6) + 0.003 * Double(j % 7) + sin(Double(t) * 0.125) * 0.16
        let y = 0.60 - Double(t) * 0.007 + Double(j % 3) * 0.014
        points[j] = MotionPoint(x: x, y: y)
      }
      frames.append(points)
    }
    var elapsed = [Double]()
    var first: MotionVote?
    for _ in 0..<64 {
      let before = time()
      guard let features = try MotionFeatures.extract(frames), features.ending != nil,
        features.blocks != nil,
        features.extent > 0.000001, features.roughness > 0
      else { throw Problem.check }
      let result = try model.score(features)
      elapsed.append(time() - before)
      if let first, first != result { throw Problem.check }
      first = result
    }
    var stream = MotionStream()
    var scored = 0
    for i in 0..<31 {
      _ = try stream.push(frames[i], timeUS: Int64(i * 40000)) { prefix in
        scored += 1
        return try model.score(MotionFeatures.extract(prefix))
      }
    }
    guard scored > 0 else { throw Problem.check }
    stream = MotionStream()
    for i in 0..<32 {
      guard
        try stream.push(nil, timeUS: Int64(i * 40000), score: { _ in throw Problem.check }) == nil
      else { throw Problem.check }
    }
    func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
    let v = visionTimes.sorted()
    let e = elapsed.sorted()
    return
      ("MOTION_CHECK passed load_ms=\(rounded(load)) blank12_p50_ms=\(rounded(v[5])) blank12_p95_ms=\(rounded(v[11])) features_scores64_p50_ms=\(rounded(e[31])) features_scores64_p95_ms=\(rounded(e[60])) synthetic512=\(hash) identity=\(identities) accepted=\(emitted) prefix_count=\(scored) reset=ok unavailable=ok")
  }
}
