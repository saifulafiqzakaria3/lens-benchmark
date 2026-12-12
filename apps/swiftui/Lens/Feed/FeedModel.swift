import Foundation
import Nuke
import Observation

struct Photo: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let author: String
    let authorURL: String
    let alt: String
    let width: Int
    let height: Int
    let orientation: String
    let avgColor: String
    let palette: [String]
    let colorBucket: String
    let likes: Int

    enum CodingKeys: String, CodingKey {
        case id, author, alt, width, height, orientation, palette, likes
        case authorURL = "author_url"
        case avgColor = "avg_color"
        case colorBucket = "color_bucket"
    }
}

struct FeedPage: Codable, Sendable {
    let page: Int
    let size: Int
    let total: Int
    let hasMore: Bool
    let photos: [Photo]

    enum CodingKeys: String, CodingKey {
        case page, size, total, photos
        case hasMore = "has_more"
    }
}

enum API {
    static let pageSize = 30

    static func feedImageURL(_ id: Int) -> URL {
        LaunchConfig.baseURL.appending(path: "images/feed/\(id).jpg")
    }

    static func fullImageURL(_ id: Int) -> URL {
        LaunchConfig.baseURL.appending(path: "images/full/\(id).jpg")
    }

    static var ticksURL: URL {
        var components = URLComponents(url: LaunchConfig.baseURL.appending(path: "ticks"), resolvingAgainstBaseURL: false)!
        components.scheme = components.scheme == "https" ? "wss" : "ws"
        return components.url!
    }

    static func feed(page: Int) async throws -> FeedPage {
        var components = URLComponents(url: LaunchConfig.baseURL.appending(path: "feed"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "size", value: String(pageSize)),
        ]
        let (data, response) = try await URLSession.shared.data(from: components.url!)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(FeedPage.self, from: data)
    }
}

enum ImageRequests {
    /// Feed images are decoded at the card's display size (points x screen scale).
    static func feed(_ photo: Photo, cardWidth: CGFloat) -> ImageRequest {
        let size = Metrics.cardImageSize(for: photo, cardWidth: cardWidth)
        return ImageRequest(
            url: API.feedImageURL(photo.id),
            processors: [ImageProcessors.Resize(size: size, unit: .points, contentMode: .aspectFill, crop: true)]
        )
    }

    /// Detail images are decoded at their full file size (zoom needs it).
    static func full(_ photo: Photo) -> ImageRequest {
        ImageRequest(url: API.fullImageURL(photo.id))
    }

    /// Disk 100 MB, memory 50 MB (spec/app-release1.md, "Image cache").
    static func configurePipeline() {
        var configuration = ImagePipeline.Configuration.withDataCache(
            name: "dev.lens.swiftui.images",
            sizeLimit: 100 * 1024 * 1024
        )
        configuration.imageCache = ImageCache(costLimit: 50 * 1024 * 1024)
        ImagePipeline.shared = ImagePipeline(configuration: configuration)
    }
}

@MainActor
@Observable
final class FeedStore {
    private(set) var photos: [Photo] = []
    private(set) var hasMore = true
    private(set) var isLoading = false
    private(set) var failed = false
    /// Liked ids, kept in memory across refreshes.
    private(set) var liked: Set<Int> = []
    /// Highest card index that has been on screen (bench_status `last=`).
    private(set) var lastSeenIndex = 0
    /// Card width in points, measured from the list.
    var cardWidth: CGFloat = 0

    @ObservationIgnored private var nextPage = 1
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var didEmitFeedReady = false
    /// True once `feed_ready` has fired; shows the `bench_feed_ready` marker the harness waits for.
    private(set) var feedReady = false

    func loadFirstPageIfNeeded() async {
        guard photos.isEmpty, !isLoading else { return }
        await loadNextPage()
    }

    func loadNextPage() async {
        guard hasMore, !isLoading else { return }
        isLoading = true
        failed = false
        let generation = self.generation
        let page = nextPage
        do {
            let result = try await API.feed(page: page)
            guard generation == self.generation else { return }
            photos.append(contentsOf: result.photos)
            hasMore = result.hasMore
            nextPage = page + 1
        } catch {
            if generation == self.generation { failed = true }
        }
        if generation == self.generation { isLoading = false }
    }

    /// Pull to refresh: reload page 1 and replace the list.
    func refresh() async {
        generation += 1
        let generation = self.generation
        isLoading = true
        failed = false
        do {
            let result = try await API.feed(page: 1)
            guard generation == self.generation else { return }
            photos = result.photos
            hasMore = result.hasMore
            nextPage = 2
        } catch {
            if generation == self.generation { failed = true }
        }
        if generation == self.generation { isLoading = false }
    }

    func cardAppeared(at index: Int) {
        if index > lastSeenIndex { lastSeenIndex = index }
        if index >= photos.count - 5, hasMore, !isLoading, !failed {
            Task { await loadNextPage() }
        }
    }

    func isLiked(_ photo: Photo) -> Bool { liked.contains(photo.id) }

    func toggleLike(_ photo: Photo) {
        if liked.contains(photo.id) { liked.remove(photo.id) } else { liked.insert(photo.id) }
    }

    func feedImageDrawn() {
        guard !didEmitFeedReady else { return }
        didEmitFeedReady = true
        Bench.event("feed_ready")
        feedReady = true
    }
}
