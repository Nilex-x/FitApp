import MediaPlayer
import Observation
import UIKit

/// Pilote l'app Musique d'Apple. N'agit pas sur Spotify ni les autres lecteurs.
@MainActor @Observable
final class MusicController {
    static let shared = MusicController()

    private(set) var authorized = false
    private(set) var title: String?
    private(set) var artist: String?
    private(set) var artwork: UIImage?
    private(set) var isPlaying = false

    @ObservationIgnored private var player: MPMusicPlayerController?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    #if targetEnvironment(simulator)
    static let isAvailable = false
    #else
    static let isAvailable = true
    #endif

    var denied: Bool {
        let status = MPMediaLibrary.authorizationStatus()
        return status == .denied || status == .restricted
    }

    /// Démarre sans rien demander si l'accès est déjà accordé.
    func startIfAuthorized() {
        guard Self.isAvailable, MPMediaLibrary.authorizationStatus() == .authorized else { return }
        authorized = true
        if player == nil {
            let player = MPMusicPlayerController.systemMusicPlayer
            self.player = player
            player.beginGeneratingPlaybackNotifications()
            observers = [
                Notification.Name.MPMusicPlayerControllerNowPlayingItemDidChange,
                .MPMusicPlayerControllerPlaybackStateDidChange,
            ].map { name in
                NotificationCenter.default.addObserver(forName: name, object: player, queue: .main) { _ in
                    MainActor.assumeIsolated { MusicController.shared.refresh() }
                }
            }
        }
        refresh()
    }

    func requestAccess() {
        // iOS rappelle hors du fil principal : sans @Sendable, Swift 6 arrêterait l'app.
        MPMediaLibrary.requestAuthorization { @Sendable _ in
            Task { @MainActor in MusicController.shared.startIfAuthorized() }
        }
    }

    func playPause() {
        if isPlaying { player?.pause() } else { player?.play() }
    }

    func next() { player?.skipToNextItem() }
    func previous() { player?.skipToPreviousItem() }

    private func refresh() {
        guard let player else { return }
        let item = player.nowPlayingItem
        title = item?.title
        artist = item?.artist
        artwork = item?.artwork?.image(at: CGSize(width: 120, height: 120))
        isPlaying = player.playbackState == .playing
    }
}
