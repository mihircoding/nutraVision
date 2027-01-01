import AVKit
import Observation
import SwiftUI

/// Plays the how-to video that ships in the app, and knows which chapter is on.
@Observable
@MainActor
final class HowToPlayer {
    /// Nil until the first play.
    private(set) var player: AVPlayer?
    private(set) var chapter: HowToChapter?
    private(set) var failed = false
    @ObservationIgnored fileprivate var isFullScreen = false
    @ObservationIgnored private var clock: PlayerClock?

    func play(from start: HowToChapter? = nil) {
        guard let player = player ?? load() else {
            failed = true
            return
        }
        // .playback is heard with the silent switch on. Voice mode sets its own category whenever it starts.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
        if let start {
            chapter = start
            player.seek(to: CMTime(seconds: start.start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()
    }

    /// Call when the screen goes away. Full screen also hides the screen, but the video goes on.
    func leave() {
        guard let player, !isFullScreen else { return }
        player.pause()
        let session = AVAudioSession.sharedInstance()
        guard session.category == .playback else { return }  // voice mode has taken over
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        try? session.setCategory(.soloAmbient, mode: .default)  // what iOS starts an app with
    }

    private func load() -> AVPlayer? {
        guard let url = Bundle.main.url(forResource: "how-to", withExtension: "mp4") else { return nil }
        let new = AVPlayer(url: url)
        clock = PlayerClock(new) { [weak self] seconds in
            MainActor.assumeIsolated {  // it ticks on the main queue
                guard let self, let now = HowToChapter.at(seconds), now.id != self.chapter?.id else { return }
                self.chapter = now
            }
        }
        player = new
        return new
    }
}

/// Reports the time twice a second. AVPlayer asks for its observer to be removed, which happens in `deinit`.
private final class PlayerClock {
    private let player: AVPlayer
    private var observer: Any?

    init(_ player: AVPlayer, onTick: @escaping @Sendable (Double) -> Void) {
        self.player = player
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 2), queue: .main) { onTick($0.seconds) }
    }

    deinit {
        if let observer { player.removeTimeObserver(observer) }
    }
}

/// The system player, with its usual controls and full screen button.
struct HowToPlayerView: UIViewControllerRepresentable {
    let model: HowToPlayer

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = model.player
        controller.delegate = context.coordinator
        controller.allowsPictureInPicturePlayback = false
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, AVPlayerViewControllerDelegate {
        private let model: HowToPlayer

        init(model: HowToPlayer) { self.model = model }

        func playerViewController(_ playerViewController: AVPlayerViewController,
                                  willBeginFullScreenPresentationWithAnimationCoordinator coordinator: UIViewControllerTransitionCoordinator) {
            model.isFullScreen = true
        }

        func playerViewController(_ playerViewController: AVPlayerViewController,
                                  willEndFullScreenPresentationWithAnimationCoordinator coordinator: UIViewControllerTransitionCoordinator) {
            let model = model
            // Swiping down can be called off halfway; then the video is still full screen.
            coordinator.animate(alongsideTransition: nil) { context in
                if !context.isCancelled { model.isFullScreen = false }
            }
        }
    }
}
