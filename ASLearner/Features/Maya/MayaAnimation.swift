import Foundation
import ImageIO
import SwiftUI

/// Keep only the current and next image decoded. Decoding all frames of a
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
        return Frame(image: image, index: index, count: CGImageSourceGetCount(source), delay: .seconds(seconds))
    }
}

struct MayaPlayer: View {
    let sign: GestureModel
    var suspended = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var decoder = MayaAnimation()
    @State private var frame: MayaAnimation.Frame?
    @State private var playing = false
    @State private var slow = false
    @State private var failed = false
    @State private var revision = 0

    private struct Playback: Equatable {
        let playing: Bool
        let slow: Bool
        let revision: Int
    }

    var body: some View {
        VStack(spacing: 6) {
            Color(red: 1, green: 0.976, blue: 0.941)
                .aspectRatio(360 / 380, contentMode: .fit)
                .overlay {
                    if failed {
                        VStack(spacing: 12) {
                            Label("Анимация недоступна", systemImage: "exclamationmark.circle")
                            Button("Повторить") { revision += 1 }
                                .buttonStyle(.bordered)
                        }
                    } else if let frame {
                        Image(decorative: frame.image, scale: 2)
                            .resizable()
                            .scaledToFit()
                            .accessibilityHidden(true)
                    } else {
                        ProgressView("Загружаем пример…")
                    }
                }
                .clipShape(.rect(cornerRadius: 20))
                .frame(maxWidth: 320)
            if !failed {
                HStack(spacing: 14) {
                    Button {
                        revision += 1
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .frame(width: 48, height: 44)
                    }
                    .accessibilityLabel("Показать сначала")
                    Button {
                        playing.toggle()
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
                            .frame(width: 48, height: 44)
                    }
                    .accessibilityLabel("Скорость")
                    .accessibilityValue(slow ? "Замедленная" : "Обычная")
                }
                .font(.headline)
                .buttonStyle(.plain)
                .disabled(frame == nil)
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: revision) {
            failed = false
            playing = false
            frame = nil
            do {
                let url = sign.clip.flatMap { Bundle.main.url(forResource: $0, withExtension: "gif") }
                let first = try await decoder.load(url: url, poster: reduceMotion && revision == 0)
                try Task.checkCancellation()
                frame = first
                playing = !reduceMotion || revision > 0
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
        .task(id: Playback(playing: playing && scenePhase == .active && !suspended, slow: slow, revision: revision)) {
            guard playing, scenePhase == .active, !suspended else { return }
            let clock = ContinuousClock()
            var deadline = clock.now
            do {
                while let current = frame, !Task.isCancelled {
                    deadline += slow ? current.delay * 2 : current.delay
                    let next = try await decoder.frame(at: (current.index + 1) % current.count)
                    try await clock.sleep(until: deadline)
                    try Task.checkCancellation()
                    frame = next
                    // Preserve every pose rather than skipping ahead after a stall.
                    if deadline < clock.now - .milliseconds(32) { deadline = clock.now }
                }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
        .onChange(of: reduceMotion) { if reduceMotion { playing = false } }
    }
}
