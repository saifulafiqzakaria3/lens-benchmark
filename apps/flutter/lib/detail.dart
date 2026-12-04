import 'package:bench_shim/bench_shim.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'bench.dart';
import 'data.dart';
import 'feed.dart';
import 'theme.dart';

class DetailScreen extends ConsumerStatefulWidget {
  const DetailScreen({super.key, required this.photoId});

  final int photoId;

  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen>
    with SingleTickerProviderStateMixin {
  final TransformationController _zoom = TransformationController();
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  Animation<double>? _settleAnim;
  double _dragY = 0;
  bool _zoomed = false;
  bool _routeListening = false;
  TapDownDetails? _doubleTapDetails;

  @override
  void initState() {
    super.initState();
    _zoom.addListener(() {
      final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
    });
    _settle.addListener(() {
      if (_settleAnim != null) setState(() => _dragY = _settleAnim!.value);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeListening) return;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null) return;
    _routeListening = true;
    // `hero` ends when the push completes and when the pop finishes.
    animation.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        signpost(() => BenchShim.endInterval('hero'));
      }
    });
  }

  @override
  void dispose() {
    _zoom.dispose();
    _settle.dispose();
    super.dispose();
  }

  void _close() => context.pop();

  void _onDoubleTap() {
    if (_zoomed) {
      _zoom.value = Matrix4.identity();
    } else {
      final pos = _doubleTapDetails?.localPosition ?? Offset.zero;
      // Scale 2× around the tapped point.
      _zoom.value = Matrix4.identity()
        ..translateByDouble(-pos.dx, -pos.dy, 0, 1)
        ..scaleByDouble(2.0, 2.0, 1, 1);
    }
  }

  void _onDragUpdate(DragUpdateDetails d) {
    _settle.stop();
    setState(() => _dragY += d.delta.dy);
  }

  void _onDragEnd(DragEndDetails d) {
    final v = d.velocity.pixelsPerSecond.dy;
    if (_dragY > 120 || v > 800) {
      _close();
      return;
    }
    _settleAnim = Tween<double>(
      begin: _dragY,
      end: 0,
    ).animate(CurvedAnimation(parent: _settle, curve: Curves.easeOut));
    _settle.forward(from: 0);
  }

  Future<void> _openCredit(Photo p) async {
    final uri = Uri.tryParse(p.authorUrl);
    if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final photo = ref.watch(photoByIdProvider(widget.photoId));
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final fade = (1 - (_dragY.abs() / 400)).clamp(0.0, 1.0);

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop)
          signpost(() => BenchShim.beginInterval('hero', animation: true));
      },
      child: Semantics(
        identifier: 'detail_screen',
        container: true,
        explicitChildNodes: true,
        child: Material(
          color: LensColors.detailBackground.withValues(alpha: fade),
          child: photo == null
              ? const SizedBox.expand()
              : Stack(
                  children: [
                    Positioned.fill(
                      child: SingleChildScrollView(
                        physics: _zoomed
                            ? const NeverScrollableScrollPhysics()
                            : const ClampingScrollPhysics(),
                        padding: EdgeInsets.only(
                          top: padding.top + 56,
                          bottom: padding.bottom + 16,
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight:
                                size.height - padding.top - padding.bottom - 72,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Transform.translate(
                                offset: Offset(0, _dragY),
                                child: _buildImage(photo, size.width),
                              ),
                              // Hidden while zoomed so the enlarged image is not covered.
                              Opacity(
                                opacity: _zoomed ? 0 : fade,
                                child: IgnorePointer(
                                  ignoring: _zoomed,
                                  child: _buildInfo(photo),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: padding.top,
                      left: padding.left + 4,
                      child: Semantics(
                        identifier: 'detail_close',
                        button: true,
                        label: 'Close',
                        excludeSemantics: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _close,
                          child: const SizedBox(
                            width: 44,
                            height: 44,
                            child: Icon(
                              CupertinoIcons.xmark,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildImage(Photo photo, double screenWidth) {
    final aspect = photo.width / photo.height;
    final cardWidth = screenWidth - 2 * kSideMargin;
    final image = Hero(
      tag: 'photo_${photo.id}',
      child: AspectRatio(
        aspectRatio: aspect,
        child: CachedNetworkImage(
          imageUrl: photo.fullUrl,
          fit: BoxFit.contain,
          fadeInDuration: Duration.zero,
          fadeOutDuration: Duration.zero,
          placeholderFadeInDuration: Duration.zero,
          // While the full image loads, show the cached feed image scaled up.
          placeholder: (context, url) =>
              FeedImage(photo: photo, cardWidth: cardWidth),
          errorWidget: (context, url, error) =>
              FeedImage(photo: photo, cardWidth: cardWidth),
        ),
      ),
    );
    return GestureDetector(
      onDoubleTapDown: (d) => _doubleTapDetails = d,
      onDoubleTap: _onDoubleTap,
      onVerticalDragUpdate: _zoomed ? null : _onDragUpdate,
      onVerticalDragEnd: _zoomed ? null : _onDragEnd,
      child: Semantics(
        identifier: 'detail_image',
        image: true,
        label: photo.alt.isEmpty ? 'Photo by ${photo.author}' : photo.alt,
        child: InteractiveViewer(
          transformationController: _zoom,
          minScale: 1,
          maxScale: 4,
          panEnabled: _zoomed,
          clipBehavior: Clip.none,
          child: image,
        ),
      ),
    );
  }

  Widget _buildInfo(Photo photo) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            photo.author,
            style: LensText.headline.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 8),
          Text(
            photo.alt,
            style: LensText.body.copyWith(
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            identifier: 'detail_palette',
            label: 'Colour palette',
            container: true,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in photo.palette)
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            link: true,
            label: 'Photo by ${photo.author} on Pexels',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openCredit(photo),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Photo by ${photo.author} on Pexels',
                    style: LensText.subhead.copyWith(
                      color: Colors.white,
                      decoration: TextDecoration.underline,
                      decorationColor: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
