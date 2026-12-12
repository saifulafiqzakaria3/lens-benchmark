import 'dart:math' as math;

import 'package:bench_shim/bench_shim.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'bench.dart';
import 'data.dart';
import 'theme.dart';

const double kSideMargin = 16;
const double kCardGap = 16;
const double kFooterHeight = 56;

/// Decode size for a feed image: the card's display size in pixels, keeping
/// the photo's aspect so `BoxFit.cover` crops instead of stretching. Only the
/// constraining dimension is passed to cached_network_image.
({int? width, int? height}) feedDecodeSize(
  Photo p,
  double cardWidth,
  double dpr,
) {
  final imageHeight = cardWidth * p.cardRatio;
  final photoRatio = p.height / p.width;
  if (photoRatio >= p.cardRatio) {
    // Photo is at least as tall as the box: width fills, height is cropped.
    return (width: (cardWidth * dpr).round(), height: null);
  }
  return (width: null, height: (imageHeight * dpr).round());
}

/// The feed card image (also used, at the same decode size, as the detail placeholder).
class FeedImage extends StatelessWidget {
  const FeedImage({
    super.key,
    required this.photo,
    required this.cardWidth,
    this.onDrawn,
  });

  final Photo photo;
  final double cardWidth;
  final VoidCallback? onDrawn;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final size = feedDecodeSize(photo, cardWidth, dpr);
    return ColoredBox(
      color: photo.avgColor,
      child: CachedNetworkImage(
        imageUrl: photo.feedUrl,
        memCacheWidth: size.width,
        memCacheHeight: size.height,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        fadeInDuration: const Duration(milliseconds: 150),
        fadeOutDuration: Duration.zero,
        placeholderFadeInDuration: Duration.zero,
        placeholder: (context, url) => ColoredBox(color: photo.avgColor),
        errorWidget: (context, url, error) => ColoredBox(color: photo.avgColor),
        imageBuilder: (context, provider) {
          onDrawn?.call();
          return Image(
            image: provider,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
          );
        },
      ),
    );
  }
}

bool _feedReadyEmitted = false;
void _markFeedImageDrawn() {
  if (_feedReadyEmitted) return;
  _feedReadyEmitted = true;
  SchedulerBinding.instance.addPostFrameCallback((_) {
    signpost(() => BenchShim.event('feed_ready'));
    benchFeedReady.value = true;
  });
}

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final ScrollController _controller = ScrollController();
  final ScrollSignpost _scrollSignpost = ScrollSignpost();

  // Cumulative top offsets of each card, for `last=` and the paging trigger.
  List<double> _tops = const [];
  double _layoutWidth = 0;
  double _footerHeight = kFooterHeight;
  int _layoutCount = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollSignpost.dispose();
    super.dispose();
  }

  void _onScroll() {
    _scrollSignpost.onOffsetChanged();
    _updateVisible();
  }

  double _cardExtent(Photo p, double cardWidth) =>
      cardWidth * p.cardRatio + _footerHeight + kCardGap;

  void _ensureLayout(List<Photo> photos, double cardWidth) {
    if (_layoutWidth == cardWidth && _layoutCount == photos.length) return;
    final tops = List<double>.filled(photos.length + 1, 0);
    double y = kCardGap; // top padding of the list
    for (var i = 0; i < photos.length; i++) {
      tops[i] = y;
      y += _cardExtent(photos[i], cardWidth);
    }
    tops[photos.length] = y;
    _tops = tops;
    _layoutWidth = cardWidth;
    _layoutCount = photos.length;
  }

  /// Highest card index whose top is above the viewport bottom.
  void _updateVisible() {
    if (!_controller.hasClients || _layoutCount == 0) return;
    final pos = _controller.position;
    final bottom = pos.pixels + pos.viewportDimension;
    var lo = 0, hi = _layoutCount - 1, found = 0;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (_tops[mid] < bottom) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    if (found > benchLastIndex.value) benchLastIndex.value = found;
    final feed = ref.read(feedProvider);
    if (!feed.error && found >= feed.photos.length - 5) {
      ref.read(feedProvider.notifier).loadMore();
    }
  }

  void _openDetail(Photo p) {
    signpost(() => BenchShim.beginInterval('hero', animation: true));
    context.push('/feed/photo/${p.id}');
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(feedProvider);
    final likes = ref.watch(likesProvider);
    final colors = LensColors.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final cardWidth = width - 2 * kSideMargin;
    final scaler = MediaQuery.textScalerOf(context);
    _footerHeight = math.max(kFooterHeight, scaler.scale(17) * 1.3 + 16);
    _ensureLayout(feed.photos, cardWidth);
    // After each layout change, re-check visibility (covers the first page and short lists).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateVisible();
    });

    final showTail = feed.error || feed.loading;
    return Scaffold(
      appBar: AppBar(title: const Text('Feed')),
      body: RefreshIndicator.adaptive(
        onRefresh: () => ref.read(feedProvider.notifier).refresh(),
        child: Semantics(
          identifier: 'feed_list',
          container: true,
          explicitChildNodes: true,
          child: ListView.builder(
            controller: _controller,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: kCardGap),
            itemCount: feed.photos.length + (showTail ? 1 : 0),
            itemBuilder: (context, index) {
              if (index >= feed.photos.length) {
                return _TailRow(error: feed.error);
              }
              final p = feed.photos[index];
              return Padding(
                padding: const EdgeInsets.fromLTRB(
                  kSideMargin,
                  0,
                  kSideMargin,
                  kCardGap,
                ),
                child: SizedBox(
                  height: cardWidth * p.cardRatio + _footerHeight,
                  child: _FeedCard(
                    key: ValueKey(p.id),
                    index: index,
                    photo: p,
                    cardWidth: cardWidth,
                    liked: likes.contains(p.id),
                    colors: colors,
                    onTap: () => _openDetail(p),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TailRow extends StatelessWidget {
  const _TailRow({required this.error});
  final bool error;

  @override
  Widget build(BuildContext context) {
    final colors = LensColors.of(context);
    if (!error) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(kSideMargin, 8, kSideMargin, 24),
      child: Semantics(
        identifier: 'feed_error',
        container: true,
        child: Text(
          "Couldn't load photos. Pull to retry.",
          style: LensText.body.copyWith(color: colors.textSecondary),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _FeedCard extends ConsumerWidget {
  const _FeedCard({
    super.key,
    required this.index,
    required this.photo,
    required this.cardWidth,
    required this.liked,
    required this.colors,
    required this.onTap,
  });

  final int index;
  final Photo photo;
  final double cardWidth;
  final bool liked;
  final LensColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final imageHeight = cardWidth * photo.cardRatio;
    return Semantics(
      identifier: 'feed_card_$index',
      container: true,
      explicitChildNodes: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: colors.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                label: 'Open photo by ${photo.author}',
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: onTap,
                  child: SizedBox(
                    height: imageHeight,
                    child: Hero(
                      tag: 'photo_${photo.id}',
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(12),
                        ),
                        child: FeedImage(
                          photo: photo,
                          cardWidth: cardWidth,
                          onDrawn: _markFeedImageDrawn,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          photo.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: LensText.headline.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      LikeButton(
                        index: index,
                        author: photo.author,
                        liked: liked,
                        colors: colors,
                        onToggle: () =>
                            ref.read(likesProvider.notifier).toggle(photo.id),
                      ),
                      Text(
                        '${photo.likes + (liked ? 1 : 0)}',
                        style: LensText.subhead.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Heart button: 24 pt glyph in a 44 × 44 target, 200 ms pop, light haptic.
class LikeButton extends StatefulWidget {
  const LikeButton({
    super.key,
    required this.index,
    required this.author,
    required this.liked,
    required this.colors,
    required this.onToggle,
  });

  final int index;
  final String author;
  final bool liked;
  final LensColors colors;
  final VoidCallback onToggle;

  @override
  State<LikeButton> createState() => _LikeButtonState();
}

class _LikeButtonState extends State<LikeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.3), weight: 1),
    TweenSequenceItem(tween: Tween(begin: 1.3, end: 1.0), weight: 1),
  ]).animate(_pop);

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  void _tap() {
    HapticFeedback.lightImpact();
    widget.onToggle();
    _pop.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      identifier: 'feed_like_${widget.index}',
      button: true,
      toggled: widget.liked,
      label: '${widget.liked ? 'Unlike' : 'Like'} photo by ${widget.author}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: ScaleTransition(
              scale: _scale,
              child: Icon(
                widget.liked ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
                size: 24,
                color: widget.liked
                    ? widget.colors.accent
                    : widget.colors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
