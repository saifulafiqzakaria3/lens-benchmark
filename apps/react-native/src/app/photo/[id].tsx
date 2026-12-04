import { useQuery } from '@tanstack/react-query';
import { Image } from 'expo-image';
import { router, useLocalSearchParams } from 'expo-router';
import { SymbolView } from 'expo-symbols';
import { type ComponentRef, useEffect, useRef, useState } from 'react';
import { Linking, Pressable, ScrollView, StyleSheet, Text, useWindowDimensions, View } from 'react-native';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import Animated, {
  interpolate,
  runOnJS,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import { useHero } from '@/features/hero';
import { feedImageURL, fullImageURL } from '@/lib/api';
import { begin, end, isOpen, launch } from '@/lib/bench';
import { useLens, type Photo } from '@/lib/store';
import { type as typeScale } from '@/lib/theme';

export default function PhotoDetail() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const photoId = Number(id);
  const cached = useLens((s) => s.photos[photoId]);
  const { data } = useQuery({
    queryKey: ['photo', photoId],
    queryFn: async (): Promise<Photo> => (await fetch(`${launch.baseURL}/photos/${photoId}`)).json(),
    enabled: !cached,
  });
  const photo = cached ?? data;
  const insets = useSafeAreaInsets();
  const { width: screenW } = useWindowDimensions();

  // Only scroll when the text does not fit (largest Dynamic Type), so the swipe-down gesture owns the drag otherwise.
  const [viewportH, setViewportH] = useState(0);
  const [contentH, setContentH] = useState(0);

  const imageH = photo ? (screenW * photo.height) / photo.width : screenW;

  // Zoom 1x..4x, double tap toggles 1x/2x, swipe down at 1x dismisses (120 pt or 800 pt/s).
  const scale = useSharedValue(1);
  const savedScale = useSharedValue(1);
  const tx = useSharedValue(0);
  const ty = useSharedValue(0);
  const savedTx = useSharedValue(0);
  const savedTy = useSharedValue(0);
  const dismissY = useSharedValue(0);

  // Hero (overlay fallback): fly from the card on first layout, fly back to the card on close.
  const landed = useHero((s) => !!s.landed[photoId]);
  useEffect(() => {
    useHero.setState({ detailOpen: true });
    return () => useHero.setState({ detailOpen: false });
  }, []);
  const imageRef = useRef<ComponentRef<typeof View>>(null);
  const flyIn = () => {
    const hero = useHero.getState();
    const from = hero.cardRects[photoId];
    if (landed || hero.flight || !from) {
      if (!from) hero.setLanded(photoId, true);
      return;
    }
    imageRef.current?.measureInWindow((x, y, width, height) =>
      hero.fly({ id: photoId, uri: feedImageURL(photoId), from, to: { x, y, width, height }, direction: 'open' })
    );
  };
  const close = () => {
    if (!isOpen('hero')) begin('hero', true);
    const hero = useHero.getState();
    const to = hero.cardRects[photoId];
    if (to && imageRef.current) {
      imageRef.current.measureInWindow((x, y, width, height) => {
        hero.fly({ id: photoId, uri: feedImageURL(photoId), from: { x, y, width, height }, to, direction: 'close' });
        hero.setLanded(photoId, false);
        router.back();
      });
    } else {
      router.back();
    }
  };

  const pinch = Gesture.Pinch()
    .onUpdate((e) => {
      scale.value = Math.min(4, Math.max(1, savedScale.value * e.scale));
    })
    .onEnd(() => {
      savedScale.value = scale.value;
      if (scale.value === 1) {
        tx.value = withTiming(0);
        ty.value = withTiming(0);
        savedTx.value = 0;
        savedTy.value = 0;
      }
    });

  const doubleTap = Gesture.Tap()
    .numberOfTaps(2)
    .onEnd(() => {
      const next = scale.value > 1 ? 1 : 2;
      scale.value = withTiming(next);
      savedScale.value = next;
      tx.value = withTiming(0);
      ty.value = withTiming(0);
      savedTx.value = 0;
      savedTy.value = 0;
    });

  const pan = Gesture.Pan()
    .averageTouches(true)
    .onUpdate((e) => {
      if (savedScale.value > 1) {
        tx.value = savedTx.value + e.translationX;
        ty.value = savedTy.value + e.translationY;
      } else {
        dismissY.value = Math.max(0, e.translationY);
      }
    })
    .onEnd((e) => {
      if (savedScale.value > 1) {
        savedTx.value = tx.value;
        savedTy.value = ty.value;
        return;
      }
      if (e.translationY > 120 || e.velocityY > 800) {
        runOnJS(close)();
      } else {
        dismissY.value = withTiming(0);
      }
    });

  const gesture = Gesture.Simultaneous(pinch, pan, doubleTap);

  const imageStyle = useAnimatedStyle(() => ({
    transform: [
      { translateX: tx.value },
      { translateY: ty.value + dismissY.value },
      { scale: scale.value * interpolate(dismissY.value, [0, 400], [1, 0.8], 'clamp') },
    ],
  }));
  const bgStyle = useAnimatedStyle(() => ({
    opacity: interpolate(dismissY.value, [0, 300], [1, 0], 'clamp'),
  }));

  return (
    <View testID="detail_screen" style={styles.root}>
      <Animated.View style={[StyleSheet.absoluteFill, styles.bg, bgStyle]} />
      <ScrollView
        scrollEnabled={contentH > viewportH + 1}
        onLayout={(e) => setViewportH(e.nativeEvent.layout.height)}
        onContentSizeChange={(_, h) => setContentH(h)}
        contentContainerStyle={[styles.content, { paddingTop: insets.top + 52, paddingBottom: insets.bottom + 16 }]}>
        {photo ? (
          <>
            <GestureDetector gesture={gesture}>
              <Animated.View
                ref={imageRef}
                collapsable={false}
                onLayout={flyIn}
                style={[{ width: screenW, height: imageH, zIndex: 2, opacity: landed ? 1 : 0 }, imageStyle]}>
                <Image
                  testID="detail_image"
                  source={{ uri: fullImageURL(photo.id) }}
                  placeholder={{ uri: feedImageURL(photo.id) }}
                  placeholderContentFit="contain"
                  contentFit="contain"
                  allowDownscaling={false}
                  style={{ width: screenW, height: imageH }}
                  accessibilityLabel={photo.alt}
                />
              </Animated.View>
            </GestureDetector>
            <Animated.View style={[styles.meta, bgStyle]}>
              <Text style={[typeScale.headline, styles.white]}>{photo.author}</Text>
              <Text style={[typeScale.body, styles.alt]}>{photo.alt}</Text>
              <View testID="detail_palette" style={styles.palette} accessibilityLabel="Colour palette">
                {photo.palette.map((c) => (
                  <View key={c} style={[styles.swatch, { backgroundColor: c }]} />
                ))}
              </View>
              <Pressable
                onPress={() => Linking.openURL(photo.author_url)}
                accessibilityRole="link"
                accessibilityLabel={`Photo by ${photo.author} on Pexels, opens in browser`}
                style={styles.creditTarget}>
                <Text style={[typeScale.subhead, styles.credit]}>Photo by {photo.author} on Pexels</Text>
              </Pressable>
            </Animated.View>
          </>
        ) : null}
      </ScrollView>
      <Pressable
        testID="detail_close"
        onPress={close}
        accessibilityRole="button"
        accessibilityLabel="Close"
        style={[styles.close, { top: insets.top, left: insets.left + 8 }]}>
        <SymbolView name="xmark" size={20} tintColor="#FFFFFF" />
      </Pressable>
    </View>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1 },
  bg: { backgroundColor: '#000000' },
  content: { flexGrow: 1, justifyContent: 'center' },
  meta: { paddingHorizontal: 16, paddingTop: 16, gap: 8 },
  white: { color: '#FFFFFF' },
  alt: { color: 'rgba(255,255,255,0.8)' },
  palette: { flexDirection: 'row', gap: 8 },
  swatch: { width: 32, height: 32, borderRadius: 8 },
  creditTarget: { minHeight: 44, justifyContent: 'center' },
  credit: { color: '#FFFFFF', textDecorationLine: 'underline' },
  close: { position: 'absolute', width: 44, height: 44, alignItems: 'center', justifyContent: 'center', zIndex: 10 },
});
