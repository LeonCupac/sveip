import MediaPlayer

/// Spiller sangen på kortet fra et stykke ut i låten.
@MainActor
final class PreviewPlayer: ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var failed = false

    private let player = MPMusicPlayerController.applicationQueuePlayer
    private var token = 0
    private var wantsPlayback = false
    private var hasSeeked = false
    private var currentID: String?
    private var observer: NSObjectProtocol?

    init() {
        player.beginGeneratingPlaybackNotifications()
        observer = NotificationCenter.default.addObserver(
            forName: .MPMusicPlayerControllerPlaybackStateDidChange,
            object: player,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.syncState() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    var currentTime: Double {
        let time = player.currentPlaybackTime
        return time.isFinite ? max(time, 0) : 0
    }

    func play(_ track: Track, from offset: Double) {
        // Korte sanger starter tidligere, så det alltid er noe igjen å høre på.
        let duration = track.item.playbackDuration
        start(track, at: duration > 0 ? min(offset, duration * 0.4) : offset)
    }

    func seek(_ track: Track, to time: Double) {
        if currentID == track.id, player.playbackState == .playing || player.playbackState == .paused {
            hasSeeked = true
            player.currentPlaybackTime = time
        } else {
            start(track, at: time)
        }
    }

    private func start(_ track: Track, at start: Double) {
        token += 1
        let mine = token
        currentID = track.id
        failed = false
        wantsPlayback = true
        hasSeeked = false

        let descriptor = MPMusicPlayerMediaItemQueueDescriptor(
            itemCollection: MPMediaItemCollection(items: [track.item])
        )
        descriptor.startItem = track.item
        descriptor.setStartTime(start, for: track.item)
        player.repeatMode = .none
        player.shuffleMode = .off
        player.setQueue(with: descriptor)
        player.prepareToPlay { [weak self] error in
            Task { @MainActor in
                guard let self, self.token == mine else { return }
                if error != nil {
                    self.failed = true
                    self.isPlaying = false
                    return
                }
                guard self.wantsPlayback else { return }
                self.player.play()
                await self.ensureStart(start, token: mine)
            }
        }
    }

    /// Starttiden i køen blir ikke alltid fulgt for strømmede sanger. Da spoler vi selv.
    private func ensureStart(_ start: Double, token mine: Int) async {
        for _ in 0..<12 {
            try? await Task.sleep(for: .milliseconds(250))
            guard token == mine, wantsPlayback, !hasSeeked else { return }
            guard player.playbackState == .playing else { continue }
            if player.currentPlaybackTime < start - 2 {
                player.currentPlaybackTime = start
            }
            return
        }
    }

    func toggle(_ track: Track, from offset: Double) {
        if isPlaying {
            pause()
        } else if currentID == track.id, !failed, player.playbackState == .paused {
            wantsPlayback = true
            player.play()
        } else {
            play(track, from: offset)
        }
    }

    func pause() {
        wantsPlayback = false
        player.pause()
    }

    func stop() {
        token += 1
        wantsPlayback = false
        currentID = nil
        player.stop()
    }

    private func syncState() {
        isPlaying = player.playbackState == .playing
    }
}
