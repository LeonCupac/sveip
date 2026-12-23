import SwiftUI

@main
struct SveipApp: App {
    var body: some Scene {
        WindowGroup {
            root.tint(.pink)
        }
    }

    @ViewBuilder
    private var root: some View {
        #if DEBUG
        if CommandLine.arguments.contains("-demo") {
            NavigationStack { SwipeView(playlist: Demo.playlist) }
        } else {
            PlaylistListView()
        }
        #else
        PlaylistListView()
        #endif
    }
}
