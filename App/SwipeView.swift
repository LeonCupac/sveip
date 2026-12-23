import SwiftUI

struct SwipeView: View {
    @AppStorage("previewStart") private var previewStart = 30.0
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var session: SwipeSession
    @StateObject private var player = PreviewPlayer()
    @State private var offset: CGSize = .zero
    @State private var leaving = false
    @State private var finishEarly = false
    @State private var confirmReset = false
    @State private var swipes = 0

    init(playlist: PlaylistInfo) {
        _session = StateObject(wrappedValue: SwipeSession(playlist: playlist))
    }

    private var showSummary: Bool {
        finishEarly || session.current == nil || session.createdName != nil
    }

    var body: some View {
        ZStack {
            if showSummary {
                SummaryView(session: session, finishEarly: $finishEarly)
            } else {
                deck
            }
        }
        .navigationTitle(session.playlist.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                if !showSummary {
                    Button("Lag kopi nå", systemImage: "checkmark") { finishEarly = true }
                }
                Button("Start på nytt", systemImage: "arrow.counterclockwise", role: .destructive) {
                    confirmReset = true
                }
            } label: {
                Label("Mer", systemImage: "ellipsis.circle")
            }
        }
        .confirmationDialog("Glemme alle valg i denne listen?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Start på nytt", role: .destructive) {
                finishEarly = false
                session.reset()
                playCurrent()
            }
        }
        .sensoryFeedback(.impact, trigger: swipes)
        .onAppear { playCurrent() }
        .onDisappear { player.stop() }
        .onChange(of: session.current?.id) { playCurrent() }
        .onChange(of: showSummary) { playCurrent() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { player.pause() }
        }
    }

    private var deck: some View {
        VStack(spacing: 20) {
            ProgressView(value: Double(session.decidedCount), total: Double(max(session.tracks.count, 1))) {
                Text("\(session.decidedCount) av \(session.tracks.count)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            GeometryReader { geo in
                let width = min(geo.size.width, geo.size.height - 110, 460)
                ZStack {
                    ForEach(Array(session.queue.prefix(2)).reversed()) { track in
                        let top = track.id == session.current?.id
                        TrackCard(track: track, width: max(width, 120), offset: top ? offset.width : 0)
                            .scaleEffect(top ? 1 : 0.95)
                            .offset(top ? offset : .zero)
                            .rotationEffect(.degrees(top ? Double(offset.width / 22) : 0))
                            .allowsHitTesting(top)
                            .accessibilityHidden(!top)
                            .gesture(drag(width: geo.size.width))
                            .accessibilityAction(named: "Behold") { swipe(keep: true, width: geo.size.width) }
                            .accessibilityAction(named: "Fjern") { swipe(keep: false, width: geo.size.width) }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) { controls(width: geo.size.width).offset(y: 84) }
            }
            .padding(.bottom, 92)

            if player.failed {
                Text("Denne sangen kan ikke spilles av akkurat nå.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
    }

    private func controls(width: CGFloat) -> some View {
        HStack(spacing: 22) {
            RoundButton(label: "Fjern", icon: "xmark", color: .red, size: 64) {
                swipe(keep: false, width: width)
            }
            RoundButton(label: "Angre", icon: "arrow.uturn.backward", color: .orange, size: 50) {
                undo()
            }
            .disabled(!session.canUndo || leaving)
            RoundButton(
                label: player.isPlaying ? "Pause" : "Spill",
                icon: player.isPlaying ? "pause.fill" : "play.fill",
                color: .primary,
                size: 50
            ) {
                if let track = session.current { player.toggle(track, from: previewStart) }
            }
            RoundButton(label: "Behold", icon: "heart.fill", color: .green, size: 64) {
                swipe(keep: true, width: width)
            }
        }
    }

    private func drag(width: CGFloat) -> some Gesture {
        DragGesture()
            .onChanged { value in
                if !leaving { offset = value.translation }
            }
            .onEnded { value in
                guard !leaving else { return }
                let limit = min(width * 0.28, 130)
                let predicted = value.predictedEndTranslation.width
                let moved = value.translation.width
                if abs(moved) > limit || (abs(moved) > 40 && abs(predicted) > limit * 2 && predicted * moved > 0) {
                    swipe(keep: moved > 0, width: width)
                } else {
                    withAnimation(.spring(duration: 0.3)) { offset = .zero }
                }
            }
    }

    private func swipe(keep: Bool, width: CGFloat) {
        guard !leaving, session.current != nil else { return }
        leaving = true
        swipes += 1
        withAnimation(.easeOut(duration: 0.22)) {
            offset = CGSize(width: (keep ? 1 : -1) * (width + 260), height: offset.height)
        } completion: {
            session.decide(keep: keep)
            offset = .zero
            leaving = false
        }
    }

    private func undo() {
        guard !leaving else { return }
        session.undo()
        swipes += 1
    }

    private func playCurrent() {
        if showSummary {
            player.stop()
        } else if let track = session.current {
            player.play(track, from: previewStart)
        }
    }
}

private struct TrackCard: View {
    let track: Track
    let width: CGFloat
    let offset: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ArtworkView(item: track.item, size: width)
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title).font(.title2.bold()).lineLimit(1)
                Text(track.artist).font(.headline).foregroundStyle(.secondary).lineLimit(1)
                Text(track.album).font(.subheadline).foregroundStyle(.tertiary).lineLimit(1)
            }
            .padding(16)
        }
        .frame(width: width, alignment: .leading)
        .background(Color(.systemBackground))
        .overlay(alignment: .topLeading) { stamp("BEHOLD", .green, -12).opacity(offset / 90) }
        .overlay(alignment: .topTrailing) { stamp("FJERN", .red, 12).opacity(-offset / 90) }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.primary.opacity(0.1)))
        .shadow(color: .black.opacity(0.15), radius: 10, y: 5)
        .accessibilityElement(children: .combine)
    }

    private func stamp(_ text: String, _ color: Color, _ angle: Double) -> some View {
        Text(text)
            .font(.title.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(color, in: RoundedRectangle(cornerRadius: 10))
            .rotationEffect(.degrees(angle))
            .padding(26)
            .accessibilityHidden(true)
    }
}

private struct RoundButton: View {
    @Environment(\.isEnabled) private var isEnabled
    let label: String
    let icon: String
    let color: Color
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.4, weight: .bold))
                .foregroundStyle(color)
                .frame(width: size, height: size)
                .background(Color(.secondarySystemBackground), in: Circle())
                .opacity(isEnabled ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
