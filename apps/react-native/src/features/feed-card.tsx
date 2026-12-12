import * as Haptics from 'expo-haptics';
import { Image } from 'expo-image';
import { SymbolView } from 'expo-symbols';
import { type ComponentRef, memo, useCallback, useRef } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import Animated, { useAnimatedStyle, useSharedValue, withSequence, withTiming } from 'react-native-reanimated';

import { useHero } from '@/features/hero';
import { cardSize, feedImageURL } from '@/lib/api';
import { eventOnce } from '@/lib/bench';
import { useLens, type Photo } from '@/lib/store';
import { type as typeScale, useColors } from '@/lib/theme';

type Props = { photo: Photo; index: number; screenWidth: number; onOpen: (p: Photo) => void };

export const FeedCard = memo(function FeedCard({ photo, index, screenWidth, onOpen }: Props) {
  const colors = useColors();
  const liked = useLens((s) => !!s.liked[photo.id]);
  const toggleLike = useLens((s) => s.toggleLike);
  const { width, height } = cardSize(screenWidth, photo);
  const scale = useSharedValue(1);
  const pop = useAnimatedStyle(() => ({ transform: [{ scale: scale.value }] }));

  const onLike = useCallback(() => {
    Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
    scale.value = withSequence(withTiming(1.3, { duration: 100 }), withTiming(1, { duration: 100 }));
    toggleLike(photo.id);
  }, [photo.id, scale, toggleLike]);

  const imageRef = useRef<ComponentRef<typeof View>>(null);
  const open = () => {
    // Remember where the card image is on screen, for the hero flight.
    imageRef.current?.measureInWindow((x, y, w, h) => {
      useHero.getState().setCardRect(photo.id, { x, y, width: w, height: h });
      onOpen(photo);
    });
  };

  return (
    <View testID={`feed_card_${index}`} style={[styles.card, { width, backgroundColor: colors.surface }]}>
      <Pressable
        onPress={open}
        accessibilityRole="button"
        accessibilityLabel={`Open photo by ${photo.author}`}>
        <View
          ref={imageRef}
          collapsable={false}
          style={[styles.imageWrap, { width, height, backgroundColor: photo.avg_color }]}>
          <Image
            source={{ uri: feedImageURL(photo.id) }}
            style={{ width, height }}
            contentFit="cover"
            transition={150}
            allowDownscaling
            cachePolicy="memory-disk"
            recyclingKey={String(photo.id)}
            accessibilityLabel={photo.alt}
            onDisplay={() => {
              eventOnce('feed_ready');
              useLens.getState().setFeedReady();
            }}
          />
        </View>
      </Pressable>
      <View style={styles.footer}>
        <Text style={[typeScale.headline, styles.author, { color: colors.textPrimary }]} numberOfLines={1}>
          {photo.author}
        </Text>
        <Pressable
          testID={`feed_like_${index}`}
          onPress={onLike}
          hitSlop={0}
          style={styles.likeTarget}
          accessibilityRole="button"
          accessibilityState={{ selected: liked }}
          accessibilityLabel={`${liked ? 'Unlike' : 'Like'} photo by ${photo.author}`}>
          <Animated.View style={pop}>
            <SymbolView
              name={liked ? 'heart.fill' : 'heart'}
              size={24}
              tintColor={liked ? colors.accent : colors.textSecondary}
            />
          </Animated.View>
        </Pressable>
        <Text style={[typeScale.subhead, { color: colors.textSecondary }]}>{photo.likes + (liked ? 1 : 0)}</Text>
      </View>
    </View>
  );
});

const styles = StyleSheet.create({
  card: { borderRadius: 12, overflow: 'hidden', alignSelf: 'center' },
  imageWrap: { borderTopLeftRadius: 12, borderTopRightRadius: 12, overflow: 'hidden' },
  footer: { minHeight: 56, paddingHorizontal: 16, flexDirection: 'row', alignItems: 'center', gap: 4 },
  author: { flex: 1 },
  likeTarget: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
});
