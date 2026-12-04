import { Image } from 'expo-image';
import { useEffect } from 'react';
import { StyleSheet } from 'react-native';
import Animated, { Easing, runOnJS, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import { create } from 'zustand';

import { end } from '@/lib/bench';

// Hero fallback: Reanimated 4.7.1 shared element transitions did not animate in this app (see the journal),
// so the hero is an overlay image that flies between the card rect and the detail image rect.
export type Rect = { x: number; y: number; width: number; height: number };
type Flight = { key: number; id: number; uri: string; from: Rect; to: Rect; direction: 'open' | 'close' };

type HeroState = {
  cardRects: Record<number, Rect>;
  flight: Flight | null;
  landed: Record<number, boolean>; // detail image visible (overlay finished)
  detailOpen: boolean;
  setCardRect: (id: number, r: Rect) => void;
  fly: (f: Omit<Flight, 'key'>) => void;
  finish: () => void;
  setLanded: (id: number, v: boolean) => void;
};

export const useHero = create<HeroState>((set) => ({
  cardRects: {},
  flight: null,
  landed: {},
  detailOpen: false,
  setCardRect: (id, r) => set((s) => ({ cardRects: { ...s.cardRects, [id]: r } })),
  fly: (f) => set({ flight: { ...f, key: Date.now() } }),
  finish: () => set({ flight: null }),
  setLanded: (id, v) => set((s) => ({ landed: { ...s.landed, [id]: v } })),
}));

// iOS UINavigationController push/pop duration (the stack's default), not hand-tuned.
const DURATION = 350;

export function HeroOverlay() {
  const flight = useHero((s) => s.flight);
  const finish = useHero((s) => s.finish);
  const p = useSharedValue(0);

  useEffect(() => {
    if (!flight) return;
    p.value = 0;
    const { id, direction } = flight;
    const done = () => {
      if (direction === 'open') useHero.getState().setLanded(id, true);
      end('hero');
      finish();
    };
    p.value = withTiming(1, { duration: DURATION, easing: Easing.out(Easing.cubic) }, (ok) => {
      if (ok) runOnJS(done)();
    });
  }, [flight, finish, p]);

  const style = useAnimatedStyle(() => {
    if (!flight) return { opacity: 0 };
    const t = p.value;
    const lerp = (a: number, b: number) => a + (b - a) * t;
    return {
      opacity: 1,
      left: lerp(flight.from.x, flight.to.x),
      top: lerp(flight.from.y, flight.to.y),
      width: lerp(flight.from.width, flight.to.width),
      height: lerp(flight.from.height, flight.to.height),
      borderRadius: flight.direction === 'open' ? lerp(12, 0) : lerp(0, 12),
    };
  });

  if (!flight) return null;
  return (
    <Animated.View pointerEvents="none" style={[styles.flight, style]}>
      <Image source={{ uri: flight.uri }} style={StyleSheet.absoluteFill} contentFit="cover" />
    </Animated.View>
  );
}

const styles = StyleSheet.create({ flight: { position: 'absolute', overflow: 'hidden', zIndex: 500 } });
