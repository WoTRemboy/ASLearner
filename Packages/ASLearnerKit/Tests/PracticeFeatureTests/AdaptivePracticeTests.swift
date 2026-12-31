import LearningDomain
@testable import PracticeFeature
import SwiftUI
import Testing
import UIKit

@MainActor
struct AdaptivePracticeTests {
    @Test("The actual content proposal chooses one column or two, including an accessibility fallback")
    func adaptiveContent() {
        func measure(_ width: CGFloat, accessible: Bool = false) -> CGSize {
            let content = PracticePanels(accessible: accessible, referenceFirstWhenStacked: true) {
                Color.black.frame(height: 218)
                Color.orange.frame(height: 320)
            }
            return UIHostingController(rootView: content)
                .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        }

        for width in [CGFloat(280), 460, 719] {
            let stacked = measure(width)
            #expect(stacked.width <= width + 1)
            #expect(stacked.height >= 218 + 320)
        }
        for width in [CGFloat(720), 728, 1326] {
            #expect(abs(measure(width).height - 320) < 1)
            #expect(measure(width, accessible: true).height >= 218 + 320)
        }
    }
}
