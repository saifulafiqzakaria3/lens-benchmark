import { useEffect, useRef, useState } from 'react';
import { StyleSheet, View } from 'react-native';
import { CartesianChart, Line } from 'victory-native';

import { end } from '@/lib/bench';

type Point = { seq: number; v: number };

// Draws the last 300 values. Counts which seq was newest at each chart render.
export function LiveChart({ data, color, onDrawn }: { data: Point[]; color: string; onDrawn: (seq: number) => void }) {
  const newest = data.length ? data[data.length - 1].seq : -1;
  useEffect(() => {
    if (newest >= 0) onDrawn(newest);
  }, [newest, onDrawn]);
  return (
    <View style={styles.box}>
      {data.length > 1 ? (
        <CartesianChart data={data} xKey="seq" yKeys={['v']} domain={{ y: [0, 1] }}>
          {({ points }) => <Line points={points.v} color={color} strokeWidth={2} />}
        </CartesianChart>
      ) : null}
    </View>
  );
}

export function useTicks(url: string) {
  const [data, setData] = useState<Point[]>([]);
  const [running, setRunning] = useState(false);
  const counts = useRef({ received: 0, drawn: new Set<number>() });
  const ws = useRef<WebSocket | null>(null);
  useEffect(() => () => ws.current?.close(), []);

  const start = (onFinish: (received: number, drawn: number) => void) => {
    if (running) return;
    counts.current = { received: 0, drawn: new Set() };
    setData([]);
    setRunning(true);
    const sock = new WebSocket(url);
    ws.current = sock;
    let buf: Point[] = [];
    sock.onmessage = (m) => {
      const t = JSON.parse(String(m.data)) as { seq: number; v: number };
      counts.current.received++;
      buf = buf.length >= 300 ? [...buf.slice(1), { seq: t.seq, v: t.v }] : [...buf, { seq: t.seq, v: t.v }];
      setData(buf);
    };
    const finish = () => {
      if (ws.current !== sock) return;
      ws.current = null;
      sock.close();
      end('lab_chart');
      setRunning(false);
      onFinish(counts.current.received, counts.current.drawn.size);
    };
    sock.onopen = () => setTimeout(finish, 30_000);
    sock.onerror = finish;
  };

  return { data, running, start, counts };
}

const styles = StyleSheet.create({ box: { height: 200 } });
