import AVFoundation
import Combine
import SwiftUI
import UIKit

/// The host gives each reviewed slot and retry a distinct view identity.
struct ReviewClip: View {
    let url: URL
    let videoWidth: CGFloat
    let onComplete: () -> Void
    let onFailure: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var playback = ReviewClipPlayback()
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        VStack(spacing: 8) {
            Color(red: 1, green: 0.976, blue: 0.941)
                .aspectRatio(360 / 380, contentMode: .fit)
                .frame(maxWidth: videoWidth)
                .overlay { ReviewClipSurface(video: playback.video) }
                .clipShape(.rect(cornerRadius: 20))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Видео с жестом")
                .accessibilityAddTraits(.isImage)
            GlassEffectContainer(spacing: 8) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { controls }.fixedSize()
                    VStack(spacing: 8) { controls }
                }
                .font(.headline)
                .tint(Color.mayaTeal)
            }
            .frame(maxWidth: .infinity)
            .disabled(!playback.ready || scenePhase != .active)
        }
        .onAppear { playback.open(url, onComplete: onComplete, onFailure: onFailure) }
        .onChange(of: scenePhase) { if scenePhase != .active { playback.pause() } }
        .onDisappear { playback.close() }
    }

    @ViewBuilder private var controls: some View {
        Button(action: playback.restart) {
            Image(systemName: "arrow.counterclockwise").frame(minWidth: 22, minHeight: 24)
        }
        .buttonBorderShape(.circle)
        .modifier(TransportStyle(opaque: opaque))
        .accessibilityLabel("Показать сначала")
        Button(action: playback.toggle) {
            Image(systemName: playback.playing ? "pause.fill" : "play.fill")
                .frame(minWidth: 34, minHeight: 24)
        }
        .modifier(TransportStyle(opaque: opaque, primary: true))
        .accessibilityLabel(playback.playing ? "Пауза" : "Воспроизвести")
        Button(action: playback.changeSpeed) {
            Text(playback.slow ? "0,5×" : "1×")
                .font(.subheadline.bold())
                .monospacedDigit()
                .frame(minWidth: 34, minHeight: 24)
        }
        .modifier(TransportStyle(opaque: opaque))
        .accessibilityLabel("Скорость")
        .accessibilityValue(playback.slow ? "0,5×, замедленная" : "1×, обычная")
        .accessibilityHint("Изменить скорость")
    }

    private struct TransportStyle: ViewModifier {
        let opaque: Bool
        var primary = false

        func body(content: Content) -> some View {
            Group {
                if opaque {
                    if primary { content.buttonStyle(.borderedProminent) }
                    else { content.buttonStyle(.bordered) }
                } else {
                    if primary { content.buttonStyle(.glassProminent) }
                    else { content.buttonStyle(.glass) }
                }
            }
            .controlSize(.large)
            .foregroundStyle(primary ? .white : Color.mayaTeal)
        }
    }
}

/// A bare layer keeps file names, transport metadata and seeking out of the prompt.
private struct ReviewClipSurface: UIViewRepresentable {
    let video: AVPlayerLayer

    final class Surface: UIView {
        weak var video: AVPlayerLayer?

        override func layoutSubviews() {
            super.layoutSubviews()
            video?.frame = bounds
        }
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.video = video
        view.layer.addSublayer(video)
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {}
}

@MainActor
final class ReviewClipPlayback: ObservableObject {
    let player = AVPlayer()
    let video = AVPlayerLayer()
    @Published private(set) var ready = false
    @Published private(set) var playing = false
    @Published private(set) var slow = false

    private var onComplete: (() -> Void)?
    private var onFailure: (() -> Void)?
    private var observers: Set<AnyCancellable> = []
    private var timeout: Task<Void, Never>?
    private var rate: Float { slow ? 0.5 : 1 }

    init() {
        player.actionAtItemEnd = .pause
        player.allowsExternalPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        player.appliesMediaSelectionCriteriaAutomatically = false
        player.isMuted = true
        video.videoGravity = .resizeAspect
    }

    func open(_ url: URL, onComplete: @escaping () -> Void, onFailure: @escaping () -> Void) {
        close()
        guard url.isFileURL, url.host?.isEmpty != false, url.query == nil, url.fragment == nil,
              url.pathExtension.lowercased() == "mp4",
              (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
            onFailure()
            return
        }
        self.onComplete = onComplete
        self.onFailure = onFailure
        video.player = player
        load(AVURLAsset(url: url, options: [
            AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue,
            AVURLAssetOverrideMIMETypeKey: "video/mp4"
        ]))
    }

    func pause() {
        playing = false
        player.pause()
        if ready { cancelTimeout() }
    }

    func toggle() {
        guard ready, let item = player.currentItem else { return }
        if playing {
            pause()
        } else {
            playing = true
            if item.currentTime() >= item.duration {
                load(item.asset)
            } else {
                player.rate = rate
                if player.timeControlStatus != .playing { watch(item) }
            }
        }
    }

    func restart() {
        guard ready, let item = player.currentItem else { return }
        load(item.asset)
    }

    func changeSpeed() {
        guard ready else { return }
        slow.toggle()
        if playing { player.rate = rate }
    }

    func close() {
        onComplete = nil
        onFailure = nil
        observers.removeAll()
        cancelTimeout()
        pause()
        player.replaceCurrentItem(with: nil)
        video.player = nil
        ready = false
        slow = false
    }

    // A fresh item on every restart invalidates queued events from the previous pass.
    private func load(_ asset: AVAsset) {
        observers.removeAll()
        cancelTimeout()
        player.pause()
        ready = false
        let item = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: item)
        let center = NotificationCenter.default
        for name in [AVPlayerItem.didPlayToEndTimeNotification, AVPlayerItem.failedToPlayToEndTimeNotification,
                     AVPlayerItem.playbackStalledNotification] {
            center.publisher(for: name, object: item)
                .receive(on: DispatchQueue.main)
                .sink { [weak self, weak item] _ in
                    guard let self, let item, player.currentItem === item else { return }
                    guard name == AVPlayerItem.didPlayToEndTimeNotification else { fail(); return }
                    let time = item.currentTime()
                    guard ready, playing, video.isReadyForDisplay, item.status == .readyToPlay,
                          player.status == .readyToPlay, item.duration.isNumeric, item.duration > .zero,
                          time.isNumeric, time >= item.duration else { return }
                    pause()
                    let complete = onComplete
                    onComplete = nil
                    complete?()
                }.store(in: &observers)
        }
        Publishers.CombineLatest4(
            item.publisher(for: \.status), player.publisher(for: \.status),
            video.publisher(for: \.isReadyForDisplay), player.publisher(for: \.timeControlStatus)
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self, weak item] _ in
            guard let self, let item, player.currentItem === item else { return }
            if item.status == .failed || player.status == .failed {
                fail()
                return
            }
            if !ready, item.status == .readyToPlay, video.isReadyForDisplay {
                guard item.duration.isNumeric, item.duration > .zero else { fail(); return }
                ready = true
                if playing { player.rate = rate }
            }
            if !ready || (playing && (!video.isReadyForDisplay || player.timeControlStatus != .playing)) {
                watch(item)
            } else {
                cancelTimeout()
            }
        }.store(in: &observers)
        watch(item)
    }

    private func watch(_ item: AVPlayerItem) {
        guard timeout == nil else { return }
        timeout = Task { [weak self, weak item] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, let self, let item, player.currentItem === item else { return }
            fail()
        }
    }

    private func cancelTimeout() {
        timeout?.cancel()
        timeout = nil
    }

    private func fail() {
        let callback = onFailure
        close()
        callback?()
    }
}
