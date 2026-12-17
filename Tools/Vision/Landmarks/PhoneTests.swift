#if os(iOS)
import XCTest
import UIKit

/// Included in a disposable, local XCTest bundle only. Pin and resource come from Pack.
nonisolated final class LandmarkParityTests: XCTestCase {
    @MainActor
    func testPhoneReplay() async {
        #if targetEnvironment(simulator) || targetEnvironment(macCatalyst)
        XCTFail("Use a physical iPhone to measure parity.")
        #else
        guard !ProcessInfo.processInfo.isiOSAppOnMac, UIDevice.current.userInterfaceIdiom == .phone,
              let input = Bundle(for: Self.self).url(forResource: "Replay", withExtension: "fixture") else {
            return XCTFail("A physical phone and a complete private fixture are required.")
        }
        do {
            try Parity.verify(Data(contentsOf: input), sha: fixtureSHA)
        } catch let reason as Parity.Failure {
            XCTFail("Parity check failed (\(reason)).")
        } catch {
            XCTFail("Check input integrity, timing and Vision availability.")
        }
        #endif
    }
}
#endif
