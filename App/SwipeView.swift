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

    /// Høyt vindu: kortet over knappene. Bredt vindu, som en utbrettet iPhone Duo:
    /// kortet i venstre halvdel og knappene i høyre, så bretten havner mellom dem.
    private var deck: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 20))
            let cardWidth = wide
                ? min(geo.size.width / 2 - 32, geo.size.height - TrackCard.textHeight - 24)
                : min(geo.size.width - 32, geo.size.height - TrackCard.textHeight - 260)

            layout {
                cards(cardWidth: min(max(cardWidth, 120), 560), screenWidth: geo.size.width)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .zIndex(1)
                VStack(spacing: 20) {
                    progress
                    if let track = session.current {
                        SeekBar(track: track, player: player).id(track.id)
                    }
                    controls(width: geo.size.width)
                    Text("Denne sangen kan ikke spilles av akkurat nå.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .opacity(player.failed ? 1 : 0)
                        .accessibilityHidden(!player.failed)
                }
                .frame(maxWidth: wide ? .infinity : 460)
                .padding(.horizontal)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var progress: some View {
        ProgressView(value: Double(session.decidedCount), total: Double(max(session.tracks.count, 1))) {
            Text("\(session.decidedCount) av \(session.tracks.count)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private func cards(cardWidth: CGFloat, screenWidth: CGFloat) -> some View {
        ZStack {
            ForEach(Array(session.queue.prefix(2)).reversed()) { track in
                let top = track.id == session.current?.id
                TrackCard(track: track, width: cardWidth, offset: top ? offset.width : 0)
                    .scaleEffect(top ? 1 : 0.95)
                    .offset(top ? offset : .zero)
                    .rotationEffect(.degrees(top ? Double(offset.width / 22) : 0))
                    .allowsHitTesting(top)
                    .accessibilityHidden(!top)
                    .gesture(drag(width: screenWidth))
                    .accessibilityAction(named: "Behold") { swipe(keep: true, width: screenWidth) }
                    .accessibilityAction(named: "Fjern") { swipe(keep: false, width: screenWidth) }
            }
        }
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

private struct SeekBar: View {
    let track: Track
    @ObservedObject var player: PreviewPlayer
    /// Nullstilles av systemet når fingeren slippes, også hvis bevegelsen blir avbrutt.
    @GestureState private var dragTime: Double?

    private var duration: Double { track.item.playbackDuration }

    var body: some View {
        if duration > 0 {
            GeometryReader { geo in
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    bar(time: min(dragTime ?? player.currentTime, duration), width: geo.size.width)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($dragTime) { value, time, _ in
                            time = position(value.location.x, width: geo.size.width)
                        }
                        .onEnded { value in
                            player.seek(track, to: position(value.location.x, width: geo.size.width))
                        }
                )
            }
            .frame(height: 50)
            .disabled(player.failed)
            .accessibilityElement()
            .accessibilityLabel("Spol i sangen")
            .accessibilityValue(Self.format(player.currentTime))
            .accessibilityAdjustableAction { direction in
                let step: Double = direction == .increment ? 15 : -15
                player.seek(track, to: clamp(player.currentTime + step))
            }
        }
    }

    private func bar(time: Double, width: CGFloat) -> some View {
        let filled = width * time / duration
        let thumb: CGFloat = dragTime == nil ? 16 : 24
        return VStack(spacing: 2) {
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.systemFill)).frame(height: 6)
                Capsule().fill(.tint).frame(width: filled, height: 6)
                Circle()
                    .fill(.tint)
                    .frame(width: thumb, height: thumb)
                    .offset(x: min(max(filled - thumb / 2, 0), width - thumb))
            }
            .frame(height: 28)
            HStack {
                Text(Self.format(time))
                Spacer()
                Text(Self.format(duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private func position(_ x: CGFloat, width: CGFloat) -> Double {
        clamp(Double(x / max(width, 1)) * duration)
    }

    /// Litt margin på slutten, så sangen ikke er over i det du slipper.
    private func clamp(_ time: Double) -> Double {
        min(max(time, 0), max(duration - 2, 0))
    }

    private static func format(_ seconds: Double) -> String {
        let whole = Int(seconds)
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }
}

private struct TrackCard: View {
    static let textHeight: CGFloat = 110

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
            .frame(height: Self.textHeight)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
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
