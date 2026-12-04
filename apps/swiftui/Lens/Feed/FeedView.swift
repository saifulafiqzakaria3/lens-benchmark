import SwiftUI
import NukeUI

struct FeedView: View {
    @Environment(FeedStore.self) private var store
    @State private var path: [Photo] = []
    @State private var scrollMonitor = ScrollMonitor()
    @Namespace private var hero

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(Array(store.photos.enumerated()), id: \.element.id) { index, photo in
                    FeedCard(photo: photo, index: index, hero: hero) {
                        Bench.beginInterval("hero", animation: true)
                        path.append(photo)
                    }
                    .listRowInsets(EdgeInsets(
                        top: Metrics.cardGap / 2, leading: Metrics.sideMargin,
                        bottom: Metrics.cardGap / 2, trailing: Metrics.sideMargin
                    ))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.lensBackground)
                    .onAppear { store.cardAppeared(at: index) }
                }
                if store.failed {
                    Text("Couldn't load photos. Pull to retry.")
                        .font(.lensBody)
                        .foregroundStyle(Color.lensTextSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .accessibilityIdentifier("feed_error")
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.lensBackground)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.lensBackground)
            .accessibilityIdentifier("feed_list")
            .refreshable { await store.refresh() }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                store.cardWidth = max(width - 2 * Metrics.sideMargin, 0)
            }
            .onScrollPhaseChange { _, phase in
                scrollMonitor.phase = phase
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, _ in
                scrollMonitor.offsetChanged()
            }
            .navigationTitle("Feed")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Photo.self) { photo in
                PhotoDetailView(photo: photo)
                    .navigationTransition(.zoom(sourceID: photo.id, in: hero))
            }
            .task { await store.loadFirstPageIfNeeded() }
        }
    }
}

/// `feed_scroll`: begins when the offset first changes after being idle, ends
/// once the offset has been unchanged for 300 ms. With `-stall 1`, blocks the
/// main thread for 50 ms once every 1000 ms while the interval is open.
@MainActor
@Observable
final class ScrollMonitor {
    @ObservationIgnored private var idleTask: Task<Void, Never>?
    @ObservationIgnored private var stallTask: Task<Void, Never>?
    /// Offset changes while the phase is idle come from layout (first load,
    /// list content changes), not scrolling, so they do not open an interval.
    @ObservationIgnored var phase: ScrollPhase = .idle

    func offsetChanged() {
        if !Bench.isOpen("feed_scroll") {
            guard phase != .idle else { return }
            Bench.beginInterval("feed_scroll", animation: true)
            if LaunchConfig.stall { startStalling() }
        }
        idleTask?.cancel()
        idleTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            Bench.endInterval("feed_scroll")
            self?.stallTask?.cancel()
            self?.stallTask = nil
        }
    }

    private func startStalling() {
        stallTask?.cancel()
        stallTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1000))
                guard !Task.isCancelled, Bench.isOpen("feed_scroll") else { return }
                Bench.stallMainThread(ms: 50)
            }
        }
    }
}

struct FeedCard: View {
    @Environment(FeedStore.self) private var store
    let photo: Photo
    let index: Int
    let hero: Namespace.ID
    let open: () -> Void

    @State private var likeTaps = 0

    var body: some View {
        let liked = store.isLiked(photo)
        let imageSize = Metrics.cardImageSize(for: photo, cardWidth: store.cardWidth)
        VStack(spacing: 0) {
            Button(action: open) {
                FeedImage(photo: photo, cardWidth: store.cardWidth)
                    .frame(width: imageSize.width, height: imageSize.height)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: Metrics.cardRadius, topTrailingRadius: Metrics.cardRadius))
                    .matchedTransitionSource(id: photo.id, in: hero)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open photo by \(photo.author)")

            HStack(spacing: 8) {
                Text(photo.author)
                    .font(.lensHeadline)
                    .foregroundStyle(Color.lensTextPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                Button {
                    store.toggleLike(photo)
                    likeTaps += 1
                } label: {
                    Image(systemName: liked ? "heart.fill" : "heart")
                        .font(.system(size: 24))
                        .foregroundStyle(liked ? Color.lensAccent : Color.lensTextSecondary)
                        .keyframeAnimator(initialValue: 1.0, trigger: likeTaps) { content, scale in
                            content.scaleEffect(scale)
                        } keyframes: { _ in
                            LinearKeyframe(1.3, duration: 0.1)
                            LinearKeyframe(1.0, duration: 0.1)
                        }
                        .frame(width: Metrics.tapTarget, height: Metrics.tapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .sensoryFeedback(.impact(weight: .light), trigger: likeTaps)
                .accessibilityLabel("Like photo by \(photo.author)")
                .accessibilityAddTraits(liked ? .isSelected : [])
                .accessibilityIdentifier("feed_like_\(index)")
                Text((photo.likes + (liked ? 1 : 0)).formatted())
                    .font(.lensSubhead)
                    .foregroundStyle(Color.lensTextSecondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 16)
            .frame(minHeight: Metrics.footerHeight)
        }
        .background(Color.lensSurface)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("feed_card_\(index)")
    }
}

/// Feed image: `avg_color` placeholder, decoded at display size, 150 ms fade-in.
struct FeedImage: View {
    @Environment(FeedStore.self) private var store
    let photo: Photo
    let cardWidth: CGFloat

    var body: some View {
        ZStack {
            Color(hex: photo.avgColor)
            if cardWidth > 0 {
                LazyImage(
                    request: ImageRequests.feed(photo, cardWidth: cardWidth),
                    transaction: Transaction(animation: .easeIn(duration: 0.15))
                ) { state in
                    if let image = state.image {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .transition(.opacity)
                            .onAppear { NextFrame.run { store.feedImageDrawn() } }
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
