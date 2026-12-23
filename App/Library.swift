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
    /// Smarte lister og Genius-lister, der Musikk selv velger sangene.
    var isAutomatic = false

    static func == (a: PlaylistInfo, b: PlaylistInfo) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// Hvilke andre spillelister en sang ligger i.
struct Memberships {
    struct Lists {
        var manual: [String] = []
        var automatic: [String] = []
    }

    private var byKey: [String: Lists] = [:]

    init(playlists: [PlaylistInfo]) {
        for playlist in playlists {
            for key in Set(playlist.items.flatMap(Self.keys)) {
                if playlist.isAutomatic {
                    byKey[key, default: Lists()].automatic.append(playlist.name)
                } else {
                    byKey[key, default: Lists()].manual.append(playlist.name)
                }
            }
        }
    }

    func lists(for item: MPMediaItem) -> Lists {
        let found = Self.keys(item).compactMap { byKey[$0] }
        return Lists(
            manual: Self.unique(found.flatMap(\.manual)),
            automatic: Self.unique(found.flatMap(\.automatic))
        )
    }

    /// Samme sang kan ha ulik id i biblioteket, så id-en i Apple Music sjekkes også.
    static func keys(_ item: MPMediaItem) -> [String] {
        let store = item.playbackStoreID
        let library = "lib-\(item.persistentID)"
        return store.isEmpty || store == "0" ? [library] : [library, "store-\(store)"]
    }

    private static func unique(_ names: [String]) -> [String] {
        Set(names).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

enum Library {
    static func memberships(excluding id: MPMediaEntityPersistentID) async -> Memberships {
        let playlists = await loadPlaylists()
        return await Task.detached(priority: .userInitiated) {
            Memberships(playlists: playlists.filter { $0.id != id })
        }.value
    }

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
                .map {
                    PlaylistInfo(
                        id: $0.persistentID,
                        name: $0.name ?? "Uten navn",
                        items: $0.items,
                        isAutomatic: !$0.playlistAttributes.isDisjoint(with: [.smart, .genius])
                    )
                }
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
