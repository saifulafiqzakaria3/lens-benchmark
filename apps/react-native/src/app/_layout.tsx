import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { Image } from 'expo-image';
import { DarkTheme, DefaultTheme, Stack, ThemeProvider } from 'expo-router';
import { StyleSheet, useColorScheme, View } from 'react-native';
import { GestureHandlerRootView } from 'react-native-gesture-handler';
import { SafeAreaProvider } from 'react-native-safe-area-context';

import { BenchStatus } from '@/features/bench-status';
import { DebugOverlay } from '@/features/debug-overlay';
import { HeroOverlay } from '@/features/hero';
import { launch } from '@/lib/bench';

// Image cache limits from the spec: disk 100 MB, memory 50 MB (SDWebImage cost is decoded bytes).
Image.configureCache({ maxDiskSize: 100 * 1024 * 1024, maxMemoryCost: 50 * 1024 * 1024 });

const queryClient = new QueryClient({
  defaultOptions: { queries: { retry: false, refetchOnWindowFocus: false, staleTime: Infinity } },
});

export default function RootLayout() {
  const scheme = useColorScheme();
  return (
    <GestureHandlerRootView style={styles.fill}>
      <SafeAreaProvider>
        <QueryClientProvider client={queryClient}>
          <ThemeProvider value={scheme === 'dark' ? DarkTheme : DefaultTheme}>
            <View style={styles.fill}>
              <Stack screenOptions={{ headerShown: false }}>
                <Stack.Screen name="(tabs)" />
                <Stack.Screen
                  name="photo/[id]"
                  options={{ contentStyle: { backgroundColor: '#000000' }, gestureEnabled: true, animation: 'fade' }}
                />
              </Stack>
              <HeroOverlay />
              {launch.bench ? <BenchStatus /> : null}
              {launch.overlay ? <DebugOverlay /> : null}
            </View>
          </ThemeProvider>
        </QueryClientProvider>
      </SafeAreaProvider>
    </GestureHandlerRootView>
  );
}

const styles = StyleSheet.create({ fill: { flex: 1 } });
