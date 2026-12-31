import CryptoKit
import Foundation

/// Only practice material belongs in the app. Stored learner evidence has its own lifecycle.
nonisolated struct PracticeContent: Decodable, Sendable {
    struct Lesson: Decodable, Sendable {
        struct Sign: Decodable, Sendable {
            let label, cue, sha256: String
        }

        let id, title: String
        let prompts: [String]?
        let signs: [Sign]
        let practice: Practice
    }

    struct Practice: Decodable, Sendable {
        struct Contrast: Decodable, Sendable {
            let members: [Int]
            let cue: String
        }
        struct Page: Decodable, Sendable {
            let target: Int
            let line: String
        }
        let notices: [[String]]
        let descriptions: [String]
        let contrasts: [Contrast]
        let sequence: [String]
        let observation: Bool
        let album: [Page]

        var valid: Bool {
            func present(_ text: String) -> Bool {
                !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            func distinct(_ items: [String], _ n: Int) -> Bool {
                items.count == n && Set(items).count == n && items.allSatisfy(present)
            }
            return notices.count == 5 && notices.allSatisfy { distinct($0, 4) }
                && distinct(descriptions, 5) && distinct(sequence, 3)
                && album.map(\.target) == [2, 4, 0] && album.allSatisfy { present($0.line) }
                && (2...3).contains(contrasts.count) && contrasts.contains { $0.members == [1, 2] }
                && Set(contrasts.map(\.members)).count == contrasts.count
                && contrasts.allSatisfy { pair in
                    let ids = pair.members
                    return ids.count == 2 && ids[0] >= 0 && ids[0] < ids[1] && ids[1] < 5 && present(pair.cue)
                }
        }
    }

    struct Slot: Sendable, Hashable {
        let answer: Int
        let order: [Int]
    }

    let format: Int
    let prompts: [String]
    let lessons: [Lesson]

    // For each omitted meaning, offer the next four in cyclic order. A three-question
    // set must vary both the correct meaning and the omitted meaning at every step.
    // The resulting 1,920 draws are shared across all ten lessons.
    private static let draws: [[Slot]] = {
        var options = [Slot]()
        for omitted in 0..<5 {
            let order = (1...4).map { (omitted + $0) % 5 }
            options += order.map { Slot(answer: $0, order: order) }
        }
        var result = [[Slot]]()
        func append(_ prefix: [Slot]) {
            if prefix.count == 3 {
                result.append(prefix)
                return
            }
            for slot in options {
                guard !prefix.contains(where: { $0.answer == slot.answer || $0.order == slot.order }) else {
                    continue
                }
                append(prefix + [slot])
            }
        }
        append([])
        return result
    }()

    var rows: [[Slot]] { Self.draws }

    enum Invalid: Error { case resources, content }

    func prompt(lesson: Int, position: Int) -> String {
        (lessons[lesson].prompts ?? prompts)[position]
    }

    @concurrent static func load(pin: String) async throws -> Self {
        let bytes = try checked("MayaPractice.json", digest: pin)
        _ = try checked("MayaCredits.txt", digest: PracticeContentPin.credits)
        _ = try checked("Slovo-license-ru.pdf", digest: PracticeContentPin.licence)
        let content = try JSONDecoder().decode(Self.self, from: bytes.data)
        guard content.valid else { throw Invalid.content }
        for lesson in content.lessons.indices {
            for sign in content.lessons[lesson].signs.indices {
                _ = try await content.movie(lesson: lesson, sign: sign)
            }
        }
        return content
    }

    @concurrent func movie(lesson: Int, sign: Int) async throws -> URL {
        guard lessons.indices.contains(lesson), lessons[lesson].signs.indices.contains(sign) else {
            throw Invalid.content
        }
        let path = String(format: "MayaPractice-%02d-%02d.mp4", lesson + 1, sign + 1)
        let file = try Self.checked(path, digest: lessons[lesson].signs[sign].sha256)
        guard file.data.dropFirst(4).starts(with: "ftyp".utf8) else { throw Invalid.resources }
        return file.url
    }

    private static func checked(_ path: String, digest: String) throws -> (url: URL, data: Data) {
        try Task.checkCancellation()
        guard let root = Bundle.main.resourceURL?.resolvingSymlinksInPath(), root.isFileURL else {
            throw Invalid.resources
        }
        let url = root.appending(path: path)
        guard url.resolvingSymlinksInPath().path == url.path else { throw Invalid.resources }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard actual == digest else { throw Invalid.resources }
        return (url, data)
    }

    private var valid: Bool {
        func nonempty(_ string: String) -> Bool {
            !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        func validPrompts(_ strings: [String]) -> Bool {
            strings.count == 3 && Set(strings).count == 3 && strings.allSatisfy(nonempty)
        }
        guard format == 1, validPrompts(prompts), lessons.count == 10, Set(lessons.map(\.id)).count == 10,
              Set(lessons.flatMap(\.signs).map(\.sha256)).count == 50 else { return false }
        for lesson in lessons {
            let questions = lesson.prompts ?? prompts
            // A question word can itself be a proposed meaning in this lesson.
            let words = Set(questions.flatMap { $0.lowercased().split { !$0.isLetter }.map(String.init) })
            guard nonempty(lesson.id), nonempty(lesson.title),
                  lesson.id.hasPrefix("rsl-beginner-"),
                  validPrompts(questions), lesson.practice.valid, lesson.signs.count == 5,
                  lesson.signs.allSatisfy({
                      !words.contains($0.label.lowercased().trimmingCharacters(in: .punctuationCharacters))
                  }),
                  Set(lesson.signs.map { $0.label.lowercased() }).count == 5,
                  lesson.signs.allSatisfy({
                      nonempty($0.label) && nonempty($0.cue) && $0.sha256.utf8.count == 64 &&
                      $0.sha256.allSatisfy { $0.isASCII && $0.isHexDigit && !$0.isUppercase }
                  }) else { return false }
        }
        return true
    }
}
