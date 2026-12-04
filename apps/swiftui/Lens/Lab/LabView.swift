import QuartzCore
import SwiftUI

struct LabView: View {
    @State private var filter: LabFilter?
    @State private var loadingFilter = false
    @State private var filterOutput: UIImage?
    @State private var filterRunning = false
    @State private var filterResult = "Filter: not run"

    @State private var sorting = false
    @State private var sortResult = "Sort: not run"

    @State private var chart = LiveChartModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    filterSection
                    sortSection
                    chartSection
                }
                .padding(.horizontal, Metrics.sideMargin)
                .padding(.vertical, 16)
            }
            .background(Color.lensBackground)
            .navigationTitle("Lab")
            .navigationBarTitleDisplayMode(.inline)
        }
        .task { await loadFilterSource() }
    }

    // MARK: Filter

    private var filterSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Filter").font(.lensTitle).foregroundStyle(Color.lensTextPrimary)
            Text(filter == nil ? "Decoding 12 MP image…" : "Ready")
                .font(.lensCaption)
                .foregroundStyle(Color.lensTextSecondary)
            LabButton(title: "Run filter", identifier: "lab_filter_run", disabled: filter == nil || filterRunning) {
                runFilter()
            }
            ZStack {
                RoundedRectangle(cornerRadius: Metrics.buttonRadius).fill(Color.lensSurface)
                if let filterOutput {
                    Image(uiImage: filterOutput)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .accessibilityLabel("Filtered image")
                }
            }
            .frame(height: 300)
            .frame(maxWidth: .infinity)
            resultText(filterResult, identifier: "lab_filter_result")
        }
    }

    private func loadFilterSource() async {
        guard filter == nil, !loadingFilter else { return }
        loadingFilter = true
        filter = await LabFilter.load()
        loadingFilter = false
    }

    private func runFilter() {
        guard let filter, !filterRunning else { return }
        filterRunning = true
        let start = CACurrentMediaTime()
        Bench.beginInterval("lab_filter", animation: false)
        Task {
            let output = await Task.detached(priority: .userInitiated) { filter.run() }.value
            guard let output else {
                Bench.endInterval("lab_filter")
                filterResult = "Filter: failed"
                filterRunning = false
                return
            }
            filterOutput = UIImage(cgImage: output)
            NextFrame.run {
                let ms = Int(((CACurrentMediaTime() - start) * 1000).rounded())
                Bench.endInterval("lab_filter")
                filterResult = "Filter: \(ms) ms"
                filterRunning = false
            }
        }
    }

    // MARK: Sort

    private var sortSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sort").font(.lensTitle).foregroundStyle(Color.lensTextPrimary)
            LabButton(title: "Sort on UI thread", identifier: "lab_sort_ui_run", disabled: sorting) {
                sortOnMainThread()
            }
            LabButton(title: "Sort in background", identifier: "lab_sort_bg_run", disabled: sorting) {
                sortInBackground()
            }
            resultText(sortResult, identifier: "lab_sort_result")
        }
    }

    private func sortOnMainThread() {
        var values = LabSort.generate()
        Bench.beginInterval("lab_sort_ui", animation: false)
        let start = CACurrentMediaTime()
        values.sort()
        let ms = Int(((CACurrentMediaTime() - start) * 1000).rounded())
        Bench.endInterval("lab_sort_ui")
        sortResult = "Sort (UI): \(ms) ms · \(LabSort.checksum(values))"
    }

    private func sortInBackground() {
        sorting = true
        Task {
            let (start, checksum) = await Task.detached(priority: .userInitiated) { () -> (CFTimeInterval, String) in
                var values = LabSort.generate()
                Bench.beginInterval("lab_sort_bg", animation: false)
                let start = CACurrentMediaTime()
                values.sort()
                return (start, LabSort.checksum(values))
            }.value
            let ms = Int(((CACurrentMediaTime() - start) * 1000).rounded())
            Bench.endInterval("lab_sort_bg")
            sortResult = "Sort (background): \(ms) ms · \(checksum)"
            sorting = false
        }
    }

    // MARK: Chart

    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Live chart").font(.lensTitle).foregroundStyle(Color.lensTextPrimary)
            LabButton(title: "Start chart", identifier: "lab_chart_start", disabled: chart.running) {
                chart.start()
            }
            LiveChartView(model: chart)
            resultText(chart.result, identifier: "lab_chart_result")
        }
    }

    private func resultText(_ text: String, identifier: String) -> some View {
        Text(text)
            .font(.lensBody)
            .foregroundStyle(Color.lensTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(identifier)
    }
}

struct LabButton: View {
    let title: String
    let identifier: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.lensHeadline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: Metrics.tapTarget)
                .padding(.horizontal, 16)
                .background(Color.lensAccent, in: RoundedRectangle(cornerRadius: Metrics.buttonRadius))
                .opacity(disabled ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
    }
}
