import { createWorkletRuntime, scheduleOnRN, scheduleOnRuntime } from 'react-native-worklets';

// xorshift32, seed 2463534242, 1,000,000 values as plain number[] (spec/app-release1.md, "Sort").
export function generate(): number[] {
  'worklet';
  const out: number[] = [];
  let x = 2463534242;
  for (let i = 0; i < 1_000_000; i++) {
    x ^= x << 13;
    x >>>= 0;
    x ^= x >>> 17;
    x ^= x << 5;
    x >>>= 0;
    out.push(x);
  }
  return out;
}

export type SortResult = { ms: number; checksum: string };

const checksumOf = (a: number[]) => {
  'worklet';
  return `${a[0]} / ${a[500000]} / ${a[999999]}`;
};

export function sortOnJS(onStart: () => void): SortResult {
  const arr = generate();
  onStart();
  const t0 = performance.now();
  arr.sort((a, b) => a - b);
  return { ms: performance.now() - t0, checksum: checksumOf(arr) };
}

let runtime: ReturnType<typeof createWorkletRuntime> | null = null;

// Generate and sort on a separate worklet runtime, then hop back to the RN (JS) thread.
// Date.now() is used on both sides because the two runtimes do not share a performance.now() origin.
export function sortInBackground(onDone: (checksum: string, sortStartedAt: number) => void) {
  runtime ??= createWorkletRuntime({ name: 'lens-sort' });
  scheduleOnRuntime(runtime, () => {
    'worklet';
    const arr = generate();
    const t0 = Date.now();
    arr.sort((a, b) => a - b);
    scheduleOnRN(onDone, checksumOf(arr), t0);
  });
}
