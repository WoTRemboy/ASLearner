import Foundation
import ImageIO
import SwiftUI

/// Keep only the first, current and next image decoded. Decoding all frames of a
/// 720 × 760 animation at once would cost over 100 MB per visible example.
actor MayaAnimation {
    nonisolated struct Frame: Sendable {
        let image: CGImage
        let index: Int
        let count: Int
        let delay: Duration
    }

    enum Failure: Error { case unavailable }

    private var source: CGImageSource?

    // A still image keeps scrolling and search independent of the playback clock.
    @concurrent nonisolated static func thumbnail(url: URL) async -> CGImage? {
        guard !Task.isCancelled, let gif = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(gif)
        guard count > 1 else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(gif, count / 3, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 220,
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary)
    }

    func load(url: URL?, poster: Bool) throws -> Frame {
        guard let url, let gif = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(gif) > 1, CGImageSourceGetStatus(gif) == .statusComplete else {
            throw Failure.unavailable
        }
        source = gif
        return try frame(at: poster ? CGImageSourceGetCount(gif) / 3 : 0)
    }

    func frame(at index: Int) throws -> Frame {
        guard let source, index >= 0, index < CGImageSourceGetCount(source),
              let info = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
              let properties = info[kCGImagePropertyGIFDictionary] as? [CFString: Any],
              let seconds = (properties[kCGImagePropertyGIFUnclampedDelayTime]
                ?? properties[kCGImagePropertyGIFDelayTime]) as? Double, seconds > 0, seconds.isFinite,
              let image = CGImageSourceCreateImageAtIndex(source, index, [
                kCGImageSourceShouldCache: false,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { throw Failure.unavailable }
        let count = CGImageSourceGetCount(source)
        // The Maya v6 export adds 75 centiseconds to the final 30 fps sample.
        // Remove only that padding, before applying the user's playback speed.
        let ticks = Int((seconds * 100).rounded())
        let padded = index == count - 1 && (ticks == 78 || ticks == 79)
        let delay = Duration.milliseconds((padded ? ticks - 75 : ticks) * 10)
        return Frame(image: image, index: index, count: count, delay: delay)
    }
}

/// A loaded clip always has a visible frame, including during a restart.
struct MayaPlayback {
    private let first: MayaAnimation.Frame
    private(set) var frame: MayaAnimation.Frame
    private(set) var revision = 0
    var playing: Bool

    init(first: MayaAnimation.Frame, poster: MayaAnimation.Frame? = nil) {
        self.first = first
        frame = poster ?? first
        playing = poster == nil
    }

    mutating func restart() {
        revision += 1
        frame = first
        playing = true
    }

    func interval(slow: Bool) -> Duration {
        slow ? frame.delay * 2 : frame.delay
    }

    func next(using decoder: MayaAnimation) async throws -> MayaAnimation.Frame {
        if frame.index == frame.count - 1 { return first }
        return try await decoder.frame(at: frame.index + 1)
    }

    mutating func present(_ next: MayaAnimation.Frame, for revision: Int) {
        // A previously scheduled frame can wake before SwiftUI cancels the old task.
        guard playing, self.revision == revision else { return }
        frame = next
    }
}

struct MayaPlayer: View {
    let sign: GestureModel
    var suspended = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var decoder = MayaAnimation()
    @State private var playback: MayaPlayback?
    @State private var slow = false
    @State private var failed = false
    @State private var retry = 0

    private struct ClockKey: Equatable {
        let playing: Bool
        let slow: Bool
        let revision: Int
    }

    var body: some View {
        let playing = playback?.playing == true
        let key = ClockKey(playing: playing && scenePhase == .active && !suspended,
                           slow: slow, revision: playback?.revision ?? 0)
        VStack(spacing: 6) {
            Color(red: 1, green: 0.976, blue: 0.941)
                .aspectRatio(360 / 380, contentMode: .fit)
                .overlay {
                    if failed {
                        VStack(spacing: 12) {
                            Label("Анимация недоступна", systemImage: "exclamationmark.circle")
                            Button("Повторить") { retry += 1 }
                                .buttonStyle(.bordered)
                        }
                    } else if let frame = playback?.frame {
                        Image(decorative: frame.image, scale: 2)
                            .resizable()
                            .scaledToFit()
                            .transaction { $0.animation = nil }
                            .accessibilityHidden(true)
                    } else {
                        ProgressView("Загружаем пример…")
                    }
                }
                .clipShape(.rect(cornerRadius: 20))
                .frame(maxWidth: 380)
            if !failed {
                HStack(spacing: 14) {
                    Button {
                        playback?.restart()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .frame(width: 48, height: 44)
                    }
                    .accessibilityLabel("Показать сначала")
                    Button {
                        playback?.playing.toggle()
                    } label: {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .frame(width: 62, height: 44)
                            .foregroundStyle(.white)
                            .background(Color(red: 0, green: 0.40, blue: 0.37), in: Capsule())
                    }
                    .accessibilityLabel(playing ? "Пауза" : "Воспроизвести")
                    Button {
                        slow.toggle()
                    } label: {
                        Text(slow ? "0,5×" : "1×")
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .frame(width: 48, height: 44)
                    }
                    .accessibilityLabel("Скорость")
                    .accessibilityValue(slow ? "Замедленная" : "Обычная")
                }
                .font(.headline)
                .buttonStyle(.plain)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .disabled(playback == nil)
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: retry) {
            guard playback == nil || failed else { return }
            failed = false
            do {
                let url = sign.clip.flatMap { Bundle.main.url(forResource: $0, withExtension: "gif") }
                let first = try await decoder.load(url: url, poster: false)
                let poster = reduceMotion && retry == 0 ? try await decoder.frame(at: first.count / 3) : nil
                try Task.checkCancellation()
                playback = MayaPlayback(first: first, poster: poster)
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
        .task(id: key) {
            guard key.playing else { return }
            let clock = ContinuousClock()
            var deadline = clock.now
            do {
                while let current = playback, current.playing, current.revision == key.revision, !Task.isCancelled {
                    deadline += current.interval(slow: key.slow)
                    let next = try await current.next(using: decoder)
                    try await clock.sleep(until: deadline)
                    try Task.checkCancellation()
                    playback?.present(next, for: key.revision)
                    // Preserve every pose rather than skipping ahead after a stall.
                    if deadline < clock.now - .milliseconds(32) { deadline = clock.now }
                }
            } catch {
                if !Task.isCancelled, playback?.revision == key.revision {
                    playback = nil
                    failed = true
                }
            }
        }
        .onChange(of: reduceMotion) { if reduceMotion { playback?.playing = false } }
    }
}
