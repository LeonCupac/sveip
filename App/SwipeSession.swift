import MediaPlayer

/// Valgene for én spilleliste. Lagres etter hvert sveip, så man kan fortsette senere.
@MainActor
final class SwipeSession: ObservableObject {
    private struct Saved: Codable {
        var history: [String] = []
        var keep: [String: Bool] = [:]
        /// Byttes når valgene endres, så en halvferdig kopi aldri blandes med nye valg.
        var copyID = UUID()
        var createdName: String?
    }

    let playlist: PlaylistInfo
    let tracks: [Track]
    @Published private var saved: Saved
    @Published private(set) var queue: [Track] = []

    init(playlist: PlaylistInfo) {
        self.playlist = playlist
        tracks = Track.tracks(from: playlist.items)
        if let data = UserDefaults.standard.data(forKey: Self.key(playlist.id)),
           let stored = try? JSONDecoder().decode(Saved.self, from: data) {
            saved = stored
        } else {
            saved = Saved()
        }
        rebuildQueue()
    }

    private static func key(_ id: MPMediaEntityPersistentID) -> String { "session-\(id)" }

    var current: Track? { queue.first }
    var decidedCount: Int { tracks.count - queue.count }
    var canUndo: Bool { !saved.history.isEmpty && saved.createdName == nil }
    var createdName: String? { saved.createdName }
    var copyID: UUID { saved.copyID }
    var removed: [Track] { tracks.filter { saved.keep[$0.id] == false } }
    /// Sanger som ikke er sveipet ennå, regnes som beholdt.
    var kept: [Track] { tracks.filter { saved.keep[$0.id] != false } }

    func decide(keep: Bool) {
        guard let track = queue.first else { return }
        saved.keep[track.id] = keep
        saved.copyID = UUID()
        saved.history.append(track.id)
        queue.removeFirst()
        store()
    }

    func undo() {
        guard canUndo, let last = saved.history.popLast() else { return }
        saved.keep[last] = nil
        saved.copyID = UUID()
        rebuildQueue()
        store()
    }

    func restore(_ track: Track) {
        saved.keep[track.id] = true
        saved.copyID = UUID()
        store()
    }

    func markCreated(name: String) {
        saved.createdName = name
        store()
    }

    func reset() {
        saved = Saved()
        rebuildQueue()
        store()
    }

    private func rebuildQueue() {
        let undecided = tracks.filter { saved.keep[$0.id] == nil }
        queue = undecided
    }

    private func store() {
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: Self.key(playlist.id))
        }
    }
}
