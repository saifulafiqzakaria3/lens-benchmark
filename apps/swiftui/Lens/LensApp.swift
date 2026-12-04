import SwiftUI

@main
struct LensApp: App {
    @State private var feed = FeedStore()

    init() {
        ImageRequests.configurePipeline()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(feed)
        }
    }
}

struct RootView: View {
    enum TabID: Hashable { case feed, lab }
    @State private var selection: TabID = .feed

    var body: some View {
        TabView(selection: $selection) {
            Tab(value: TabID.feed) {
                FeedView()
            } label: {
                Label("Feed", systemImage: "photo.on.rectangle")
                    .accessibilityIdentifier("tab_feed")
            }
            Tab(value: TabID.lab) {
                LabView()
            } label: {
                Label("Lab", systemImage: "flask")
                    .accessibilityIdentifier("tab_lab")
            }
        }
        .tint(Color.lensAccent)
        .overlay(alignment: .topLeading) {
            if LaunchConfig.bench { BenchStatusView() }
        }
        .overlay(alignment: .bottomLeading) {
            if LaunchConfig.overlay { DebugOverlayView() }
        }
    }
}
