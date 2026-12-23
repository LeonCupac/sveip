import SwiftUI

struct SummaryView: View {
    @ObservedObject var session: SwipeSession
    @Binding var finishEarly: Bool
    @State private var name = ""
    @State private var working = false
    @State private var added = 0
    @State private var errorText: String?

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

            if !session.removed.isEmpty {
                Section(session.createdName == nil ? "Fjernes" : "Ikke med i kopien") {
                    ForEach(session.removed) { track in
                        HStack(spacing: 12) {
                            ArtworkView(item: track.item, size: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            VStack(alignment: .leading) {
                                Text(track.title).lineLimit(1)
                                Text(track.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if session.createdName == nil {
                                Button("Behold") { session.restore(track) }
                                    .buttonStyle(.bordered)
                                    .disabled(working)
                            }
                        }
                    }
                }
            }
        }
        .navigationBarBackButtonHidden(working)
        .onAppear {
            if name.isEmpty { name = "\(session.playlist.name) (ryddet)" }
        }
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
