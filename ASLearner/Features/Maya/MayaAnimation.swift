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

    mutating func pauseForStep(_ offset: Int) -> Int {
        playing = false
        revision += 1
        return (frame.index + offset + frame.count) % frame.count
    }

    mutating func showStill(_ next: MayaAnimation.Frame, for revision: Int) {
        guard !playing, self.revision == revision else { return }
        frame = next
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

/// A single decoded Maya sample. Never populated from the camera or written to disk.
struct MayaSample {
    let frame: MayaAnimation.Frame
    let slow: Bool
    let playing: Bool
}

/// Held above any transient sheet content when comparing samples. Only
/// the player observes the frame clock. Its parent can resize independently.
@MainActor @Observable
final class MayaPlayerState {
    let decoder = MayaAnimation()
    var playback: MayaPlayback?
    var slow = false
    var failed = false
    var retry = 0
    var step: Int?
}

struct MayaPlayer: View {
    let sign: GestureModel
    var suspended = false
    var initial: MayaSample?
    var pin: ((MayaSample) -> Void)?
    var replacing = false
    var activate: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var type
    @State private var local = MayaPlayerState()
    var retained: MayaPlayerState?
    private var player: MayaPlayerState { retained ?? local }

    private struct ClockKey: Equatable {
        let playing: Bool
        let slow: Bool
        let revision: Int
    }

    var body: some View {
        let playing = player.playback?.playing == true
        let key = ClockKey(playing: playing && scenePhase == .active && !suspended,
                           slow: player.slow, revision: player.playback?.revision ?? 0)
        VStack(spacing: 6) {
            if player.failed {
                VStack(spacing: 12) {
                    Label("Анимация недоступна", systemImage: "exclamationmark.circle")
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Повторить") { player.retry += 1 }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                }
                .padding()
                .frame(maxWidth: 380)
                .background(.regularMaterial, in: .rect(cornerRadius: 20))
            } else {
                Color(red: 1, green: 0.976, blue: 0.941)
                    .aspectRatio(360 / 380, contentMode: .fit)
                    .overlay {
                        if let frame = player.playback?.frame {
                            Image(frame.image, scale: 2, label: Text("Показ жеста «\(sign.russianName)»"))
                                .resizable()
                                .scaledToFit()
                                .transaction { $0.animation = nil }
                        } else {
                            ProgressView("Загружаем пример…")
                        }
                    }
                    .clipShape(.rect(cornerRadius: 20))
                    .frame(maxWidth: 380)
            }
            if let activate {
                Button(action: activate) {
                    Label("Выбрать жест", systemImage: "play.circle")
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                }
                .accessibilityLabel("Выбрать жест «\(sign.russianName)»")
                .buttonStyle(.bordered)
            } else if !player.failed {
                HStack(spacing: pin == nil ? 14 : 6) {
                    Button {
                        player.step = nil
                        player.playback?.restart()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .frame(width: 48, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Показать сначала")
                    Button {
                        player.step = nil
                        player.playback?.playing.toggle()
                    } label: {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .frame(width: 62, height: 44)
                            .foregroundStyle(.white)
                            .background(Color(red: 0, green: 0.40, blue: 0.37), in: Capsule())
                    }
                    .accessibilityLabel(playing ? "Пауза" : "Воспроизвести")
                    if !type.isAccessibilitySize { speedButton }
                    if let pin {
                        let label = replacing ? "Заменить кадр" : "Зафиксировать кадр"
                        Button {
                            guard let playback = player.playback else { return }
                            pin(MayaSample(frame: playback.frame, slow: player.slow, playing: playing))
                        } label: {
                            Image(systemName: replacing ? "arrow.triangle.2.circlepath" : "pin")
                                .frame(width: 44, height: 44)
                                .background(.tint.opacity(0.12), in: .circle)
                        }
                        .accessibilityLabel(Text(label))
                        .accessibilityIdentifier("study.pin")
                        .help(Text(label))
                    }
                }
                .font(.headline)
                .buttonStyle(.plain)
                .imageScale(.medium)
                .disabled(player.playback == nil || player.step != nil)
                if type.isAccessibilitySize {
                    speedButton
                        .font(.headline)
                        .buttonStyle(.plain)
                        .disabled(player.playback == nil || player.step != nil)
                }
                if replacing, let playback = player.playback {
                    HStack {
                        stepButton(-1, "Предыдущий кадр", "chevron.left")
                        Text("\(playback.frame.index + 1) / \(playback.frame.count)")
                            .font(.subheadline.monospacedDigit())
                            .accessibilityLabel("Кадр \(playback.frame.index + 1) из \(playback.frame.count)")
                            .accessibilityIdentifier("study.position")
                        stepButton(1, "Следующий кадр", "chevron.right")
                    }
                    .disabled(player.step != nil)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: player.retry) {
            guard player.playback == nil || player.failed else { return }
            player.failed = false
            do {
                let url = sign.clip.flatMap { Bundle.main.url(forResource: $0, withExtension: "gif") }
                let first = try await player.decoder.load(url: url, poster: false)
                let poster = reduceMotion && player.retry == 0 ? try await player.decoder.frame(at: first.count / 3) : nil
                try Task.checkCancellation()
                var loaded = MayaPlayback(first: first, poster: initial?.frame ?? poster)
                if let initial {
                    player.slow = initial.slow
                    loaded.playing = initial.playing && !reduceMotion
                }
                player.playback = loaded
            } catch {
                if !Task.isCancelled { player.failed = true }
            }
        }
        .task(id: player.step) {
            guard let targetIndex = player.step, let revision = player.playback?.revision else { return }
            defer { if player.step == targetIndex { player.step = nil } }
            do {
                let target = try await player.decoder.frame(at: targetIndex)
                try Task.checkCancellation()
                player.playback?.showStill(target, for: revision)
            } catch {
                if !Task.isCancelled { player.failed = true }
            }
        }
        .task(id: key) {
            guard key.playing else { return }
            let clock = ContinuousClock()
            var deadline = clock.now
            do {
                while let current = player.playback, current.playing, current.revision == key.revision, !Task.isCancelled {
                    deadline += current.interval(slow: key.slow)
                    let next = try await current.next(using: player.decoder)
                    try await clock.sleep(until: deadline)
                    try Task.checkCancellation()
                    player.playback?.present(next, for: key.revision)
                    // Preserve every pose rather than skipping ahead after a stall.
                    if deadline < clock.now - .milliseconds(32) { deadline = clock.now }
                }
            } catch {
                if !Task.isCancelled, player.playback?.revision == key.revision {
                    player.playback = nil
                    player.failed = true
                }
            }
        }
        .onChange(of: reduceMotion) { if reduceMotion { player.playback?.playing = false } }
    }

    private var speedButton: some View {
        Button { player.slow.toggle() } label: {
            Text(player.slow ? "0,5×" : "1×")
                .monospacedDigit()
                .fixedSize()
                .frame(minWidth: 48, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Скорость")
        .accessibilityValue(player.slow ? "Замедленная" : "Обычная")
    }

    private func stepButton(_ offset: Int, _ label: String, _ icon: String) -> some View {
        Button {
            player.step = player.playback?.pauseForStep(offset)
        } label: {
            Image(systemName: icon).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(Text(label))
    }
}
