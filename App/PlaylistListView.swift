import MediaPlayer
import SwiftUI

struct PlaylistListView: View {
    @AppStorage("previewStart") private var previewStart = 30.0
    @Environment(\.scenePhase) private var scenePhase
    @State private var status = MPMediaLibrary.authorizationStatus()
    @State private var playlists: [PlaylistInfo] = []
    @State private var loading = true
    @State private var search = ""

    private var filtered: [PlaylistInfo] {
        search.isEmpty ? playlists : playlists.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Spillelister")
                .navigationDestination(for: PlaylistInfo.self) { SwipeView(playlist: $0) }
                .toolbar {
                    Menu {
                        Picker("Start sangen", selection: $previewStart) {
                            Text("30 sekunder inn").tag(30.0)
                            Text("45 sekunder inn").tag(45.0)
                            Text("1 minutt inn").tag(60.0)
                        }
                    } label: {
                        Label("Forhåndslytting", systemImage: "waveform")
                    }
                }
        }
        .task {
            await load()
            MPMediaLibrary.default().beginGeneratingLibraryChangeNotifications()
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .MPMediaLibraryDidChange)
                .debounce(for: .seconds(1), scheduler: RunLoop.main)
        ) { _ in
            Task { await load() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, status != .notDetermined { Task { await load() } }
        }
    }

    @ViewBuilder
    private var content: some View {
        if status == .denied || status == .restricted {
            ContentUnavailableView {
                Label("Ingen tilgang til musikken", systemImage: "music.note.list")
            } description: {
                Text("Slå på Medier og Apple Music for Sveip i Innstillinger.")
            } actions: {
                Button("Åpne Innstillinger") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        } else if loading {
            ProgressView("Henter spillelister")
        } else if playlists.isEmpty {
            ContentUnavailableView(
                "Fant ingen spillelister",
                systemImage: "music.note.list",
                description: Text("Sjekk at Synkroniser bibliotek er på under Musikk i Innstillinger.")
            )
        } else {
            List(filtered) { playlist in
                NavigationLink(value: playlist) {
                    HStack(spacing: 12) {
                        ArtworkView(item: playlist.items.first, size: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(playlist.name).lineLimit(1)
                            Text(playlist.items.count == 1 ? "1 sang" : "\(playlist.items.count) sanger")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Søk i spillelister")
            .refreshable { await load() }
        }
    }

    private func load() async {
        status = await Library.requestAccess()
        if status == .authorized { playlists = await Library.loadPlaylists() }
        loading = false
    }
}

struct ArtworkView: View {
    let item: MPMediaItem?
    let size: CGFloat
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Rectangle().fill(Color(.secondarySystemBackground))
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.3))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: size, height: size)
        .clipped()
        .accessibilityHidden(true)
        .task(id: item?.persistentID) {
            let item = item
            let side = size
            image = await Task.detached(priority: .userInitiated) {
                item?.artwork?.image(at: CGSize(width: side * 2, height: side * 2))
            }.value
        }
    }
}
