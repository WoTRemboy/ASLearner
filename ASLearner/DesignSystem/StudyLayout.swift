import SwiftUI

/// Classify the space proposed to the content after system navigation. A split
/// window and the same space inside a full-screen sidebar use the same rules.
struct StudyLayout: Equatable {
    enum Roadmap: Equatable { case inline, stacked, columns }

    let size: CGSize
    let type: DynamicTypeSize

    var roadmap: Roadmap {
        if type >= .xxLarge || size.height < 500 { return .inline }
        if size.width >= 760 && size.height >= 520 { return .columns }
        return .stacked
    }

    var companionWidth: CGFloat {
        min(440, max(344, size.width * 0.42))
    }

    /// In short windows the media and the text should share the available
    /// height. A single scroll surface keeps the explanation reachable.
    var sideBySideExample: Bool {
        size.width >= 800 && type < .xxLarge
    }

    var exampleWidth: CGFloat {
        // Reserve the title, study notice and controls above the fixed
        // lesson footer. Clips have a 360 × 380 canvas. Very short windows
        // keep a usable hand size and scroll the remaining content.
        let byWidth = min(380, max(300, (size.width - 64) * 0.42))
        let byHeight = max(260, (size.height - 190) * 360 / 380)
        return min(byWidth, byHeight)
    }

    static let readingWidth: CGFloat = 720
    static let contentWidth: CGFloat = 1_040
}
