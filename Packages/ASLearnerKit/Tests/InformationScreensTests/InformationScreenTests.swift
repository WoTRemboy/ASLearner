import SwiftUI
import Testing
import UIKit
import InformationScreens

@MainActor
struct InformationScreenTests {
    private enum Choice: Equatable { case close, next }

    @Test("Only the initial choice is delivered, including during a reentrant callback")
    func deliverOnce() {
        let first = InformationScreenActions<Choice>()
        var results: [Choice] = []
        first.send(.next) { selected in
            results.append(selected)
            first.send(.close) { results.append($0) }
        }
        first.send(.next) { results.append($0) }
        first.send(.close) { results.append($0) }
        #expect(results == [.next])

        let second = InformationScreenActions<Choice>()
        second.send(.close) { results.append($0) }
        #expect(results == [.next, .close])
    }

    @Test("An embedded page expands for long copy and repeated notes")
    func contentGrows() {
        let sentence = "Поднимите руку и повторите движение. "
        let paragraph = String(repeating: sentence, count: 8)
        let compact = size(text: sentence)
        let regular = size(text: paragraph)
        let large = size(text: paragraph, type: .accessibility5)
        let wide = size(text: paragraph, type: .accessibility5, width: 700)
        let repeated = size(text: paragraph, notes: [sentence, sentence], type: .accessibility5)
        #expect(regular.height > compact.height)
        #expect(large.height > regular.height)
        #expect(large.height > wide.height)
        #expect(repeated.height > size(text: paragraph, notes: [sentence], type: .accessibility5).height)
        // SwiftUI rounds the fitted width to the display pixel grid.
        #expect(abs(repeated.width - 280) < 1)
    }

    @Test("A long heading remains readable beyond three lines")
    func headingWraps() {
        let phrase = "Повторите движение "
        let short = size(title: phrase, type: .accessibility5)
        let long = size(title: String(repeating: phrase, count: 5), type: .accessibility5)
        #expect(long.height > short.height * 1.5)
    }

    private func size(
        title: String = "Жесты", text: String = "Текст", notes: [String] = [],
        type: DynamicTypeSize = .large, width: CGFloat = 280
    ) -> CGSize {
        let screen = InformationScreen(title: title, text: text, notes: notes) {
            Color.blue.frame(width: 80, height: 80)
        }
        .dynamicTypeSize(type)
        return UIHostingController(rootView: screen)
            .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
    }
}
