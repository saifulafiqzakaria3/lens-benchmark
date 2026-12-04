import Charts
import Foundation
import Observation
import QuartzCore
import SwiftUI

/// CADisplayLink retains its target; this keeps the model out of that cycle.
@MainActor
private final class FrameTarget: NSObject {
    weak var model: LiveChartModel?
    init(model: LiveChartModel) { self.model = model }
    @objc func tick() { model?.frame() }
}

struct Tick: Decodable, Sendable {
    let seq: Int
    let t: Double
    let v: Double
}

struct ChartPoint: Identifiable, Sendable {
    let seq: Int
    let v: Double
    var id: Int { seq }
}

@MainActor
@Observable
final class LiveChartModel {
    private(set) var points: [ChartPoint] = []
    private(set) var running = false
    private(set) var result = "Chart: not run"

    @ObservationIgnored private var received = 0
    @ObservationIgnored private var drawnSeqs: Set<Int> = []
    @ObservationIgnored private var socket: URLSessionWebSocketTask?
    @ObservationIgnored private var firstDrawn = false
    @ObservationIgnored private var frameLink: CADisplayLink?

    func start() {
        guard !running else { return }
        running = true
        points = []
        received = 0
        drawnSeqs = []
        firstDrawn = false
        result = "Chart: running"
        let socket = URLSession.shared.webSocketTask(with: API.ticksURL)
        self.socket = socket
        socket.resume()
        let link = CADisplayLink(target: FrameTarget(model: self), selector: #selector(FrameTarget.tick))
        link.add(to: .main, forMode: .common)
        frameLink = link

        Task { [weak self] in
            let decoder = JSONDecoder()
            while let self, self.running {
                do {
                    let message = try await socket.receive()
                    guard self.running else { break }
                    let data: Data?
                    switch message {
                    case .string(let text): data = text.data(using: .utf8)
                    case .data(let bytes): data = bytes
                    @unknown default: data = nil
                    }
                    guard let data, let tick = try? decoder.decode(Tick.self, from: data) else { continue }
                    self.received += 1
                    self.points.append(ChartPoint(seq: tick.seq, v: tick.v))
                    if self.points.count > 300 { self.points.removeFirst(self.points.count - 300) }
                } catch {
                    if self.running { self.finish(error: true) }
                    break
                }
            }
        }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(30))
            self?.finish(error: false)
        }
    }

    /// Called once per display frame while running: the newest seq at this
    /// frame is the one the chart draws in it.
    func frame() {
        guard running, let seq = points.last?.seq else { return }
        if !firstDrawn {
            firstDrawn = true
            Bench.beginInterval("lab_chart", animation: true)
        }
        drawnSeqs.insert(seq)
    }

    private func finish(error: Bool) {
        guard running else { return }
        running = false
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        frameLink?.invalidate()
        frameLink = nil
        Bench.endInterval("lab_chart")
        result = error && received == 0
            ? "Chart: connection failed"
            : "Chart: received \(received) · drawn \(drawnSeqs.count)"
    }
}

struct LiveChartView: View {
    let model: LiveChartModel

    var body: some View {
        let points = model.points
        let last = points.last?.seq ?? 299
        return Chart(points) { point in
            LineMark(
                x: .value("Seq", point.seq),
                y: .value("Value", point.v)
            )
            .foregroundStyle(Color.lensAccent)
            .interpolationMethod(.linear)
        }
        .chartYScale(domain: 0...1)
        .chartXScale(domain: (last - 299)...max(last, 1))
        .chartXAxis(.hidden)
        .frame(height: 200)
        .accessibilityLabel("Live chart")
    }
}
