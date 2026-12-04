import { useEffect, useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import { bench } from '@/lib/bench';
import { useLens } from '@/lib/store';

const mode = __DEV__ ? 'debug' : 'release';
const readNative = () => ({ thermal: bench.thermalState(), mem: bench.memoryFootprintMB() });

// `bench_status`: pinned top-left in the safe area, above all content, updated every second.
export function BenchStatus() {
  const insets = useSafeAreaInsets();
  const last = useLens((s) => s.lastSeen);
  // Native reads happen in the timer, not during render: the React Compiler memoizes render-time calls.
  const [native, setNative] = useState(readNative);
  useEffect(() => {
    const t = setInterval(() => setNative(readNative()), 1000);
    return () => clearInterval(t);
  }, []);
  const text = `mode=${mode};thermal=${native.thermal};last=${Math.max(last, 0)};mem=${native.mem}`;
  return (
    <View pointerEvents="none" style={[styles.wrap, { top: insets.top, left: insets.left }]}>
      <Text testID="bench_status" accessible accessibilityLabel={text} style={styles.text} allowFontScaling={false}>
        {text}
      </Text>
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { position: 'absolute', zIndex: 1000, elevation: 1000 },
  text: { fontSize: 10, color: '#FFFFFF', backgroundColor: 'rgba(0,0,0,0.6)', paddingHorizontal: 4 },
});
