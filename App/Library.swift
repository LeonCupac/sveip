import MediaPlayer

/// En plass i en spilleliste. Samme sang kan ligge flere ganger, så nøkkelen
/// består av sangens id og hvilken forekomst det er.
struct Track: Identifiable {
    let id: String
    let item: MPMediaItem

    var title: String { item.title ?? "Ukjent tittel" }
    var artist: String { item.artist ?? "Ukjent artist" }
    var album: String { item.albumTitle ?? "" }

    static func tracks(from items: [MPMediaItem]) -> [Track] {
        var seen: [MPMediaEntityPersistentID: Int] = [:]
        return items.map { item in
            let n = seen[item.persistentID, default: 0]
            seen[item.persistentID] = n + 1
            return Track(id: "\(item.persistentID)#\(n)", item: item)
        }
    }
}

struct PlaylistInfo: Identifiable, Hashable {
    let id: MPMediaEntityPersistentID
    let name: String
    let items: [MPMediaItem]

    static func == (a: PlaylistInfo, b: PlaylistInfo) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum Library {
    static func requestAccess() async -> MPMediaLibraryAuthorizationStatus {
        await withCheckedContinuation { continuation in
            MPMediaLibrary.requestAuthorization { continuation.resume(returning: $0) }
        }
    }

    static func loadPlaylists() async -> [PlaylistInfo] {
        await Task.detached(priority: .userInitiated) {
            let query = MPMediaQuery.playlists()
            let playlists = (query.collections ?? []).compactMap { $0 as? MPMediaPlaylist }
            return playlists
                .filter { ($0.value(forProperty: "isFolder") as? Bool) != true }
                .map { PlaylistInfo(id: $0.persistentID, name: $0.name ?? "Uten navn", items: $0.items) }
                .filter { !$0.items.isEmpty }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }.value
    }

    /// Lager spillelisten, eller fortsetter på den hvis et tidligere forsøk stoppet halvveis.
    static func createPlaylist(
        uuid: UUID,
        name: String,
        items: [MPMediaItem],
        progress: @escaping @MainActor (Int) -> Void
    ) async throws {
        let metadata = MPMediaPlaylistCreationMetadata(name: name)
        metadata.descriptionText = "Ryddet med Sveip"
        let playlist = try await MPMediaLibrary.default().getPlaylist(with: uuid, creationMetadata: metadata)

        var remaining = items
        for existing in playlist.items {
            if let index = remaining.firstIndex(where: { $0.persistentID == existing.persistentID }) {
                remaining.remove(at: index)
            }
        }

        var done = items.count - remaining.count
        await progress(done)
        while !remaining.isEmpty {
            let batch = Array(remaining.prefix(50))
            try await add(batch, to: playlist)
            remaining.removeFirst(batch.count)
            done += batch.count
            await progress(done)
        }
    }

    private static func add(_ items: [MPMediaItem], to playlist: MPMediaPlaylist) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            playlist.add(items) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
}
