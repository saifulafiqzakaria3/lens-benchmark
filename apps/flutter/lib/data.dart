import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Color;

import 'bench.dart';

/// Photo record (spec/api.md).
class Photo {
  Photo({
    required this.id,
    required this.author,
    required this.authorUrl,
    required this.alt,
    required this.width,
    required this.height,
    required this.avgColor,
    required this.palette,
    required this.likes,
  });

  final int id;
  final String author;
  final String authorUrl;
  final String alt;
  final int width;
  final int height;
  final Color avgColor;
  final List<Color> palette;
  final int likes;

  factory Photo.fromJson(Map<String, dynamic> j) => Photo(
    id: j['id'] as int,
    author: j['author'] as String,
    authorUrl: j['author_url'] as String,
    alt: (j['alt'] as String?) ?? '',
    width: j['width'] as int,
    height: j['height'] as int,
    avgColor: parseHex(j['avg_color'] as String),
    palette: (j['palette'] as List).cast<String>().map(parseHex).toList(),
    likes: j['likes'] as int,
  );

  /// Card image aspect (height / width), clamped to 16:9 … 4:5 (design.md).
  double get cardRatio => (height / width).clamp(0.5625, 1.25);

  String get feedUrl => '${LaunchConfig.current.baseURL}/images/feed/$id.jpg';
  String get fullUrl => '${LaunchConfig.current.baseURL}/images/full/$id.jpg';
}

Color parseHex(String hex) {
  final v = int.parse(hex.replaceFirst('#', ''), radix: 16);
  return Color(0xFF000000 | v);
}

final dioProvider = Provider<Dio>(
  (ref) => Dio(
    BaseOptions(
      baseUrl: LaunchConfig.current.baseURL,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
    ),
  ),
);

class FeedState {
  const FeedState({
    this.photos = const [],
    this.page = 0,
    this.hasMore = true,
    this.loading = false,
    this.error = false,
  });

  final List<Photo> photos;
  final int page;
  final bool hasMore;
  final bool loading;
  final bool error;

  FeedState copyWith({
    List<Photo>? photos,
    int? page,
    bool? hasMore,
    bool? loading,
    bool? error,
  }) => FeedState(
    photos: photos ?? this.photos,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    loading: loading ?? this.loading,
    error: error ?? this.error,
  );
}

class FeedNotifier extends Notifier<FeedState> {
  static const pageSize = 30;

  @override
  FeedState build() {
    Future.microtask(loadMore);
    return const FeedState();
  }

  Future<List<Photo>?> _fetch(int page) async {
    try {
      final res = await ref
          .read(dioProvider)
          .get<Map<String, dynamic>>(
            '/feed',
            queryParameters: {'page': page, 'size': pageSize},
          );
      final data = res.data!;
      final photos = (data['photos'] as List)
          .cast<Map<String, dynamic>>()
          .map(Photo.fromJson)
          .toList();
      _hasMoreFromServer = data['has_more'] as bool? ?? false;
      return photos;
    } catch (_) {
      return null;
    }
  }

  bool _hasMoreFromServer = true;

  /// Loads the next page. One request in flight at a time.
  Future<void> loadMore() async {
    if (state.loading || !state.hasMore) return;
    state = state.copyWith(loading: true, error: false);
    final next = state.page + 1;
    final photos = await _fetch(next);
    if (photos == null) {
      state = state.copyWith(loading: false, error: true);
      return;
    }
    state = FeedState(
      photos: [...state.photos, ...photos],
      page: next,
      hasMore: _hasMoreFromServer,
    );
  }

  /// Pull to refresh: reload page 1 and replace the list.
  Future<void> refresh() async {
    if (state.loading) return;
    state = state.copyWith(loading: true);
    final photos = await _fetch(1);
    if (photos == null) {
      state = state.copyWith(error: true, loading: false);
      return;
    }
    state = FeedState(photos: photos, page: 1, hasMore: _hasMoreFromServer);
  }
}

final feedProvider = NotifierProvider<FeedNotifier, FeedState>(
  FeedNotifier.new,
);

/// Liked photo ids, kept in memory; survives refresh.
class LikesNotifier extends Notifier<Set<int>> {
  @override
  Set<int> build() => <int>{};

  void toggle(int id) {
    final next = {...state};
    if (!next.remove(id)) next.add(id);
    state = next;
  }
}

final likesProvider = NotifierProvider<LikesNotifier, Set<int>>(
  LikesNotifier.new,
);

/// Photos by id, so the detail route can find its record.
final photoByIdProvider = Provider.family<Photo?, int>((ref, id) {
  final photos = ref.watch(feedProvider).photos;
  for (final p in photos) {
    if (p.id == id) return p;
  }
  return null;
});
