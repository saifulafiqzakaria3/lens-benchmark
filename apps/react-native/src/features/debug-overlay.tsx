import { useEffect, useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import { bench } from '@/lib/bench';
import { type } from '@/lib/theme';

// `-overlay 1` only: fps from requestAnimationFrame (RN's frame callback) and memory from the shim.
export function DebugOverlay() {
  const insets = useSafeAreaInsets();
  const [stats, setStats] = useState({ fps: 0, mem: 0 });
  useEffect(() => {
    let frames: number[] = [];
    let raf = 0;
    const loop = (t: number) => {
      frames.push(t);
      raf = requestAnimationFrame(loop);
    };
    raf = requestAnimationFrame(loop);
    const timer = setInterval(() => {
      const now = performance.now();
      frames = frames.filter((f) => now - f <= 1000);
      setStats({ fps: frames.length, mem: bench.memoryFootprintMB() });
    }, 500);
    return () => {
      cancelAnimationFrame(raf);
      clearInterval(timer);
    };
  }, []);
  return (
    <View pointerEvents="none" style={[styles.box, { bottom: insets.bottom + 56, left: 16 }]}>
      <Text style={styles.text}>{`fps ${stats.fps}\nmem ${stats.mem} MB`}</Text>
    </View>
  );
}

const styles = StyleSheet.create({
  box: { position: 'absolute', zIndex: 999, backgroundColor: 'rgba(0,0,0,0.7)', borderRadius: 6, padding: 6 },
  text: { ...type.caption, color: '#FFFFFF' },
});
