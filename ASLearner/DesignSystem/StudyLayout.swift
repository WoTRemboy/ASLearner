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

    var shortExample: Bool { sideBySideExample && size.height < 500 }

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

extension StudyLayout {
    /// Use one persistent navigation container on systems with a folding display.
    /// Choosing the container from the initial width would drop the search on unfold.
    static var splitDictionary: Bool {
        if #available(iOS 27.1, *) { return true }
        return UIDevice.current.userInterfaceIdiom == .pad
    }
}

/// Resolve frames inside the actual content area, after navigation and safe areas.
/// The division can be off-centre. No device model, screen size or angle is needed.
struct StudyPairLayout {
    let first: CGRect
    let second: CGRect
    var paired: Bool { first != second }

    /// A fold and system rail can leave unequal panes. Keep both signers
    /// at the same scale and reserve room for the playback and step controls.
    func mediaWidth(stepping: Bool) -> CGFloat {
        let height = min(first.height, second.height) - (stepping ? 202 : 162)
        let limit = max(216, height * 360 / 380)
        return min(380, limit, max(0, min(first.width, second.width) - 24))
    }

    init(size: CGSize, type: DynamicTypeSize, division: CGRect? = nil) {
        let bounds = CGRect(origin: .zero, size: size)
        var leading = bounds
        var trailing = bounds
        let gap: CGFloat = 12
        let fold = division.map { bounds.intersection($0) }
        if let fold, !fold.isNull, fold.width > fold.height {
            leading.size.height = max(0, fold.minY - gap)
            trailing.origin.y = min(size.height, fold.maxY + gap)
            trailing.size.height = size.height - trailing.minY
        } else if let fold, !fold.isNull {
            leading.size.width = max(0, fold.minX - gap)
            trailing.origin.x = min(size.width, fold.maxX + gap)
            trailing.size.width = size.width - trailing.minX
        } else if size.width >= 600, size.height >= 410 {
            let width = min(466, (size.width - 24) / 2)
            leading.origin.x = bounds.midX - gap - width
            trailing.origin.x = bounds.midX + gap
            leading.size.width = width
            trailing.size.width = width
        }
        let fits = min(leading.width, trailing.width) >= 284 &&
            min(leading.height, trailing.height) >= 260 && type < .xxLarge
        if fits {
            first = leading
            second = trailing
        } else {
            let larger = leading.width * leading.height >= trailing.width * trailing.height ? leading : trailing
            first = fold == nil || fold?.isNull == true ? bounds : larger
            second = first
        }
    }
}

extension GeometryProxy {
    var studyDivision: CGRect? {
        #if compiler(>=6.4.1)
        if #available(iOS 27.1, *) {
            return reservedRegions(kind: .division).first(where: \.isActive)?.frame
        }
        #endif
        return nil
    }
}
