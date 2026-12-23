#if DEBUG
import MediaPlayer

/// Eksempelsanger til skjermbilder i simulatoren, som ikke har noe musikkbibliotek.
enum Demo {
    static let playlist = PlaylistInfo(id: 1, name: "Trening", items: (1...12).map(DemoItem.init))
}

private final class DemoItem: MPMediaItem, @unchecked Sendable {
    private let number: Int

    init(_ number: Int) {
        self.number = number
        super.init()
    }

    required init?(coder: NSCoder) { nil }

    override var persistentID: MPMediaEntityPersistentID { MPMediaEntityPersistentID(number) }
    override var title: String? { "Eksempelsang \(number)" }
    override var artist: String? { "Artist" }
    override var albumTitle: String? { "Album" }
    override var playbackDuration: TimeInterval { 200 }
    override var artwork: MPMediaItemArtwork? { nil }
}
#endif
