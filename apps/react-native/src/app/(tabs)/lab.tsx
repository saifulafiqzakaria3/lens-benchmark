import { Canvas, Image as SkiaImage, type SkImage } from '@shopify/react-native-skia';
import { useCallback, useEffect, useRef, useState } from 'react';
import { Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';

import { loadLabImage, runFilter } from '@/features/filter';
import { LiveChart, useTicks } from '@/features/live-chart';
import { sortInBackground, sortOnJS } from '@/features/sort';
import { ticksURL } from '@/lib/api';
import { begin, end } from '@/lib/bench';
import { type as typeScale, useColors, type Colors } from '@/lib/theme';

export default function LabScreen() {
  const colors = useColors();
  const [width, setWidth] = useState(0);

  // Filter
  const [source, setSource] = useState<SkImage | null>(null);
  const [output, setOutput] = useState<SkImage | null>(null);
  const [filterText, setFilterText] = useState('Filter: –');
  const filterStart = useRef(0);
  useEffect(() => {
    loadLabImage().then(setSource, (e) => setFilterText(`Filter: load failed (${String(e)})`));
  }, []);
  const onFilter = () => {
    if (!source) return;
    filterStart.current = performance.now();
    begin('lab_filter');
    setOutput(runFilter(source));
  };
  useEffect(() => {
    if (!output) return;
    // The output's first frame: the Canvas commits with the new image, then the next frame is on screen.
    requestAnimationFrame(() => {
      end('lab_filter');
      setFilterText(`Filter: ${Math.round(performance.now() - filterStart.current)} ms`);
    });
  }, [output]);

  // Sort
  const [sortText, setSortText] = useState('Sort: –');
  const [sorting, setSorting] = useState(false);
  const onSortUI = () => {
    const r = sortOnJS(() => begin('lab_sort_ui'));
    end('lab_sort_ui');
    setSortText(`Sort (UI): ${Math.round(r.ms)} ms · ${r.checksum}`);
  };
  const onSortBG = () => {
    if (sorting) return;
    setSorting(true);
    sortInBackground(() => begin('lab_sort_bg'), (checksum, startedAt) => {
      const ms = Date.now() - startedAt;
      end('lab_sort_bg');
      setSorting(false);
      setSortText(`Sort (background): ${ms} ms · ${checksum}`);
    });
  };

  // Chart
  const [chartText, setChartText] = useState('Chart: –');
  const ticks = useTicks(ticksURL());
  const firstDrawn = useRef(false);
  const onDrawn = useCallback(
    (seq: number) => {
      if (!ticks.running) return;
      if (!firstDrawn.current) {
        firstDrawn.current = true;
        begin('lab_chart', true);
      }
      ticks.counts.current.drawn.add(seq);
    },
    [ticks.running, ticks.counts]
  );
  const onChart = () => {
    firstDrawn.current = false;
    setChartText('Chart: running…');
    ticks.start((received, drawn) => setChartText(`Chart: received ${received} · drawn ${drawn}`));
  };

  const boxW = Math.max(0, width - 32);
  const fit = output ? fitBox(output.width(), output.height(), boxW, 300) : null;

  return (
    <ScrollView
      style={{ backgroundColor: colors.background }}
      contentInsetAdjustmentBehavior="automatic"
      contentContainerStyle={[styles.content, { paddingTop: 16 }]}
      onLayout={(e) => setWidth(e.nativeEvent.layout.width)}>
      <Text style={[typeScale.title, { color: colors.textPrimary }]}>Filter</Text>
      <Text style={[typeScale.caption, { color: colors.textSecondary }]}>{source ? 'Ready' : 'Loading image…'}</Text>
      <Button colors={colors} id="lab_filter_run" label="Run filter" onPress={onFilter} disabled={!source} />
      <View style={[styles.filterBox, { backgroundColor: colors.surface }]}>
        {output && fit ? (
          <Canvas style={{ width: boxW, height: 300 }}>
            <SkiaImage image={output} x={fit.x} y={fit.y} width={fit.w} height={fit.h} fit="contain" />
          </Canvas>
        ) : null}
      </View>
      <Text testID="lab_filter_result" style={[typeScale.body, { color: colors.textPrimary }]}>{filterText}</Text>

      <Text style={[typeScale.title, styles.section, { color: colors.textPrimary }]}>Sort</Text>
      <Button colors={colors} id="lab_sort_ui_run" label="Sort on UI thread" onPress={onSortUI} />
      <Button colors={colors} id="lab_sort_bg_run" label="Sort in background" onPress={onSortBG} disabled={sorting} />
      <Text testID="lab_sort_result" style={[typeScale.body, { color: colors.textPrimary }]}>{sortText}</Text>

      <Text style={[typeScale.title, styles.section, { color: colors.textPrimary }]}>Live chart</Text>
      <Button colors={colors} id="lab_chart_start" label="Start chart" onPress={onChart} disabled={ticks.running} />
      <LiveChart data={ticks.data} color={colors.accent} onDrawn={onDrawn} />
      <Text testID="lab_chart_result" style={[typeScale.body, { color: colors.textPrimary }]}>{chartText}</Text>
    </ScrollView>
  );
}

function fitBox(iw: number, ih: number, bw: number, bh: number) {
  const s = Math.min(bw / iw, bh / ih);
  const w = iw * s;
  const h = ih * s;
  return { x: (bw - w) / 2, y: (bh - h) / 2, w, h };
}

function Button(props: { colors: Colors; id: string; label: string; onPress: () => void; disabled?: boolean }) {
  return (
    <Pressable
      testID={props.id}
      onPress={props.onPress}
      disabled={props.disabled}
      accessibilityRole="button"
      accessibilityLabel={props.label}
      style={({ pressed }) => [
        styles.button,
        { backgroundColor: props.colors.accent, opacity: props.disabled ? 0.5 : pressed ? 0.8 : 1 },
      ]}>
      <Text style={[typeScale.body, styles.buttonText]}>{props.label}</Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  content: { paddingHorizontal: 16, paddingBottom: 32, gap: 8 },
  section: { marginTop: 24 },
  filterBox: { height: 300, borderRadius: 12, overflow: 'hidden' },
  button: { minHeight: 44, borderRadius: 10, paddingHorizontal: 16, paddingVertical: 10, justifyContent: 'center' },
  buttonText: { color: '#FFFFFF', fontWeight: '600', textAlign: 'center' },
});
