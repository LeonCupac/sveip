import MediaPlayer
import SwiftUI

private struct RemovedRow: Identifiable {
    let track: Track
    let lists: Memberships.Lists
    let alsoKept: Bool

    var id: String { track.id }
    var isElsewhere: Bool { alsoKept || !lists.manual.isEmpty }
}

struct SummaryView: View {
    @ObservedObject var session: SwipeSession
    @Binding var finishEarly: Bool
    @State private var name = ""
    @State private var working = false
    @State private var added = 0
    @State private var errorText: String?
    @State private var memberships: Memberships?
    @Environment(\.scenePhase) private var scenePhase

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        List {
            if let created = session.createdName {
                Section {
                    Label("«\(created)» er laget", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Sjekk kopien i Musikk. Når den ser riktig ut, kan du slette originalen der.")
                    Button("Åpne Musikk") {
                        if let url = URL(string: "music://") { UIApplication.shared.open(url) }
                    }
                }
            } else {
                Section {
                    LabeledContent("Beholdes", value: "\(session.kept.count)")
                    LabeledContent("Fjernes", value: "\(session.removed.count)")
                    if !session.queue.isEmpty {
                        Text("\(session.queue.count) sanger er ikke sveipet ennå. De blir med i kopien.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    TextField("Navn på kopien", text: $name)
                        .disabled(working)
                    Button {
                        Task { await create() }
                    } label: {
                        if working {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("Legger til \(added) av \(session.kept.count)")
                            }
                        } else {
                            Text("Lag ryddet spilleliste")
                        }
                    }
                    .disabled(working || trimmedName.isEmpty || session.kept.isEmpty)
                    if let errorText {
                        Text(errorText).font(.footnote).foregroundStyle(.red)
                    }
                } footer: {
                    Text("Originalen blir ikke endret.")
                }
                Section {
                    if finishEarly, !session.queue.isEmpty {
                        Button("Fortsett å sveipe") { finishEarly = false }
                    } else if session.canUndo {
                        Button("Angre siste sveip") { session.undo() }
                    }
                }
                .disabled(working)
            }

            removedSections
        }
        .task { await check() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await check() } }
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .MPMediaLibraryDidChange)
                .debounce(for: .seconds(1), scheduler: RunLoop.main)
        ) { _ in
            Task { await check() }
        }
        .navigationBarBackButtonHidden(working)
        .onAppear {
            if name.isEmpty { name = "\(session.playlist.name) (ryddet)" }
        }
    }

    @ViewBuilder
    private var removedSections: some View {
        let removed = session.removed
        if removed.isEmpty {
            EmptyView()
        } else if let memberships {
            let keptKeys = Set(session.kept.flatMap { Memberships.keys($0.item) })
            let rows = removed.map { track in
                RemovedRow(
                    track: track,
                    lists: memberships.lists(for: track.item),
                    alsoKept: !keptKeys.isDisjoint(with: Memberships.keys(track.item))
                )
            }
            let onlyHere = rows.filter { !$0.isElsewhere }
            let elsewhere = rows.filter(\.isElsewhere)
            if !onlyHere.isEmpty {
                Section {
                    ForEach(onlyHere) { row($0) }
                } header: {
                    Text("Bare i denne listen (\(onlyHere.count))")
                } footer: {
                    Text("Disse ligger ikke i noen av de andre spillelistene dine. Vil du slette dem helt, gjør du det i Musikk.")
                }
            }
            if !elsewhere.isEmpty {
                Section {
                    ForEach(elsewhere) { row($0) }
                } header: {
                    Text("Også i andre lister (\(elsewhere.count))")
                } footer: {
                    Text("Sletter du disse fra biblioteket, kan de forsvinne fra de andre listene også.")
                }
            }
        } else {
            Section("Fjernes") {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Sjekker de andre spillelistene")
                }
            }
        }
    }

    private func row(_ row: RemovedRow) -> some View {
        HStack(spacing: 12) {
            ArtworkView(item: row.track.item, size: 44)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(row.track.title).lineLimit(1)
                Text(row.track.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                if row.alsoKept {
                    Label("Beholdt et annet sted i denne listen", systemImage: "heart.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                if !row.lists.manual.isEmpty {
                    Label(row.lists.manual.joined(separator: ", "), systemImage: "music.note.list")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                if !row.lists.automatic.isEmpty {
                    Label("Automatisk liste: " + row.lists.automatic.joined(separator: ", "), systemImage: "gearshape")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if session.createdName == nil {
                Button("Behold") { session.restore(row.track) }
                    .buttonStyle(.bordered)
                    .disabled(working)
            }
        }
    }

    private func check() async {
        memberships = await Library.memberships(excluding: session.playlist.id)
    }

    private func create() async {
        working = true
        errorText = nil
        added = 0
        let finalName = trimmedName
        do {
            try await Library.createPlaylist(
                uuid: session.copyID,
                name: finalName,
                items: session.kept.map(\.item)
            ) { added = $0 }
            session.markCreated(name: finalName)
        } catch {
            errorText = "Kopien ble ikke ferdig. Prøv igjen, så fortsetter appen der den slapp. (\(error.localizedDescription))"
        }
        working = false
    }
}
