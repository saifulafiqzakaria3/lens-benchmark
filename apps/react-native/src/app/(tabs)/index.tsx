import { FlashList, type ViewToken } from '@shopify/flash-list';
import { useInfiniteQuery, useQueryClient, type InfiniteData } from '@tanstack/react-query';
import { router } from 'expo-router';
import { useCallback, useMemo, useRef, useState } from 'react';
import { RefreshControl, StyleSheet, Text, useWindowDimensions, View } from 'react-native';

import { FeedCard } from '@/features/feed-card';
import { fetchFeed, type FeedPage } from '@/lib/api';
import { begin, bench, end, isOpen, launch } from '@/lib/bench';
import { useLens, type Photo } from '@/lib/store';
import { type as typeScale, useColors } from '@/lib/theme';

const FEED_KEY = ['feed'];

export default function FeedScreen() {
  const colors = useColors();
  const { width } = useWindowDimensions();
  const queryClient = useQueryClient();
  const markSeen = useLens((s) => s.markSeen);
  const remember = useLens((s) => s.remember);
  const [refreshing, setRefreshing] = useState(false);

  const query = useInfiniteQuery({
    queryKey: FEED_KEY,
    initialPageParam: 1,
    queryFn: async ({ pageParam }) => {
      const page = await fetchFeed(pageParam);
      remember(page.photos);
      return page;
    },
    getNextPageParam: (last: FeedPage) => (last.has_more ? last.page + 1 : undefined),
  });

  const photos = useMemo(() => query.data?.pages.flatMap((p) => p.photos) ?? [], [query.data]);
  const loadedRef = useRef(0);
  loadedRef.current = photos.length;
  const queryRef = useRef(query);
  queryRef.current = query;

  // Next page when the user is 5 cards from the end. One request in flight at a time.
  const onViewable = useRef(({ viewableItems }: { viewableItems: ViewToken<Photo>[] }) => {
    let max = -1;
    for (const v of viewableItems) if (v.index != null && v.index > max) max = v.index;
    if (max < 0) return;
    markSeen(max);
    const q = queryRef.current;
    if (max >= loadedRef.current - 5 && q.hasNextPage && !q.isFetchingNextPage && !q.isFetchNextPageError) {
      q.fetchNextPage();
    }
  }).current;

  // feed_scroll: begins when the offset first changes after idle, ends after 300 ms unchanged.
  const idleTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const stallTimer = useRef<ReturnType<typeof setInterval> | null>(null);
  const lastY = useRef<number | null>(null);
  const onScroll = useCallback((e: { nativeEvent: { contentOffset: { y: number } } }) => {
    // Only a real offset change counts (the first event is the initial inset adjustment, not a scroll).
    const y = e.nativeEvent.contentOffset.y;
    const prev = lastY.current;
    lastY.current = y;
    if (prev === null || prev === y) return;
    if (!isOpen('feed_scroll')) {
      begin('feed_scroll', true);
      if (launch.stall) stallTimer.current = setInterval(() => bench.stallMainThread(50), 1000);
    }
    if (idleTimer.current) clearTimeout(idleTimer.current);
    idleTimer.current = setTimeout(() => {
      end('feed_scroll');
      if (stallTimer.current) clearInterval(stallTimer.current);
      stallTimer.current = null;
    }, 300);
  }, []);

  // Pull to refresh: reload page 1 and replace the list. Likes live in the Zustand store, so they survive.
  const onRefresh = useCallback(async () => {
    setRefreshing(true);
    queryClient.setQueryData<InfiniteData<FeedPage, number>>(FEED_KEY, (d) =>
      d ? { pages: d.pages.slice(0, 1), pageParams: d.pageParams.slice(0, 1) } : d
    );
    await queryClient.refetchQueries({ queryKey: FEED_KEY });
    setRefreshing(false);
  }, [queryClient]);

  const onOpen = useCallback((p: Photo) => {
    begin('hero', true);
    router.push({ pathname: '/photo/[id]', params: { id: String(p.id) } });
  }, []);

  const failed = query.isError || query.isFetchNextPageError;

  return (
    <View style={[styles.fill, { backgroundColor: colors.background }]}>
      <FlashList
        testID="feed_list"
        data={photos}
        keyExtractor={(p) => String(p.id)}
        renderItem={({ item, index }) => (
          <FeedCard photo={item} index={index} screenWidth={width} onOpen={onOpen} />
        )}
        contentContainerStyle={{ paddingTop: 16, paddingBottom: 16 }}
        ItemSeparatorComponent={Separator}
        onViewableItemsChanged={onViewable}
        viewabilityConfig={{ itemVisiblePercentThreshold: 1 }}
        onScroll={onScroll}
        scrollEventThrottle={16}
        contentInsetAdjustmentBehavior="automatic"
        refreshControl={<RefreshControl refreshing={refreshing} onRefresh={onRefresh} />}
        ListFooterComponent={
          failed ? (
            <Text testID="feed_error" style={[typeScale.body, styles.error, { color: colors.textSecondary }]}>
              Couldn&apos;t load photos. Pull to retry.
            </Text>
          ) : null
        }
      />
    </View>
  );
}

function Separator() {
  return <View style={{ height: 16 }} />;
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  error: { marginTop: 16, marginHorizontal: 16, textAlign: 'center' },
});
