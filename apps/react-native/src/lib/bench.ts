import LensBench from '../../modules/lens-bench/src';

// Launch arguments (-name value) arrive through UserDefaults, read via the bench shim.
export const launch = {
  baseURL: LensBench.launchString('baseURL') ?? 'http://localhost:8080',
  bench: LensBench.launchFlag('bench'),
  stall: LensBench.launchFlag('stall'),
  overlay: LensBench.launchFlag('overlay'),
};

export const bench = LensBench;

const fired = new Set<string>();
export function eventOnce(name: string) {
  if (fired.has(name)) return;
  fired.add(name);
  LensBench.event(name);
}

const openIntervals = new Set<string>();
export function begin(name: string, animation = false) {
  openIntervals.add(name);
  LensBench.beginInterval(name, animation);
}
export function end(name: string) {
  if (!openIntervals.has(name)) return;
  openIntervals.delete(name);
  LensBench.endInterval(name);
}
export function isOpen(name: string) {
  return openIntervals.has(name);
}
