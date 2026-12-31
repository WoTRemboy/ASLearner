import SwiftUI

struct PracticeMovie: View {
    enum Event { case watched, failed }
    let content: PracticeContent
    let lesson: Int
    let sign: Int
    var videoWidth: CGFloat = 228
    let send: (Event) -> Void
    @State private var url: URL?
    @Environment(\.mayaPageLayout) private var layout

    var body: some View {
        let width = layout.movieWidth ?? videoWidth
        if let url {
            ReviewClip(url: url, videoWidth: width, onComplete: { send(.watched) }, onFailure: { send(.failed) })
        } else {
            Color.clear.aspectRatio(360 / 380, contentMode: .fit)
                .frame(maxWidth: width)
                .overlay { ProgressView("Подготовка видео…") }
                .padding(.bottom, 60)
                .frame(maxWidth: .infinity)
                .task {
                    do {
                        let verified = try await content.movie(lesson: lesson, sign: sign)
                        try Task.checkCancellation()
                        url = verified
                    } catch {
                        if !Task.isCancelled { send(.failed) }
                    }
                }
        }
    }
}
