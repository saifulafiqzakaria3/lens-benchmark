import SwiftUI
import NukeUI

struct PhotoDetailView: View {
    @Environment(FeedStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let photo: Photo

    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var basePan: CGSize = .zero
    @State private var dismissDrag: CGSize = .zero

    private var dragProgress: Double {
        min(Double(abs(dismissDrag.height)) / 400, 1)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.lensDetailBackground
                .opacity(1 - dragProgress * 0.8)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Spacer(minLength: 0)
                zoomableImage
                info
                    .opacity(1 - dragProgress)
                Spacer(minLength: 0)
            }
            .padding(.top, Metrics.tapTarget)

            Button {
                Bench.beginInterval("hero", animation: true)
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: Metrics.tapTarget, height: Metrics.tapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("detail_close")
            .padding(.leading, 8)
            .opacity(1 - dragProgress)
        }
        .background(TransitionObserver())
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("detail_screen")
    }

    private var zoomableImage: some View {
        let aspect = CGFloat(photo.width) / CGFloat(max(photo.height, 1))
        return LazyImage(request: ImageRequests.full(photo)) { state in
            if let image = state.image {
                image.resizable().aspectRatio(contentMode: .fit)
            } else if store.cardWidth > 0 {
                // The feed image from the memory cache, scaled up, until the full image arrives.
                LazyImage(request: ImageRequests.feed(photo, cardWidth: store.cardWidth)) { feedState in
                    if let image = feedState.image {
                        image.resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Color(hex: photo.avgColor)
                    }
                }
            } else {
                Color(hex: photo.avgColor)
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .clipped()
        .scaleEffect(scale)
        .offset(x: pan.width, y: pan.height + dismissDrag.height)
        .offset(x: dismissDrag.width)
        .gesture(magnify.simultaneously(with: drag))
        .onTapGesture(count: 2) {
            withAnimation(.easeInOut(duration: 0.25)) {
                if scale > 1 {
                    scale = 1; baseScale = 1; pan = .zero; basePan = .zero
                } else {
                    scale = 2; baseScale = 2
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(photo.alt)
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("detail_image")
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(photo.author)
                .font(.lensHeadline)
                .foregroundStyle(.white)
            Text(photo.alt)
                .font(.lensBody)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ForEach(Array(photo.palette.enumerated()), id: \.offset) { _, hex in
                    RoundedRectangle(cornerRadius: Metrics.swatchRadius)
                        .fill(Color(hex: hex))
                        .frame(width: 32, height: 32)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Colour palette")
            .accessibilityIdentifier("detail_palette")
            Button {
                if let url = URL(string: photo.authorURL) { openURL(url) }
            } label: {
                Text("Photo by \(photo.author) on Pexels")
                    .font(.lensSubhead)
                    .foregroundStyle(.white)
                    .underline()
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: Metrics.tapTarget)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Photo by \(photo.author) on Pexels")
            .accessibilityHint("Opens in Safari")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Metrics.sideMargin)
        .layoutPriority(1)
    }

    // MARK: Gestures

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(baseScale * value.magnification, 1), 4)
            }
            .onEnded { _ in
                baseScale = scale
                if scale <= 1 {
                    withAnimation(.easeOut(duration: 0.2)) { pan = .zero; basePan = .zero }
                }
            }
    }

    /// At 1x a vertical drag dismisses; when zoomed it pans the image.
    private var drag: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                if scale > 1 {
                    pan = CGSize(width: basePan.width + value.translation.width,
                                 height: basePan.height + value.translation.height)
                } else if dismissDrag != .zero || value.translation.height > abs(value.translation.width) {
                    dismissDrag = value.translation
                }
            }
            .onEnded { value in
                if scale > 1 {
                    basePan = pan
                    return
                }
                guard dismissDrag != .zero else { return }
                let velocity = value.velocity.height
                if value.translation.height > 120 || velocity > 800 {
                    Bench.beginInterval("hero", animation: true)
                    dismiss()
                } else {
                    withAnimation(.spring(duration: 0.25)) { dismissDrag = .zero }
                }
            }
    }
}

/// Ends the `hero` interval when the push or pop transition finishes, and
/// begins it when a dismissal starts from the system back gesture.
private struct TransitionObserver: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ObserverController { ObserverController() }
    func updateUIViewController(_ controller: ObserverController, context: Context) {}

    final class ObserverController: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            Bench.endInterval("hero")
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            Bench.beginInterval("hero", animation: true)
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            Bench.endInterval("hero")
        }
    }
}
