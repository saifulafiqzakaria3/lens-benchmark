import QuartzCore
import SwiftUI

/// `bench_status` (only with `-bench 1`): top-left safe-area corner, above all
/// content, updated once a second.
struct BenchStatusView: View {
    @Environment(FeedStore.self) private var store
    @State private var thermal = Bench.thermalState()
    @State private var mem = Bench.memoryFootprintMB()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            status
            // `bench_feed_ready`: appears in the frame after the first feed image is drawn.
            // The harness's feed_ready clock stops when it sees this element (same in all stacks).
            if store.feedReady {
                Text("feed_ready")
                    .font(.system(size: 10).monospaced())
                    .foregroundStyle(Color.lensTextPrimary)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("bench_feed_ready")
            }
        }
    }

    private var status: some View {
        Text("mode=\(LaunchConfig.mode);thermal=\(thermal);last=\(store.lastSeenIndex);mem=\(mem)")
            .font(.system(size: 10).monospaced())
            .foregroundStyle(Color.lensTextPrimary)
            .padding(2)
            .background(Color.lensBackground.opacity(0.7))
            .allowsHitTesting(false)
            .accessibilityIdentifier("bench_status")
            .task {
                while !Task.isCancelled {
                    thermal = Bench.thermalState()
                    mem = Bench.memoryFootprintMB()
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }
}

/// Debug overlay (only with `-overlay 1`): fps from CADisplayLink, mem from the shim.
struct DebugOverlayView: View {
    @State private var counter = FrameCounter()

    var body: some View {
        Text("fps \(counter.fps) · mem \(counter.mem) MB")
            .font(.lensCaption)
            .foregroundStyle(.white)
            .padding(6)
            .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 6))
            .padding(.leading, 8)
            .padding(.bottom, 56)
            .allowsHitTesting(false)
            .onAppear { counter.start() }
            .onDisappear { counter.stop() }
    }
}

@MainActor
@Observable
final class FrameCounter: NSObject {
    private(set) var fps = 0
    private(set) var mem = 0
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var frames = 0
    @ObservationIgnored private var windowStart: CFTimeInterval = 0

    func start() {
        guard link == nil else { return }
        windowStart = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        frames += 1
        let now = link.timestamp
        if now - windowStart >= 1 {
            fps = frames
            frames = 0
            windowStart = now
            mem = Bench.memoryFootprintMB()
        }
    }
}
